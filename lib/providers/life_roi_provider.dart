import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import '../models/weekly_digest.dart';
import '../services/activity_suggestions_service.dart';
import '../services/api_gateway_client.dart';
import '../services/auth_service.dart';
import '../services/calendar_service.dart';
import '../services/database_service.dart';
import '../services/demo_data_service.dart';
import '../services/duo_service.dart';
import '../services/firestore_sync_service.dart';
import '../services/gamification_service.dart';
import '../services/home_widget_service.dart';
import '../services/location_tracking_service.dart';
import '../services/notification_service.dart';
import '../services/place_activity_service.dart';
import '../services/reclaim_log_service.dart';
import '../services/usage_stats_service.dart';
import '../services/vibe_check_service.dart';

class LifeRoiProvider extends ChangeNotifier {
  static const _uuid = Uuid();

  List<StayPoint> _stays = [];
  List<TransitLeg> _legs = [];
  List<KnownPlace> _knownPlaces = [];
  WeeklyDigest? _weeklyDigest;
  ReclaimStats _reclaimStats = const ReclaimStats(totalMinutes: 0, swapCount: 0);
  GamificationProfile _gamification = GamificationService.instance.compute(
    stays: const [],
    swaps: const [],
  );
  CalendarFreeGap? _nextFreeGap;
  SocialUsageSummary _socialUsage =
      const SocialUsageSummary(hasPermission: false);
  DuoPartner? _duoPartner;
  List<DuoPartner> _closeCircle = [];
  List<VibeCheckEntry> _todayVibes = [];
  ({String from, DateTime at})? _incomingNudge;
  List<({String code, String name})> _pendingFollowers = [];
  String _myDisplayName = 'You';
  String _myConnectCode = '';
  bool _isLoading = false;
  bool _isTracking = false;
  bool _autoPilotEnabled = true;
  bool _autoStartAttempted = false;

  static const String _autoPilotPref = 'auto_pilot_enabled';

  List<StayPoint> get stays => _stays;
  List<TransitLeg> get legs => _legs;
  List<KnownPlace> get knownPlaces => _knownPlaces;
  WeeklyDigest? get weeklyDigest => _weeklyDigest;
  ReclaimStats get reclaimStats => _reclaimStats;
  GamificationProfile get gamification => _gamification;
  CalendarFreeGap? get nextFreeGap => _nextFreeGap;
  SocialUsageSummary get socialUsage => _socialUsage;
  DuoPartner? get duoPartner => _duoPartner;
  List<DuoPartner> get closeCircle => _closeCircle;
  List<VibeCheckEntry> get todayVibes => _todayVibes;
  ({String from, DateTime at})? get incomingNudge => _incomingNudge;
  List<({String code, String name})> get pendingFollowers => _pendingFollowers;
  String get myDisplayName => _myDisplayName;
  String get myConnectCode => _myConnectCode;
  bool get isLoading => _isLoading;
  bool get isTracking => _isTracking;
  bool get autoPilotEnabled => _autoPilotEnabled;

  List<StayPoint> get untaggedStays =>
      _stays.where((s) => s.needsTagging).toList();

