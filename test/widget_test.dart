import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_roi/models/known_place.dart';
import 'package:life_roi/models/life_bucket.dart';
import 'package:life_roi/models/planned_event.dart';
import 'package:life_roi/models/stay_point.dart';
import 'package:life_roi/models/transit_leg.dart';
import 'package:life_roi/models/weekly_digest.dart';
import 'package:life_roi/providers/life_roi_provider.dart';
import 'package:life_roi/screens/settings_screen.dart';
import 'package:life_roi/screens/swap_timer_screen.dart';
import 'package:life_roi/screens/timeline_screen.dart';
import 'package:life_roi/screens/weekly_digest_screen.dart';
import 'package:life_roi/services/activity_suggestions_service.dart';
import 'package:life_roi/services/app_update_service.dart';
import 'package:life_roi/services/biometric_privacy_service.dart';
import 'package:life_roi/services/duo_service.dart';
import 'package:life_roi/services/gamification_service.dart';
import 'package:life_roi/services/home_widget_service.dart';
import 'package:life_roi/services/if_then_rule_service.dart';
import 'package:life_roi/services/mystery_place_service.dart';
import 'package:life_roi/services/place_activity_service.dart';
import 'package:life_roi/services/planned_event_service.dart';
import 'package:life_roi/services/reclaim_log_service.dart';
import 'package:life_roi/services/usage_stats_service.dart';
import 'package:life_roi/services/vibe_check_service.dart';
import 'package:life_roi/services/wifi_awareness_service.dart';
import 'package:life_roi/widgets/journal_stories_bar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeLifeRoiProvider extends LifeRoiProvider {
  List<StayPoint> _fakeStays;
  final List<KnownPlace> _fakePlaces;
  WeeklyDigest? _fakeDigest;
  ReclaimStats _fakeReclaimStats =
      const ReclaimStats(totalMinutes: 0, swapCount: 0);
  final List<ReclaimEntry> _fakeSwaps = [];
  GamificationProfile _fakeGamification = GamificationService.instance.compute(
    stays: const [],
    swaps: const [],
  );
  bool cleared = false;

  _FakeLifeRoiProvider({
    required List<StayPoint> stays,
    List<KnownPlace> places = const [],
  })  : _fakeStays = stays,
        _fakePlaces = places {
    _recompute();
  }

  void _recompute() {
    final now = DateTime(2026, 12, 20, 18, 0);
    _fakeDigest = WeeklyDigest.compute(
      weekStart: now.subtract(const Duration(days: 7)),
      weekEnd: now,
      stays: _fakeStays,
      legs: const <TransitLeg>[],
    );
    _fakeGamification = GamificationService.instance.compute(
      stays: _fakeStays,
      swaps: _fakeSwaps,
      now: now,
    );
  }

  @override
  List<StayPoint> get stays => _fakeStays;

  @override
  List<KnownPlace> get knownPlaces => _fakePlaces;

  @override
  WeeklyDigest? get weeklyDigest => _fakeDigest;

  @override
  ReclaimStats get reclaimStats => _fakeReclaimStats;

  @override
  GamificationProfile get gamification => _fakeGamification;

  @override
  Future<void> loadLast30Days() async {}

  @override
  Future<void> setStayActivity({
    required StayPoint stay,
    required String? activityLabel,
    LifeBucket? overrideBucket,
  }) async {
    _fakeStays = _fakeStays.map((s) {
      if (s.id != stay.id) return s;
      final cleaned = activityLabel?.trim();
      return StayPoint(
        id: s.id,
        knownPlaceId: s.knownPlaceId,
        placeLabel: s.placeLabel,
        calendarTitle: (cleaned == null || cleaned.isEmpty) ? null : cleaned,
        bucket: overrideBucket ?? s.bucket,
        latitude: s.latitude,
        longitude: s.longitude,
        address: s.address,
        startTime: s.startTime,
        endTime: s.endTime,
        mood: s.mood,
        moodNote: s.moodNote,
        isOngoing: s.isOngoing,
      );
    }).toList();
    _recompute();
    notifyListeners();
  }

  @override
  Future<void> logReclaimedSwap(ActivitySuggestion suggestion) async {
    _fakeSwaps.add(
      ReclaimEntry(
        title: suggestion.title,
        durationMinutes: suggestion.durationMinutes,
        bucketName: suggestion.targetBucket.name,
        timestamp: DateTime.now(),
      ),
    );
    _fakeReclaimStats = ReclaimStats(
      totalMinutes: _fakeReclaimStats.totalMinutes + suggestion.durationMinutes,
      swapCount: _fakeReclaimStats.swapCount + 1,
    );
    _recompute();
    notifyListeners();
  }

  @override
  Future<void> clearDemoData() async {
    cleared = true;
    _fakeStays = [];
    _recompute();
    notifyListeners();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('IfThenRule matches bucket, duration, and time window', () async {
    const rule = IfThenRule(
      enabled: true,
      bucket: LifeBucket.home,
      minMinutes: 90,
      afterHour: 20,
      suggestion: 'Reading / Walk',
    );
    await IfThenRuleService.instance.saveRule(rule);
    final loaded = await IfThenRuleService.instance.loadRule();
    expect(loaded.enabled, isTrue);
    expect(loaded.summary, contains('after 8 PM'));

    final stay = StayPoint(
      id: 's1',
      placeLabel: 'Home',
      bucket: LifeBucket.home,
      latitude: 12.97,
      longitude: 77.59,
      startTime: DateTime(2026, 12, 20, 19, 0),
      endTime: DateTime(2026, 12, 20, 21, 0),
    );
    expect(loaded.matches(stay, DateTime(2026, 12, 20, 21, 0)), isTrue);
    expect(loaded.matches(stay, DateTime(2026, 12, 20, 15, 0)), isFalse);
  });

  test('DuoService encodes and decodes privacy-first invite codes', () {
    final now = DateTime.now();
    final stays = [
      StayPoint(
        id: 'd1',
        placeLabel: 'Home',
        calendarTitle: 'Deep Focus / Hobby',
        bucket: LifeBucket.home,
        latitude: 12.97,
        longitude: 77.59,
        startTime: now.subtract(const Duration(hours: 3)),
        endTime: now.subtract(const Duration(hours: 1)),
      ),
    ];
    final digest = WeeklyDigest.compute(
      weekStart: now.subtract(const Duration(days: 7)),
      weekEnd: now,
      stays: stays,
      legs: const [],
    );
    final profile = GamificationService.instance.compute(
      stays: stays,
      swaps: const [],
    );
    final code = DuoService.instance.createInviteCode(
      myName: 'Sam',
      profile: profile,
      weeklyReclaimedMinutes: 90,
      digest: digest,
      stays: stays,
    );
    expect(code, startsWith('LIFEROI-'));

    final parsed = DuoService.instance.parseInviteCode(code);
    expect(parsed, isNotNull);
    expect(parsed!.name, 'Sam');
    expect(parsed.reclaimedMinutes, 90);
    expect(parsed.hoursForBucket(LifeBucket.home), 2.0);
    expect(parsed.topActivities, contains('Deep Focus / Hobby'));

    final codeA = DuoService.shortCodeForUid('firebase-uid-user-a');
    final codeB = DuoService.shortCodeForUid('firebase-uid-user-b');
    expect(codeA, startsWith('ROI-'));
    expect(codeA.length, 10);
    expect(codeA, equals(DuoService.shortCodeForUid('firebase-uid-user-a')));
    expect(codeA, isNot(equals(codeB)));

    // Extracting code from full share text should work for both formats.
    expect(
      DuoService.extractCode('Join my LifeROI Duo:\n$code'),
      equals(code),
    );
    expect(
      DuoService.extractCode('My code is roi-ab12cd!'),
      equals('ROI-AB12CD'),
    );
  });

  test('HomeWidgetService stores widget summary in SharedPreferences',
      () async {
    final profile = GamificationService.instance.compute(
      stays: const [],
      swaps: const [],
    );
    await HomeWidgetService.instance.updateWidget(
      gamification: profile,
      weeklyReclaimedMinutes: 45,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('widget_level'), 1);
    expect(prefs.getInt('widget_reclaimed_mins'), 45);
  });

  test('UsageStatsService degrades gracefully when platform channel is absent',
      () async {
    final summary = await UsageStatsService.instance.getSocialUsageSummary();
    expect(summary.hasPermission, isFalse);
    expect(summary.formattedHours, '0.0');
  });

  test('GamificationService computes XP, levels, streaks, and badges', () {
    final now = DateTime(2026, 12, 20, 11, 0);
    final swaps = [
      ReclaimEntry(
        title: 'Walk',
        durationMinutes: 30,
        bucketName: 'fitness',
        timestamp: now,
      ),
      ReclaimEntry(
        title: 'Run',
        durationMinutes: 30,
        bucketName: 'fitness',
        timestamp: now.subtract(const Duration(days: 1)),
      ),
      ReclaimEntry(
        title: 'Read',
        durationMinutes: 30,
        bucketName: 'thirdPlaceSocial',
        timestamp: now.subtract(const Duration(days: 2)),
      ),
    ];

    final profile = GamificationService.instance.compute(
      stays: const [],
      swaps: swaps,
      now: now,
    );

    expect(profile.xp, (3 * 25) + 90); // 165 XP -> Level 2
    expect(profile.level, 2);
    expect(profile.levelTitle, 'Time Explorer');
    expect(profile.streakDays, 3);
    expect(
      profile.badges.where((b) => b.unlocked).map((b) => b.id),
      containsAll(['first_swap', 'reclaim_1h', 'streak_3']),
    );
    expect(profile.quests.length, 4);
    expect(profile.quests[1].completed, isTrue); // 90m >= 60m quest
  });

  test(
      'GamificationService awards +30 XP per new place and unlocks City Explorer',
      () {
    final now = DateTime(2026, 12, 20, 12, 0);
    final places = [
      KnownPlace(
        id: 'p1',
        name: 'Third Wave Coffee',
        bucket: LifeBucket.thirdPlaceSocial,
        latitude: 12.97,
        longitude: 77.59,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      KnownPlace(
        id: 'p2',
        name: 'Cubbon Park',
        bucket: LifeBucket.fitness,
        latitude: 12.98,
        longitude: 77.59,
        createdAt: now.subtract(const Duration(days: 5)),
      ),
      KnownPlace(
        id: 'p3',
        name: 'Pottery Studio',
        bucket: LifeBucket.thirdPlaceSocial,
        latitude: 12.96,
        longitude: 77.60,
        createdAt: now.subtract(const Duration(days: 10)),
      ),
    ];

    final profile = GamificationService.instance.compute(
      stays: const [],
      swaps: const [],
      knownPlaces: places,
      now: now,
    );

    expect(profile.newPlacesThisMonth, 3);
    expect(profile.xp, 90);
    expect(
      profile.badges.any((b) => b.id == 'city_explorer' && b.unlocked),
      isTrue,
    );
  });

  test('ReclaimLogService logs swaps and computes weekly stats', () async {
    final suggestion = ActivitySuggestionsService.catalog.first;
    await ReclaimLogService.instance.logSwap(suggestion);

    final stats = await ReclaimLogService.instance.getWeeklyStats();
    expect(stats.swapCount, 1);
    expect(stats.totalMinutes, suggestion.durationMinutes);
  });

  test('PlaceActivityService supports place categories and custom activities',
      () async {
    await PlaceActivityService.instance.loadCustomActivities();
    final homeDefaults =
        PlaceActivityService.instance.activitiesForBucket(LifeBucket.home);
    expect(homeDefaults, contains('Working from Home'));
    expect(homeDefaults, contains('Doomscrolling'));

    await PlaceActivityService.instance
        .addCustomActivity(LifeBucket.home, 'Guitar Practice');
    final updated =
        PlaceActivityService.instance.activitiesForBucket(LifeBucket.home);
    expect(updated, contains('Guitar Practice'));
  });

  testWidgets('TimelineScreen shows neutral place chips and multi-select',
      (tester) async {
    final t0 = DateTime(2026, 12, 20, 9, 0);
    final provider = _FakeLifeRoiProvider(
      stays: [
        StayPoint(
          id: 'home-1',
          placeLabel: 'Home',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 2)),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: TimelineScreen())),
      ),
    );

    // Neutral default: no Doomscrolling assumption until selected.
    expect(find.text('What did you do here? (optional)'), findsOneWidget);
    expect(find.text('Explore alternatives to Doomscrolling'), findsNothing);
    expect(find.text('Working from Home'), findsOneWidget);
    expect(find.text('Doomscrolling'), findsOneWidget);

    // Select multiple activities.
    await tester.ensureVisible(find.text('Working from Home'));
    await tester.tap(find.text('Working from Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Doomscrolling'));
    await tester.tap(find.text('Doomscrolling'));
    await tester.pumpAndSettle();

    expect(find.text('Activities (2 selected)'), findsOneWidget);
    expect(find.text('Explore alternatives to Doomscrolling'), findsOneWidget);

    await tester.ensureVisible(find.text('Fitness'));
    await tester.tap(find.text('Fitness'));
    await tester.pumpAndSettle();

    expect(find.text('No stops in Fitness'), findsOneWidget);
    expect(find.text('Show All Stops'), findsOneWidget);
  });

  testWidgets('TimelineScreen clubs same-day stays at same place',
      (tester) async {
    final t1 = DateTime(2026, 12, 20, 8, 0);
    final t2 = DateTime(2026, 12, 20, 18, 0);
    final provider = _FakeLifeRoiProvider(
      stays: [
        StayPoint(
          id: 'home-evening',
          placeLabel: 'Home',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t2,
          endTime: t2.add(const Duration(hours: 2)),
        ),
        StayPoint(
          id: 'home-morning',
          placeLabel: 'Home',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t1,
          endTime: t1.add(const Duration(hours: 2)),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: TimelineScreen())),
      ),
    );

    expect(find.textContaining('2 windows'), findsOneWidget);
    expect(find.text('4h 0m'), findsOneWidget);
  });

  testWidgets('WeeklyDigestScreen logs reclaimed swap on I did this tap',
      (tester) async {
    final t0 = DateTime(2026, 12, 19, 10, 0);
    final provider = _FakeLifeRoiProvider(
      stays: [
        StayPoint(
          id: 'home-1',
          placeLabel: 'Home',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 10)),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: WeeklyDigestScreen())),
      ),
    );

    await tester.drag(find.byType(ListView).first, const Offset(0, -800));
    await tester.pumpAndSettle();

    final button = find.text('I did this').first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(provider.reclaimStats.swapCount, 1);
    expect(find.textContaining('reclaimed'), findsWidgets);
  });

  testWidgets('SettingsScreen confirms before clearing all local data',
      (tester) async {
    final provider = _FakeLifeRoiProvider(stays: []);

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
      ),
    );

    final clearTile = find.text('Clear Demo Data');
    await tester.scrollUntilVisible(
      clearTile,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(clearTile);
    await tester.pumpAndSettle();
    await tester.tap(clearTile);
    await tester.pumpAndSettle();

    expect(find.text('Clear Demo Data?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(provider.cleared, isFalse);
  });

  testWidgets('SwapTimerScreen completes swap and logs reclaimed minutes',
      (tester) async {
    final provider = _FakeLifeRoiProvider(stays: []);
    final suggestion = ActivitySuggestionsService.catalog.first;

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  ctx,
                  MaterialPageRoute(
                    builder: (_) => SwapTimerScreen(suggestion: suggestion),
                  ),
                ),
                child: const Text('Open Timer'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Timer'));
    await tester.pumpAndSettle();

    expect(find.text('Phone-Down Mode'), findsOneWidget);
    await tester.tap(find.text('30m'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+5m'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete'));
    await tester.pumpAndSettle();

    expect(provider.reclaimStats.swapCount, 1);
    expect(provider.reclaimStats.totalMinutes, 35);
  });

  testWidgets('Timeline and Mirror render cleanly on narrow 320px phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final t0 = DateTime(2026, 12, 20, 9, 0);
    final provider = _FakeLifeRoiProvider(
      stays: [
        StayPoint(
          id: 'live-1',
          placeLabel: 'Very Long Coffee Shop Name Downtown',
          calendarTitle: 'Deep Work',
          bucket: LifeBucket.thirdPlaceSocial,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 2)),
          isOngoing: true,
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(body: TimelineScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('● LIVE'), findsOneWidget);

    await tester.pumpWidget(
      ChangeNotifierProvider<LifeRoiProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(body: WeeklyDigestScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.text('7D'), findsOneWidget);
    expect(find.text('30D'), findsOneWidget);
  });

  test('VibeCheckService stamps and loads today journal vibes', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 20, 16, 30);
    await VibeCheckService.instance.logVibe(
      preset: VibeCheckService.presets.first,
      note: 'Shipped Close Circle',
      now: now,
    );
    final today = await VibeCheckService.instance.loadTodayEntries(now: now);
    expect(today.length, 1);
    expect(today.first.label, 'Deep Focus');
    expect(today.first.note, 'Shipped Close Circle');
  });

  test('DuoService Close Circle supports up to maxCircleSize friends',
      () async {
    SharedPreferences.setMockInitialValues({});
    for (var i = 1; i <= DuoService.maxCircleSize; i++) {
      final res = await DuoService.instance.addPartnerToCircle(
        DuoPartner(
          code: 'ROI-0000${i.toString().padLeft(2, '0')}',
          name: 'Friend $i',
          level: i,
          levelTitle: 'Explorer',
          streakDays: i,
          reclaimedMinutes: i * 30,
          updatedAt: DateTime(2026, 12, 20),
        ),
      );
      expect(res.error, isNull);
    }
    final extra = await DuoService.instance.addPartnerToCircle(
      DuoPartner(
        code: 'ROI-999999',
        name: 'Friend Extra',
        level: 1,
        levelTitle: 'Explorer',
        streakDays: 1,
        reclaimedMinutes: 15,
        updatedAt: DateTime(2026, 12, 20),
      ),
    );
    expect(extra.error, isNotNull);
    expect(extra.circle.length, DuoService.maxCircleSize);
  });

  test('AppUpdateService.isVersionNewer compares semantic versions accurately', () {
    expect(AppUpdateService.isVersionNewer('1.0.5', '1.0.0'), isTrue);
    expect(AppUpdateService.isVersionNewer('v1.1.0', '1.0.9'), isTrue);
    expect(AppUpdateService.isVersionNewer('1.0.0', '1.0.0'), isFalse);
    expect(AppUpdateService.isVersionNewer('1.0.0', '1.0.2'), isFalse);
  });

  testWidgets('JournalStoriesBar shows friend vibe and flips pages on tap',
      (tester) async {
    final friend = DuoPartner(
      code: 'ROI-123456',
      name: 'Sam',
      level: 3,
      levelTitle: 'Explorer',
      streakDays: 5,
      reclaimedMinutes: 120,
      latestVibeEmoji: '📖',
      latestVibeLabel: 'Reading',
      latestVibeNote: 'Atomic Habits',
      latestVibeAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JournalStoriesBar(
            myName: 'Alex',
            myProfile: GamificationService.instance.compute(
              stays: const [],
              swaps: const [],
            ),
            myReclaimedHours: '1.5',
            todayStays: const [],
            todayVibes: const [],
            circle: [friend],
            onTapVibeCheck: () {},
          ),
        ),
      ),
    );

    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('Reading'), findsOneWidget);

    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();
    expect(find.text('📖 Reading'), findsOneWidget);
    expect(find.text('"Atomic Habits"'), findsOneWidget);

    // Tap right-side next button to flip to WEEKLY RHYTHM
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('WEEKLY RHYTHM'), findsOneWidget);
  });

  test('MysteryPlaceService clusters repeated unlabeled visits within 80m',
      () {
    final now = DateTime(2026, 12, 20, 10, 0);
    final stays = [
      StayPoint(
        id: 'm1',
        placeLabel: '12th Main Rd',
        bucket: LifeBucket.untagged,
        latitude: 12.9716,
        longitude: 77.5946,
        address: 'Third Wave Coffee, Indiranagar',
        startTime: now.subtract(const Duration(days: 2)),
        endTime: now.subtract(const Duration(days: 2)).add(
              const Duration(minutes: 45),
            ),
      ),
      StayPoint(
        id: 'm2',
        placeLabel: '12th Main Rd',
        bucket: LifeBucket.untagged,
        latitude: 12.9717,
        longitude: 77.5947,
        address: 'Third Wave Coffee, Indiranagar',
        startTime: now.subtract(const Duration(days: 1)),
        endTime: now.subtract(const Duration(days: 1)).add(
              const Duration(minutes: 30),
            ),
      ),
    ];

    final clusters = MysteryPlaceService.instance.findMysteryClusters(stays);
    expect(clusters.length, 1);
    expect(clusters.first.visitCount, 2);
    expect(clusters.first.totalMinutes, 75);
    expect(clusters.first.suggestedName, 'Third Wave Coffee');
  });

  test('WifiAwarenessService stores and removes place-to-SSID bindings',
      () async {
    SharedPreferences.setMockInitialValues({});
    await WifiAwarenessService.instance.bindWifiToPlace('home-1', '"MyHomeWiFi"');
    final bindings = await WifiAwarenessService.instance.getBindings();
    expect(bindings['home-1'], 'MyHomeWiFi');

    await WifiAwarenessService.instance.unbindPlace('home-1');
    final after = await WifiAwarenessService.instance.getBindings();
    expect(after.containsKey('home-1'), isFalse);
  });

  test('BiometricPrivacyService persists lock preference', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await BiometricPrivacyService.instance.isLockEnabled(), isFalse);
    await BiometricPrivacyService.instance.setLockEnabled(true);
    expect(await BiometricPrivacyService.instance.isLockEnabled(), isTrue);
  });

  test('DuoPartner serializes and restores liveStatus', () {
    final partner = DuoPartner(
      code: 'ROI-LIVE12',
      name: 'Maya',
      level: 4,
      levelTitle: 'Architect',
      streakDays: 7,
      reclaimedMinutes: 180,
      liveStatus: 'In 15m Swap Timer',
      liveStatusAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final restored = DuoPartner.fromJson(partner.toJson());
    expect(restored.liveStatus, 'In 15m Swap Timer');
    expect(restored.hasLiveStatus, isTrue);
  });

  test('VibeCheckService auto-expires stories after 24 hours', () async {
    SharedPreferences.setMockInitialValues({});
    final t0 = DateTime(2026, 12, 20, 10, 0);
    await VibeCheckService.instance.logVibe(
      preset: VibeCheckService.presets.first,
      note: 'Morning focus',
      now: t0,
    );

    final activeBefore = await VibeCheckService.instance.loadEntries(
      now: t0.add(const Duration(hours: 23)),
    );
    expect(activeBefore.length, 1);
    expect(activeBefore.first.remainingLabel(t0.add(const Duration(hours: 23))),
        '1h left');

    final activeAfter = await VibeCheckService.instance.loadEntries(
      now: t0.add(const Duration(hours: 25)),
    );
    expect(activeAfter, isEmpty);
  });

  test('DuoService supports multiple close groups and admin join approval',
      () async {
    SharedPreferences.setMockInitialValues({});
    final family = await DuoService.instance.createGroup(
      name: 'Family',
      emoji: '🏡',
      adminCode: 'ROI-ADMIN1',
      isPublic: false,
    );
    final gym = await DuoService.instance.createGroup(
      name: 'Gym Crew',
      emoji: '🏋️',
      adminCode: 'ROI-ADMIN1',
      isPublic: true,
    );

    final groups = await DuoService.instance.loadGroups();
    expect(groups.length, 2);
    expect(gym.isAdmin('ROI-ADMIN1'), isTrue);
    expect(gym.isPublic, isTrue);

    await DuoService.instance.toggleMemberInGroup(
      groupId: family.id,
      memberCode: 'ROI-SIS999',
    );
    final afterToggle = await DuoService.instance.loadGroups();
    expect(
      afterToggle.firstWhere((g) => g.id == family.id).memberCodes,
      contains('ROI-SIS999'),
    );

    // Simulate a pending public group join request & admin approval.
    final withPending = gym.copyWith(
      pendingRequests: [
        GroupJoinRequest(
          code: 'ROI-NEW777',
          name: 'Alex',
          requestedAt: DateTime.now(),
        ),
      ],
    );
    final resolved = await DuoService.instance.resolveJoinRequest(
      group: withPending,
      requesterCode: 'ROI-NEW777',
      approve: true,
    );
    final updatedGym = resolved.firstWhere((g) => g.id == gym.id);
    expect(updatedGym.pendingRequests, isEmpty);
    expect(updatedGym.memberCodes, contains('ROI-NEW777'));
  });

  test('PlannedEventService reconciles stays and computes achievement ratio',
      () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 12, 20, 18, 0);
    await PlannedEventService.instance.saveEvents([
      PlannedEvent(
        id: 'ev1',
        title: 'Gym Session',
        placeName: 'Gold Gym',
        latitude: 12.9716,
        longitude: 77.5946,
        bucket: LifeBucket.fitness,
        scheduledAt: now.subtract(const Duration(hours: 3)),
        durationMinutes: 60,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      PlannedEvent(
        id: 'ev2',
        title: 'Coffee Catchup',
        placeName: 'Blue Tokai',
        latitude: 12.9900,
        longitude: 77.6200,
        bucket: LifeBucket.thirdPlaceSocial,
        scheduledAt: now.subtract(const Duration(hours: 5)),
        durationMinutes: 60,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      PlannedEvent(
        id: 'ev3',
        title: 'Dinner',
        placeName: 'Bistro',
        latitude: 12.9800,
        longitude: 77.6000,
        bucket: LifeBucket.thirdPlaceSocial,
        scheduledAt: now.add(const Duration(hours: 2)),
        durationMinutes: 60,
        createdAt: now,
      ),
    ]);

    final stays = [
      StayPoint(
        id: 's-gym',
        placeLabel: 'Gold Gym',
        bucket: LifeBucket.fitness,
        latitude: 12.9716,
        longitude: 77.5946,
        startTime: now.subtract(const Duration(hours: 3)),
        endTime: now.subtract(const Duration(hours: 2)),
      ),
    ];

    final reconciled = await PlannedEventService.instance.reconcileWithStays(
      stays,
      now: now,
    );
    final stats = PlannedEventService.instance.computeStats(
      reconciled,
      now: now,
    );
    expect(stats.completedCount, 1);
    expect(stats.missedCount, 1);
    expect(stats.upcomingCount, 1);
    expect(stats.percent, 50);
  });
}
