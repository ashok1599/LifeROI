import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/planned_event.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import '../models/weekly_digest.dart';
import '../services/activity_suggestions_service.dart';
import '../services/api_gateway_client.dart';
import '../services/app_update_service.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../services/demo_data_service.dart';
import '../services/duo_service.dart';
import '../services/firestore_sync_service.dart';
import '../services/gamification_service.dart';
import '../services/home_widget_service.dart';
import '../services/location_tracking_service.dart';
import '../services/mystery_place_service.dart';
import '../services/notification_service.dart';
import '../services/place_activity_service.dart';
import '../services/planned_event_service.dart';
import '../services/reclaim_log_service.dart';
import '../services/sync_orchestrator.dart';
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
  SocialUsageSummary _socialUsage =
      const SocialUsageSummary(hasPermission: false);
  DuoPartner? _duoPartner;
  List<DuoPartner> _closeCircle = [];
  List<CloseGroup> _closeGroups = [];
  String? _activeGroupId;
  List<CloseGroup> _publicGroups = [];
  List<VibeCheckEntry> _todayVibes = [];
  List<PlannedEvent> _plannedEvents = [];
  PlannedAchievementStats _achievementStats = const PlannedAchievementStats(
    totalEvents: 0,
    completedCount: 0,
    missedCount: 0,
    upcomingCount: 0,
  );
  ({String from, DateTime at})? _incomingNudge;
  List<({String code, String name})> _pendingFollowers = [];
  String? _liveTransitLabel;
  AppReleaseInfo? _pendingUpdate;
  String _myDisplayName = 'You';
  String _myConnectCode = '';
  bool _isLoading = false;
  bool _isTracking = false;
  bool _autoPilotEnabled = true;
  bool _autoStartAttempted = false;
  StreamSubscription<({String from, DateTime at})?>? _nudgeSub;
  StreamSubscription<DuoPartner?>? _partnerSub;
  String? _watchedPartnerCode;
  String? _watchedMyCode;

  static const String _autoPilotPref = 'auto_pilot_enabled';

  List<StayPoint> get stays => _stays;
  List<TransitLeg> get legs => _legs;
  List<KnownPlace> get knownPlaces => _knownPlaces;
  WeeklyDigest? get weeklyDigest => _weeklyDigest;
  ReclaimStats get reclaimStats => _reclaimStats;
  GamificationProfile get gamification => _gamification;
  SocialUsageSummary get socialUsage => _socialUsage;
  DuoPartner? get duoPartner => _duoPartner;
  List<DuoPartner> get closeCircle => _closeCircle;
  List<CloseGroup> get closeGroups => _closeGroups;
  String? get activeGroupId => _activeGroupId;
  List<CloseGroup> get publicGroups => _publicGroups;

  List<DuoPartner> get filteredCircle {
    if (_activeGroupId == null) return _closeCircle;
    final grp = _closeGroups.where((g) => g.id == _activeGroupId).firstOrNull;
    if (grp == null) return _closeCircle;
    final set = grp.memberCodes.map((c) => c.toUpperCase()).toSet();
    return _closeCircle
        .where((p) => p.code != null && set.contains(p.code!.toUpperCase()))
        .toList();
  }

  List<VibeCheckEntry> get todayVibes => _todayVibes;
  List<PlannedEvent> get plannedEvents => _plannedEvents;
  List<PlannedEvent> get upcomingEvents =>
      _plannedEvents.where((e) => e.isUpcoming).toList();
  PlannedAchievementStats get achievementStats => _achievementStats;
  ({String from, DateTime at})? get incomingNudge => _incomingNudge;
  List<({String code, String name})> get pendingFollowers => _pendingFollowers;
  String? get liveTransitLabel => _liveTransitLabel;
  AppReleaseInfo? get pendingUpdate => _pendingUpdate;
  String get myDisplayName => _myDisplayName;
  String get myConnectCode => _myConnectCode;
  bool get isLoading => _isLoading;
  bool get isTracking => _isTracking;
  bool get autoPilotEnabled => _autoPilotEnabled;

  List<StayPoint> get untaggedStays =>
      _stays.where((s) => s.needsTagging).toList();

  List<MysteryCluster> get mysteryClusters =>
      MysteryPlaceService.instance.findMysteryClusters(_stays);

  Future<void> loadLast30Days() async {
    _isLoading = true;
    notifyListeners();

    final now = DateTime.now();
    final thirtyDaysAgo = now.subtract(const Duration(days: 30));
    final sevenDaysAgo = now.subtract(const Duration(days: 7));

    await DatabaseService.instance.deduplicateOverlappingStays();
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
    _socialUsage = await UsageStatsService.instance.getSocialUsageSummary();
    _myConnectCode = await DuoService.instance.getOrCreateMyConnectCode(
      uid: AuthService.instance.currentUser?.uid,
    );
    _closeCircle = await DuoService.instance.loadCircle();
    _closeGroups = await DuoService.instance.loadGroups();
    _duoPartner = _closeCircle.isNotEmpty
        ? _closeCircle.first
        : await DuoService.instance.loadPartner();
    _todayVibes = await VibeCheckService.instance.loadTodayEntries(now: now);
    _plannedEvents = await PlannedEventService.instance.reconcileWithStays(
      _stays,
      now: now,
    );
    _achievementStats = PlannedEventService.instance.computeStats(
      _plannedEvents,
      now: now,
    );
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

    final seenPermIntro = prefs.getBool('permission_intro_seen_v1') ?? false;
    if (_autoPilotEnabled && !LocationTrackingService.instance.isRunning) {
      if (await LocationTrackingService.instance.hasLocationPermission()) {
        await LocationTrackingService.instance.startTracking();
      } else if (seenPermIntro && !_autoStartAttempted) {
        _autoStartAttempted = true;
        await LocationTrackingService.instance.enableAutoPilot();
      }
    }
    _isTracking = LocationTrackingService.instance.isRunning;
    _isLoading = false;
    notifyListeners();

    // Flush any queued offline mutations, then sync to Cloud Firestore.
    await SyncOrchestrator.instance.flushPending();
    await FirestoreSyncService.instance.syncAll(
      stays: _stays,
      legs: _legs,
      places: _knownPlaces,
    );
    await _publishMyDuoSnapshot();
    _ensureDuoStreams();
    if (_myConnectCode.isNotEmpty) {
      _incomingNudge =
          await DuoService.instance.fetchIncomingNudge(_myConnectCode);
      if (_incomingNudge != null) {
        await NotificationService.instance.sendFriendNudgeNotification(
          _incomingNudge!.from,
          _incomingNudge!.at,
        );
      }
      _pendingFollowers = await DuoService.instance.fetchPendingFollowers(
        myCode: _myConnectCode,
        currentCircle: _closeCircle,
      );
      _closeGroups =
          await DuoService.instance.syncGroupsWithRemote(_myConnectCode);
      if (_pendingFollowers.isNotEmpty) {
        await NotificationService.instance.sendNewFollowerNotification(
          _pendingFollowers.first.name,
          _pendingFollowers.first.code,
        );
      }
      notifyListeners();
    }

    final ongoingStay = await DatabaseService.instance.getOngoingStay();
    if (ongoingStay == null) {
      final pings = await DatabaseService.instance.getRecentPings(limit: 2);
      if (pings.isNotEmpty &&
          now.difference(pings.first.timestamp).inMinutes <= 10 &&
          pings.first.speedMps >= 0.8) {
        _liveTransitLabel = pings.first.speedMps >= 4.5
            ? '🚗 In Transit · Live'
            : '🚶 Walking · Live';
        notifyListeners();
      } else {
        _liveTransitLabel = null;
      }
    } else {
      _liveTransitLabel = null;
    }

    final updateCheck = await AppUpdateService.instance.checkForUpdateIfDue();
    if (updateCheck?.availableRelease != null) {
      _pendingUpdate = updateCheck!.availableRelease;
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
    await SyncOrchestrator.instance.enqueueKnownPlace(place);
    await SyncOrchestrator.instance.enqueueStay(
      stay.copyWith(
        placeLabel: placeName.trim(),
        bucket: bucket,
        knownPlaceId: placeId,
      ),
    );
    await loadLast30Days();
  }

  Future<void> claimMysteryCluster({
    required MysteryCluster cluster,
    required String placeName,
    required LifeBucket bucket,
  }) async {
    final cleanName = placeName.trim();
    if (cleanName.isEmpty) return;
    final placeId = _uuid.v4();
    final place = KnownPlace(
      id: placeId,
      name: cleanName,
      bucket: bucket,
      latitude: cluster.latitude,
      longitude: cluster.longitude,
      address: cluster.address,
      visitCount: cluster.visitCount,
      createdAt: DateTime.now(),
    );
    await DatabaseService.instance.upsertKnownPlace(place);
    await SyncOrchestrator.instance.enqueueKnownPlace(place);

    for (final stayId in cluster.stayIds) {
      await DatabaseService.instance.tagStayAndPlace(
        stayId: stayId,
        placeLabel: cleanName,
        bucket: bucket,
        knownPlaceId: placeId,
      );
    }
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
    final idx = _stays.indexWhere((s) => s.id == stayId);
    if (idx != -1) {
      await SyncOrchestrator.instance.enqueueStay(
        _stays[idx].copyWith(mood: mood, moodNote: note),
      );
    }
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
    _closeGroups = await DuoService.instance.loadGroups();
    _duoPartner = _closeCircle.isNotEmpty ? _closeCircle.first : null;
    if (_myConnectCode.isNotEmpty) {
      _incomingNudge =
          await DuoService.instance.fetchIncomingNudge(_myConnectCode);
      _pendingFollowers = await DuoService.instance.fetchPendingFollowers(
        myCode: _myConnectCode,
        currentCircle: _closeCircle,
      );
      _closeGroups =
          await DuoService.instance.syncGroupsWithRemote(_myConnectCode);
    }
    notifyListeners();
  }

  Future<({bool ok, String? error})> followBack(String code) =>
      joinDuoWithResult(code);

  void dismissPendingUpdate() {
    _pendingUpdate = null;
    notifyListeners();
  }

  Future<bool> pingGpsNow() async {
    final res = await LocationTrackingService.instance.pingNow();
    if (res.ok) {
      if (res.speedMps >= 0.8) {
        _liveTransitLabel =
            res.speedMps >= 4.5 ? '🚗 In Transit · Live' : '🚶 Walking · Live';
      }
      await loadLast30Days();
    }
    return res.ok;
  }

  Future<void> deleteStay(String id) async {
    await DatabaseService.instance.deleteStayPoint(id);
    await loadLast30Days();
  }

  Future<void> renameStay(StayPoint stay, String newLabel) async {
    final trimmed = newLabel.trim();
    if (trimmed.isEmpty) return;
    await DatabaseService.instance.upsertStayPoint(
      stay.copyWith(placeLabel: trimmed),
    );
    await loadLast30Days();
  }

  Future<void> logVibeCheck(
    VibePreset preset, {
    String? note,
    String? photoPath,
  }) async {
    await VibeCheckService.instance.logVibe(
      preset: preset,
      note: note,
      photoPath: photoPath,
    );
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

  void _ensureDuoStreams() {
    if (_myConnectCode.isNotEmpty && _watchedMyCode != _myConnectCode) {
      _watchedMyCode = _myConnectCode;
      _nudgeSub?.cancel();
      _nudgeSub = DuoService.instance
          .watchIncomingNudges(_myConnectCode)
          .listen((nudge) {
        if (nudge == null) return;
        final isNew = _incomingNudge == null ||
            nudge.at.isAfter(_incomingNudge!.at);
        _incomingNudge = nudge;
        if (isNew) {
          NotificationService.instance.sendFriendNudgeNotification(
            nudge.from,
            nudge.at,
          );
          notifyListeners();
        }
      });
    }

    final partnerCode = _duoPartner?.code;
    if (partnerCode != null &&
        partnerCode.isNotEmpty &&
        _watchedPartnerCode != partnerCode) {
      _watchedPartnerCode = partnerCode;
      _partnerSub?.cancel();
      _partnerSub = DuoService.instance
          .watchPartnerPresence(partnerCode)
          .listen((updated) {
        if (updated == null) return;
        _duoPartner = updated;
        final idx = _closeCircle.indexWhere(
          (p) => p.code?.toUpperCase() == partnerCode.toUpperCase(),
        );
        if (idx != -1) {
          _closeCircle = List<DuoPartner>.from(_closeCircle)..[idx] = updated;
        }
        notifyListeners();
      });
    }
  }

  Future<void> publishLiveStatus(String? status) async {
    if (_myConnectCode.isEmpty) return;
    await DuoService.instance.publishLiveStatus(
      myCode: _myConnectCode,
      status: status,
    );
  }

  void setActiveGroupId(String? groupId) {
    _activeGroupId = groupId;
    notifyListeners();
  }

  Future<CloseGroup> createCloseGroup({
    required String name,
    String emoji = '👥',
    bool isPublic = false,
    List<String> memberCodes = const [],
  }) async {
    final grp = await DuoService.instance.createGroup(
      name: name,
      emoji: emoji,
      adminCode: _myConnectCode,
      isPublic: isPublic,
      initialMemberCodes: memberCodes,
    );
    _closeGroups = await DuoService.instance.loadGroups();
    notifyListeners();
    return grp;
  }

  Future<void> deleteCloseGroup(String groupId) async {
    _closeGroups = await DuoService.instance.deleteGroup(groupId);
    if (_activeGroupId == groupId) _activeGroupId = null;
    notifyListeners();
  }

  Future<void> toggleMemberInGroup({
    required String groupId,
    required String memberCode,
  }) async {
    _closeGroups = await DuoService.instance.toggleMemberInGroup(
      groupId: groupId,
      memberCode: memberCode,
    );
    notifyListeners();
  }

  Future<void> refreshPublicGroups() async {
    _publicGroups = await DuoService.instance.fetchPublicGroups();
    notifyListeners();
  }

  Future<({bool ok, String message})> requestJoinPublicGroup(
    String groupCode,
  ) async {
    return DuoService.instance.requestJoinPublicGroup(
      groupCode: groupCode,
      myCode: _myConnectCode,
      myName: _myDisplayName,
    );
  }

  Future<void> resolveGroupJoinRequest({
    required CloseGroup group,
    required String requesterCode,
    required bool approve,
  }) async {
    _closeGroups = await DuoService.instance.resolveJoinRequest(
      group: group,
      requesterCode: requesterCode,
      approve: approve,
    );
    if (approve) {
      await joinDuoWithResult(requesterCode);
    }
    notifyListeners();
  }

  Future<void> addPlannedEvent({
    required String title,
    required String placeName,
    required double latitude,
    required double longitude,
    required LifeBucket bucket,
    required DateTime scheduledAt,
    int durationMinutes = 60,
  }) async {
    await PlannedEventService.instance.addEvent(
      title: title,
      placeName: placeName,
      latitude: latitude,
      longitude: longitude,
      bucket: bucket,
      scheduledAt: scheduledAt,
      durationMinutes: durationMinutes,
    );
    _plannedEvents = await PlannedEventService.instance.loadEvents();
    _achievementStats = PlannedEventService.instance.computeStats(_plannedEvents);
    notifyListeners();
  }

  Future<void> setPlannedEventStatus(
    String eventId,
    PlannedEventStatus status,
  ) async {
    _plannedEvents =
        await PlannedEventService.instance.setStatus(eventId, status);
    _achievementStats = PlannedEventService.instance.computeStats(_plannedEvents);
    notifyListeners();
  }

  Future<void> deletePlannedEvent(String eventId) async {
    _plannedEvents = await PlannedEventService.instance.deleteEvent(eventId);
    _achievementStats = PlannedEventService.instance.computeStats(_plannedEvents);
    notifyListeners();
  }

  @override
  void dispose() {
    _nudgeSub?.cancel();
    _partnerSub?.cancel();
    super.dispose();
  }
}