  Future<void> loadLast30Days() async {
    _isLoading = true;
    notifyListeners();

    final now = DateTime.now();
    final thirtyDaysAgo = now.subtract(const Duration(days: 30));
    final sevenDaysAgo = now.subtract(const Duration(days: 7));

    _stays = await DatabaseService.instance
        .getStayPointsInRange(thirtyDaysAgo, now);
    _legs = await DatabaseService.instance
        .getTransitLegsInRange(thirtyDaysAgo, now);
    _knownPlaces = await DatabaseService.instance.getAllKnownPlaces();

    final weekStays =
        _stays.where((s) => !s.startTime.isBefore(sevenDaysAgo)).toList();
    final weekLegs =
        _legs.where((l) => !l.startTime.isBefore(sevenDaysAgo)).toList();

    // Local-first digest so UI renders immediately, then try Analytics microservice.
    _weeklyDigest = WeeklyDigest.compute(
      weekStart: sevenDaysAgo,
      weekEnd: now,
      stays: weekStays,
      legs: weekLegs,
    );
    _reclaimStats = await ReclaimLogService.instance.getWeeklyStats(now: now);
    final allSwaps = await ReclaimLogService.instance.getAllEntries();
    _gamification = GamificationService.instance.compute(
      stays: _stays,
      swaps: allSwaps,
      knownPlaces: _knownPlaces,
      now: now,
    );
    await PlaceActivityService.instance.loadCustomActivities();
    _nextFreeGap = await CalendarService.instance.findNextFreeGapToday(now: now);
    _socialUsage = await UsageStatsService.instance.getSocialUsageSummary();
    _myConnectCode = await DuoService.instance.getOrCreateMyConnectCode(
      uid: AuthService.instance.currentUser?.uid,
    );
    _closeCircle = await DuoService.instance.loadCircle();
    _duoPartner = _closeCircle.isNotEmpty
        ? _closeCircle.first
        : await DuoService.instance.loadPartner();
    _todayVibes = await VibeCheckService.instance.loadTodayEntries(now: now);
    await HomeWidgetService.instance.updateWidget(
      gamification: _gamification,
      weeklyReclaimedMinutes: _reclaimStats.totalMinutes,
      digest: _weeklyDigest,
    );

    final prefs = await SharedPreferences.getInstance();
    final savedNick = prefs.getString('profile_display_name')?.trim();
    _myDisplayName = (savedNick != null && savedNick.isNotEmpty)
        ? savedNick
        : (AuthService.instance.currentUser?.displayName ?? 'You');
    _autoPilotEnabled = prefs.getBool(_autoPilotPref) ?? true;

    if (_autoPilotEnabled && !LocationTrackingService.instance.isRunning) {
      if (await LocationTrackingService.instance.hasLocationPermission()) {
        await LocationTrackingService.instance.startTracking();
      } else if (!_autoStartAttempted) {
        _autoStartAttempted = true;
        await LocationTrackingService.instance.enableAutoPilot();
      }
    }
    _isTracking = LocationTrackingService.instance.isRunning;
    _isLoading = false;
    notifyListeners();

    // Sync to Cloud Firestore (Spark plan) in background.
    await FirestoreSyncService.instance.syncAll(
      stays: _stays,
      legs: _legs,
      places: _knownPlaces,
    );
    await _publishMyDuoSnapshot();
    if (_myConnectCode.isNotEmpty) {
      _incomingNudge =
          await DuoService.instance.fetchIncomingNudge(_myConnectCode);
      _pendingFollowers = await DuoService.instance.fetchPendingFollowers(
        myCode: _myConnectCode,
        currentCircle: _closeCircle,
      );
      notifyListeners();
    }

    final synced = await ApiGatewayClient.instance.syncAll(
      stays: _stays,
      legs: _legs,
      places: _knownPlaces,
    );
    if (synced) {
      final remoteDigest = await ApiGatewayClient.instance.fetchWeeklyDigest(
        weekStart: sevenDaysAgo,
        weekEnd: now,
      );
      if (remoteDigest != null) {
        _weeklyDigest = remoteDigest;
        notifyListeners();
      }
    }
  }

