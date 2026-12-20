import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import 'database_service.dart';

/// Handles low-friction 1-tap mood check-in notifications when leaving notable
/// non-home stays (>45 mins).
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _channelId = 'liferoi_mood_checkin';
  static const String _channelName = 'Mood Check-Ins';
  static const String _channelDesc =
      'Low-friction 1-tap energy check-ins after notable stays';
  static const String _nudgeChannelId = 'liferoi_reclaim_nudge';
  static const String _nudgeChannelName = 'Time Reclaim Nudges';
  static const String _nudgeChannelDesc =
      'Gentle suggestions to replace long idle home stays';
  static const String _dailyCheckInPref = 'daily_checkin_reminders_enabled';
  static const int _dailyReminderId = 9001;
  static const int _vibeCheckId = 9002;
  static const int _nudgeNotifyId = 9003;
  static const int _followerNotifyId = 9004;
  static const int _idleNudgeId = 9005;
  static const int _quietHourNotifyId = 9006;
  static const String _lastNudgeAtPref = 'last_idle_nudge_at_v1';
  static const String _lastNudgeStayPref = 'last_idle_nudge_stay_v1';
  static const Duration _nudgeCooldown = Duration(hours: 4);

  final Set<String> _nudgedStayIds = {};

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidInit, iOS: darwinInit),
      onDidReceiveNotificationResponse: _onNotificationAction,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          'liferoi_tracking',
          'Background Location Tracking',
          description: 'Passively auditing stay points & transit on-device.',
          importance: Importance.low,
        ),
      );
    }

    _initialized = true;
  }

  Future<void> requestPermissions() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Sends a 1-tap notification with [Energized], [Neutral], [Drained] actions.
  Future<void> sendMoodCheckIn(StayPoint stay) async {
    await initialize();
    if (!stay.isNotableNonHome) return;

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          'mood_${MoodRating.energized.name}',
          '⚡ Energized',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          'mood_${MoodRating.neutral.name}',
          '😐 Neutral',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          'mood_${MoodRating.drained.name}',
          '🪫 Drained',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    const iosDetails = DarwinNotificationDetails();

    await _plugin.show(
      stay.id.hashCode,
      'How did ${stay.effectiveLabel} feel?',
      'You spent ${stay.durationMinutes} mins there. Tap to log your energy.',
      NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: stay.id,
    );
  }

  Future<bool> _canSendNudgeForStay(String stayId) async {
    if (_nudgedStayIds.contains(stayId)) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_lastNudgeStayPref) == stayId) {
      _nudgedStayIds.add(stayId);
      return false;
    }
    final lastIso = prefs.getString(_lastNudgeAtPref);
    if (lastIso != null) {
      final last = DateTime.tryParse(lastIso);
      if (last != null && DateTime.now().difference(last) < _nudgeCooldown) {
        return false;
      }
    }
    _nudgedStayIds.add(stayId);
    await prefs.setString(_lastNudgeStayPref, stayId);
    await prefs.setString(_lastNudgeAtPref, DateTime.now().toIso8601String());
    return true;
  }

  /// Sends a gentle nudge once per stay (max once every 4 hours) when at Home >= 90m.
  Future<void> sendIdleHomeNudge(StayPoint stay) async {
    if (!await _canSendNudgeForStay(stay.id)) return;

    await initialize();
    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.low,
      priority: Priority.low,
    );
    const iosDetails = DarwinNotificationDetails();

    await _plugin.show(
      _idleNudgeId,
      '${stay.durationMinutes}m at ${stay.effectiveLabel}',
      'Want a 15-min walk, reading break, or quick swap instead of scrolling?',
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: stay.id,
    );
  }

  /// Sends a personalized nudge when the user's custom If-Then rule triggers.
  Future<void> sendCustomRuleNudge(StayPoint stay, String suggestion) async {
    if (!await _canSendNudgeForStay(stay.id)) return;

    await initialize();
    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iosDetails = DarwinNotificationDetails();

    await _plugin.show(
      _idleNudgeId,
      'Your If-Then Rule · ${stay.durationMinutes}m at ${stay.bucket.shortLabel}',
      'Time for: $suggestion',
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: stay.id,
    );
  }

  Future<bool> isDailyCheckInsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dailyCheckInPref) ?? true;
  }

  Future<void> setDailyCheckInsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dailyCheckInPref, enabled);
    await initialize();

    if (!enabled) {
      await _plugin.cancel(_dailyReminderId);
      return;
    }

    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iosDetails = DarwinNotificationDetails();

    await _plugin.periodicallyShow(
      _dailyReminderId,
      'Daily TimeLine Check-In',
      'Review today\'s stays and pick 1 off-screen swap to keep your streak alive.',
      RepeatInterval.daily,
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  /// Sends a BeReal-style 1-Tap Vibe Check notification.
  Future<void> sendVibeCheckPrompt() async {
    await initialize();
    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iosDetails = DarwinNotificationDetails();

    await _plugin.show(
      _vibeCheckId,
      'Quick Vibe Check ✨',
      'What are you up to right now? Tap to stamp today\'s journal in 2 seconds.',
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
    );
  }

  /// Notifies once when a Close Circle friend nudges or reacts to you.
  Future<void> sendFriendNudgeNotification(String from, DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${from}_${at.toIso8601String()}';
    if (prefs.getString('last_notified_nudge_v1') == key) return;
    await prefs.setString('last_notified_nudge_v1', key);

    await initialize();
    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    await _plugin.show(
      _nudgeNotifyId,
      'Close Circle Nudge 👋',
      '$from nudged you on TimeLine!',
      const NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Notifies once when a new friend adds your ROI-XXXXXX code.
  Future<void> sendNewFollowerNotification(String name, String code) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString('last_notified_follower_v1') == code) return;
    await prefs.setString('last_notified_follower_v1', code);

    await initialize();
    const androidDetails = AndroidNotificationDetails(
      _nudgeChannelId,
      _nudgeChannelName,
      channelDescription: _nudgeChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    await _plugin.show(
      _followerNotifyId,
      'New Close Circle Request ✨',
      '$name ($code) added you. Open Mirror to follow back!',
      const NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Schedules a daily local reminder at [hour]:[minute] for Slow-Hour Blasts.
  Future<void> scheduleQuietHourReminder({
    required int hour,
    required int minute,
  }) async {
    try {
      await initialize();
      await requestPermissions();
      tz_data.initializeTimeZones();
      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      const androidDetails = AndroidNotificationDetails(
        'time_quiet_hour',
        'Quiet-Hour Blast Reminders',
        channelDescription: 'Daily reminder to send a slow-hour offer',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );
      await _plugin.zonedSchedule(
        _quietHourNotifyId,
        'Quiet Hour Starting Soon ⚡',
        'Open TimeLine → Win-Back to send a Slow-Hour Blast to regulars.',
        scheduled,
        const NotificationDetails(
          android: androidDetails,
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Safe no-op in widget tests or unsupported platforms.
    }
  }

  Future<void> cancelQuietHourReminder() async {
    try {
      await _plugin.cancel(_quietHourNotifyId);
    } catch (_) {}
  }

  @pragma('vm:entry-point')
  static Future<void> _onNotificationAction(
    NotificationResponse response,
  ) async {
    final stayId = response.payload;
    final actionId = response.actionId;
    if (stayId == null || actionId == null) return;

    if (actionId.startsWith('mood_')) {
      final moodName = actionId.replaceFirst('mood_', '');
      final rating = MoodRating.fromStorage(moodName);
      if (rating != null) {
        await DatabaseService.instance.updateStayMood(
          stayId: stayId,
          mood: rating,
        );
      }
    }
  }
}