  Future<void> setAutoPilotEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoPilotPref, enabled);
    _autoPilotEnabled = enabled;
    await NotificationService.instance.setDailyCheckInsEnabled(enabled);

    if (enabled) {
      await LocationTrackingService.instance.enableAutoPilot();
    } else {
      await LocationTrackingService.instance.stopTracking();
    }
    _isTracking = LocationTrackingService.instance.isRunning;
    notifyListeners();
  }

  Future<void> toggleTracking() async {
    await setAutoPilotEnabled(!_isTracking);
  }

  Future<void> tagStayPoint({
    required StayPoint stay,
    required String placeName,
    required LifeBucket bucket,
  }) async {
    final placeId = stay.knownPlaceId ?? _uuid.v4();
    final place = KnownPlace(
      id: placeId,
      name: placeName.trim(),
      bucket: bucket,
      latitude: stay.latitude,
      longitude: stay.longitude,
      address: stay.address,
      visitCount: 1,
      createdAt: DateTime.now(),
    );

    await DatabaseService.instance.upsertKnownPlace(place);
    await DatabaseService.instance.tagStayAndPlace(
      stayId: stay.id,
      placeLabel: placeName.trim(),
      bucket: bucket,
      knownPlaceId: placeId,
    );
    await FirestoreSyncService.instance.tagStay(
      stayId: stay.id,
      placeLabel: placeName.trim(),
      bucket: bucket,
      knownPlaceId: placeId,
    );
    await ApiGatewayClient.instance.tagStay(
      stayId: stay.id,
      placeLabel: placeName.trim(),
      bucket: bucket,
      knownPlaceId: placeId,
    );
    await loadLast30Days();
  }

  Future<void> setStayMood({
    required String stayId,
    required MoodRating mood,
    String? note,
  }) async {
    await DatabaseService.instance.updateStayMood(
      stayId: stayId,
      mood: mood,
      note: note,
    );
    await FirestoreSyncService.instance.updateStayMood(
      stayId: stayId,
      mood: mood,
      note: note,
    );
    await ApiGatewayClient.instance.updateStayMood(
      stayId: stayId,
      mood: mood,
      note: note,
    );
    await loadLast30Days();
  }

  List<String> activitiesForBucket(LifeBucket bucket) =>
      PlaceActivityService.instance.activitiesForBucket(bucket);

  Future<void> toggleStayActivity({
    required StayPoint stay,
    required String activity,
  }) async {
    final current = List<String>.from(stay.activities);
    if (current.contains(activity)) {
      current.remove(activity);
    } else {
      current.add(activity);
    }
    final nextLabel = current.isEmpty ? '' : current.join(' · ');
    await setStayActivity(stay: stay, activityLabel: nextLabel);
  }

  Future<void> addCustomStayActivity({
    required StayPoint stay,
    required String customActivity,
  }) async {
    final cleaned = customActivity.trim();
    if (cleaned.isEmpty) return;
    await PlaceActivityService.instance.addCustomActivity(stay.bucket, cleaned);
    final current = List<String>.from(stay.activities);
    if (!current.contains(cleaned)) {
      current.add(cleaned);
    }
    await setStayActivity(stay: stay, activityLabel: current.join(' · '));
  }

  Future<void> setStayActivity({
    required StayPoint stay,
    required String? activityLabel,
    LifeBucket? overrideBucket,
  }) async {
    await DatabaseService.instance.updateStayActivity(
      stayId: stay.id,
      activityLabel: activityLabel,
      bucket: overrideBucket,
    );
    await ApiGatewayClient.instance.updateStayActivity(
      stayId: stay.id,
      activityLabel: activityLabel,
      bucket: overrideBucket,
    );
    await loadLast30Days();
  }

  Future<void> loadDemoData() async {
    await DemoDataService.seedSampleWeek();
    await loadLast30Days();
  }

  Future<void> _publishMyDuoSnapshot() async {
    if (_myConnectCode.isEmpty) return;
    await DuoService.instance.publishMyProfile(
      code: _myConnectCode,
      myName: _myDisplayName,
      profile: _gamification,
      weeklyReclaimedMinutes: _reclaimStats.totalMinutes,
      digest: _weeklyDigest,
      stays: _stays,
      latestVibe: _todayVibes.isNotEmpty ? _todayVibes.first : null,
    );
  }

  Future<void> logReclaimedSwap(ActivitySuggestion suggestion) async {
    await ReclaimLogService.instance.logSwap(suggestion);
    final now = DateTime.now();
    _reclaimStats = await ReclaimLogService.instance.getWeeklyStats(now: now);
    final allSwaps = await ReclaimLogService.instance.getAllEntries();
    _gamification = GamificationService.instance.compute(
      stays: _stays,
      swaps: allSwaps,
      knownPlaces: _knownPlaces,
      now: now,
    );
    await HomeWidgetService.instance.updateWidget(
      gamification: _gamification,
      weeklyReclaimedMinutes: _reclaimStats.totalMinutes,
      digest: _weeklyDigest,
    );
    await _publishMyDuoSnapshot();
    notifyListeners();
  }

  Future<void> updateKnownPlace(KnownPlace place) async {
    await DatabaseService.instance.upsertKnownPlace(place);
    await loadLast30Days();
  }

  Future<void> deleteKnownPlace(String id) async {
    await DatabaseService.instance.deleteKnownPlace(id);
    await loadLast30Days();
  }

  Future<({bool ok, String? error})> joinDuoWithResult(String code) async {
    final res = await DuoService.instance.connectByCodeWithReason(code);
    if (res.partner == null) {
      return (ok: false, error: res.error);
    }
    final added = await DuoService.instance.addPartnerToCircle(res.partner!);
    if (added.error != null) {
      return (ok: false, error: added.error);
    }
    _closeCircle = added.circle;
    _duoPartner = res.partner;
    if (res.partner!.code != null &&
        res.partner!.code!.toUpperCase().startsWith('ROI-') &&
        _myConnectCode.isNotEmpty) {
      await DuoService.instance.notifyFollowed(
        targetCode: res.partner!.code!,
        myCode: _myConnectCode,
        myName: _myDisplayName,
      );
    }
    _pendingFollowers.removeWhere(
      (f) => f.code == (res.partner!.code ?? '').toUpperCase(),
    );
    notifyListeners();
    return (ok: true, error: null);
  }

  Future<bool> joinDuoByCode(String code) async {
    final res = await joinDuoWithResult(code);
    return res.ok;
  }

  Future<void> clearDuo() async {
    await DuoService.instance.clearPartner();
    _duoPartner = null;
    notifyListeners();
  }

  Future<void> removeFromCircle(DuoPartner friend) async {
    _closeCircle = await DuoService.instance.removeFromCircle(friend);
    _duoPartner = _closeCircle.isNotEmpty ? _closeCircle.first : null;
    notifyListeners();
  }

  Future<bool> nudgeCircleFriend(DuoPartner friend, {String? emoji}) async {
    return DuoService.instance.sendNudge(
      target: friend,
      fromName: _myDisplayName,
      emoji: emoji,
    );
  }

  Future<void> refreshCircle() async {
    await _publishMyDuoSnapshot();
    _closeCircle = await DuoService.instance.loadCircle();
    _duoPartner = _closeCircle.isNotEmpty ? _closeCircle.first : null;
    if (_myConnectCode.isNotEmpty) {
      _incomingNudge =
          await DuoService.instance.fetchIncomingNudge(_myConnectCode);
      _pendingFollowers = await DuoService.instance.fetchPendingFollowers(
        myCode: _myConnectCode,
        currentCircle: _closeCircle,
      );
    }
    notifyListeners();
  }

  Future<({bool ok, String? error})> followBack(String code) =>
      joinDuoWithResult(code);

  Future<void> logVibeCheck(VibePreset preset, {String? note}) async {
    await VibeCheckService.instance.logVibe(preset: preset, note: note);
    _todayVibes = await VibeCheckService.instance.loadTodayEntries();
    notifyListeners();
    await _publishMyDuoSnapshot();
  }

  Future<void> clearDemoData() async {
    await DatabaseService.instance.clearDemoData();
    await FirestoreSyncService.instance.clearRemoteData();
    await ApiGatewayClient.instance.clearDemoData();
    await loadLast30Days();
  }
}
