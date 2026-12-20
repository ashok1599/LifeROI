import 'dart:convert';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../models/weekly_digest.dart';
import 'api_gateway_client.dart';
import 'firestore_sync_service.dart';
import 'gamification_service.dart';
import 'vibe_check_service.dart';

class DuoPartner {
  final String? code;
  final String name;
  final int level;
  final String levelTitle;
  final int streakDays;
  final int reclaimedMinutes;
  final Map<String, int> bucketMinutes;
  final List<String> topActivities;
  final String? latestVibeEmoji;
  final String? latestVibeLabel;
  final String? latestVibeNote;
  final DateTime? latestVibeAt;
  final String? liveStatus;
  final DateTime? liveStatusAt;
  final DateTime updatedAt;

  const DuoPartner({
    this.code,
    required this.name,
    required this.level,
    required this.levelTitle,
    required this.streakDays,
    required this.reclaimedMinutes,
    this.bucketMinutes = const {},
    this.topActivities = const [],
    this.latestVibeEmoji,
    this.latestVibeLabel,
    this.latestVibeNote,
    this.latestVibeAt,
    this.liveStatus,
    this.liveStatusAt,
    required this.updatedAt,
  });

  bool get hasLiveStatus =>
      liveStatus != null &&
      liveStatus!.trim().isNotEmpty &&
      (liveStatusAt == null ||
          DateTime.now().difference(liveStatusAt!).inMinutes < 120);

  bool get hasRecentVibe =>
      latestVibeLabel != null &&
      latestVibeLabel!.isNotEmpty &&
      (latestVibeAt == null ||
          DateTime.now().difference(latestVibeAt!).inHours < 24);

  String get formattedReclaimedHours =>
      (reclaimedMinutes / 60.0).toStringAsFixed(1);

  double hoursForBucket(LifeBucket bucket) =>
      (bucketMinutes[bucket.name] ?? 0) / 60.0;

  Map<String, dynamic> toJson() => {
        if (code != null && code!.isNotEmpty) 'c': code,
        'n': name,
        'l': level,
        'lt': levelTitle,
        's': streakDays,
        'r': reclaimedMinutes,
        if (bucketMinutes.isNotEmpty) 'bm': bucketMinutes,
        if (topActivities.isNotEmpty) 'ta': topActivities,
        if (latestVibeEmoji != null) 've': latestVibeEmoji,
        if (latestVibeLabel != null) 'vl': latestVibeLabel,
        if (latestVibeNote != null && latestVibeNote!.isNotEmpty)
          'vn': latestVibeNote,
        if (latestVibeAt != null) 'vt': latestVibeAt!.toIso8601String(),
        if (liveStatus != null && liveStatus!.isNotEmpty) 'ls': liveStatus,
        if (liveStatusAt != null) 'lst': liveStatusAt!.toIso8601String(),
        'u': updatedAt.toIso8601String(),
      };

  factory DuoPartner.fromJson(Map<String, dynamic> json) {
    final rawBm = json['bm'] as Map<String, dynamic>?;
    final parsedBm = <String, int>{};
    if (rawBm != null) {
      for (final e in rawBm.entries) {
        parsedBm[e.key] = (e.value as num?)?.toInt() ?? 0;
      }
    }
    final rawTa = json['ta'] as List<dynamic>?;
    final parsedTa =
        rawTa?.map((e) => e.toString()).toList() ?? const <String>[];

    return DuoPartner(
      code: json['c'] as String?,
      name: (json['n'] as String?) ?? 'Friend',
      level: (json['l'] as num?)?.toInt() ?? 1,
      levelTitle: (json['lt'] as String?) ?? 'Observer',
      streakDays: (json['s'] as num?)?.toInt() ?? 0,
      reclaimedMinutes: (json['r'] as num?)?.toInt() ?? 0,
      bucketMinutes: parsedBm,
      topActivities: parsedTa,
      latestVibeEmoji: json['ve'] as String?,
      latestVibeLabel: json['vl'] as String?,
      latestVibeNote: json['vn'] as String?,
      latestVibeAt: DateTime.tryParse((json['vt'] as String?) ?? ''),
      liveStatus: json['ls'] as String?,
      liveStatusAt: DateTime.tryParse((json['lst'] as String?) ?? ''),
      updatedAt:
          DateTime.tryParse((json['u'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}

/// Privacy-first 2-person Accountability Duo.
/// Invite codes contain ONLY Level, Streak, and Reclaimed Minutes (zero locations).
class DuoService {
  DuoService._();
  static final DuoService instance = DuoService._();

  static const String _partnerKey = 'accountability_duo_partner_v1';
  static const String _circleKey = 'close_circle_partners_v1';
  static const String _groupsKey = 'close_groups_v1';
  static const String _myCodeKey = 'my_unique_connect_code_v1';
  static const int maxCircleSize = 20;
  static const String _prefix = 'LIFEROI-';
  static const String _shortPrefix = 'ROI-';
  static const String _groupPrefix = 'GRP-';
  static const String _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  /// Generates a deterministic 6-char connect code (e.g. `ROI-A7K9M2`) from [uid].
  static String shortCodeForUid(String uid) {
    var hash = 2166136261;
    for (final unit in uid.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    final buf = StringBuffer(_shortPrefix);
    var v = hash;
    for (var i = 0; i < 6; i++) {
      buf.write(_alphabet[v % _alphabet.length]);
      v = (v ~/ _alphabet.length) ^ (hash >> ((i + 1) * 3));
      if (v <= 0) v += 977 * (i + 1);
    }
    return buf.toString();
  }

  Future<String> getOrCreateMyConnectCode({String? uid}) async {
    final prefs = await SharedPreferences.getInstance();
    if (uid != null && uid.trim().isNotEmpty) {
      final code = shortCodeForUid(uid.trim());
      await prefs.setString(_myCodeKey, code);
      return code;
    }
    final existing = prefs.getString(_myCodeKey);
    if (existing != null && existing.startsWith(_shortPrefix)) {
      return existing;
    }
    final rand = math.Random.secure();
    final buf = StringBuffer(_shortPrefix);
    for (var i = 0; i < 6; i++) {
      buf.write(_alphabet[rand.nextInt(_alphabet.length)]);
    }
    final code = buf.toString();
    await prefs.setString(_myCodeKey, code);
    return code;
  }

  DuoPartner buildMySnapshot({
    String? code,
    required String myName,
    required GamificationProfile profile,
    required int weeklyReclaimedMinutes,
    WeeklyDigest? digest,
    List<StayPoint> stays = const [],
    VibeCheckEntry? latestVibe,
  }) {
    final bm = <String, int>{};
    if (digest != null) {
      for (final b in LifeBucket.coreBuckets) {
        final mins = (digest.bucketDurations[b] ?? Duration.zero).inMinutes;
        if (mins > 0) bm[b.name] = mins;
      }
    }

    final activityCounts = <String, int>{};
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    for (final s in stays) {
      if (s.startTime.isBefore(cutoff)) continue;
      for (final a in s.activities) {
        activityCounts[a] = (activityCounts[a] ?? 0) + s.durationMinutes;
      }
    }
    final sortedActivities = activityCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topActivities = sortedActivities.take(3).map((e) => e.key).toList();

    return DuoPartner(
      code: code,
      name: myName.trim().isEmpty ? 'Me' : myName.trim(),
      level: profile.level,
      levelTitle: profile.levelTitle,
      streakDays: profile.streakDays,
      reclaimedMinutes: weeklyReclaimedMinutes,
      bucketMinutes: bm,
      topActivities: topActivities,
      latestVibeEmoji: latestVibe?.emoji,
      latestVibeLabel: latestVibe?.label,
      latestVibeNote: latestVibe?.note,
      latestVibeAt: latestVibe?.timestamp,
      updatedAt: DateTime.now(),
    );
  }

  Future<void> publishMyProfile({
    required String code,
    required String myName,
    required GamificationProfile profile,
    required int weeklyReclaimedMinutes,
    WeeklyDigest? digest,
    List<StayPoint> stays = const [],
    VibeCheckEntry? latestVibe,
  }) async {
    final snap = buildMySnapshot(
      code: code,
      myName: myName,
      profile: profile,
      weeklyReclaimedMinutes: weeklyReclaimedMinutes,
      digest: digest,
      stays: stays,
      latestVibe: latestVibe,
    );
    await FirestoreSyncService.instance.publishDuoProfile(code, snap.toJson());
  }

  String createInviteCode({
    required String myName,
    required GamificationProfile profile,
    required int weeklyReclaimedMinutes,
    WeeklyDigest? digest,
    List<StayPoint> stays = const [],
    VibeCheckEntry? latestVibe,
  }) {
    final payload = buildMySnapshot(
      myName: myName,
      profile: profile,
      weeklyReclaimedMinutes: weeklyReclaimedMinutes,
      digest: digest,
      stays: stays,
      latestVibe: latestVibe,
    );
    final encoded = base64Url.encode(utf8.encode(jsonEncode(payload.toJson())));
    return '$_prefix$encoded';
  }

  /// Extracts `LIFEROI-...` or `ROI-XXXXXX` even if pasted inside a full share message.
  static String extractCode(String raw) {
    final trimmed = raw.trim();
    final longMatch = RegExp(r'LIFEROI-[A-Za-z0-9_=-]+').firstMatch(trimmed);
    if (longMatch != null) return longMatch.group(0)!;
    final shortMatch =
        RegExp(r'ROI-[A-Za-z0-9]{4,10}', caseSensitive: false)
            .firstMatch(trimmed);
    if (shortMatch != null) return shortMatch.group(0)!.toUpperCase();
    return trimmed;
  }

  Future<({DuoPartner? partner, String? error})> connectByCodeWithReason(
    String raw,
  ) async {
    final extracted = extractCode(raw);
    if (extracted.toUpperCase().startsWith(_shortPrefix)) {
      final code = extracted.toUpperCase();
      final remote =
          await FirestoreSyncService.instance.lookupDuoProfileByCode(code);
      if (remote == null) {
        final err = FirestoreSyncService.instance.lastError ?? '';
        if (err.contains('permission-denied')) {
          return (
            partner: null,
            error:
                'Firestore denied access to duo_profiles. Use "Share My Code" (LIFEROI-...) or allow duo_profiles in Firestore rules.',
          );
        }
        return (
          partner: null,
          error:
              'Could not find $code online. Ask your friend to open Mirror once while online, or tap "Share My Code" for an offline LIFEROI-... code.',
        );
      }
      return (partner: DuoPartner.fromJson({...remote, 'c': code}), error: null);
    }

    final parsed = parseInviteCode(extracted);
    if (parsed == null) {
      return (
        partner: null,
        error: 'Invalid code format. Paste a ROI-XXXXXX or LIFEROI-... code.',
      );
    }
    return (partner: parsed, error: null);
  }

  Future<DuoPartner?> connectByCode(String raw) async {
    final res = await connectByCodeWithReason(raw);
    return res.partner;
  }

  DuoPartner? parseInviteCode(String raw) {
    final trimmed = extractCode(raw);
    if (!trimmed.startsWith(_prefix)) return null;
    try {
      final b64 = trimmed.substring(_prefix.length);
      final jsonStr = utf8.decode(base64Url.decode(b64));
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return DuoPartner.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<DuoPartner?> loadPartner() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_partnerKey);
    DuoPartner? localPartner;
    if (raw != null && raw.isNotEmpty) {
      try {
        localPartner = DuoPartner.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }

    // If linked via a short connect code (ROI-XXXXXX), refresh live from Firestore.
    if (localPartner?.code != null &&
        localPartner!.code!.toUpperCase().startsWith(_shortPrefix)) {
      final live = await FirestoreSyncService.instance
          .lookupDuoProfileByCode(localPartner.code!);
      if (live != null) {
        final merged = DuoPartner.fromJson({...live, 'c': localPartner.code});
        await prefs.setString(_partnerKey, jsonEncode(merged.toJson()));
        return merged;
      }
    }

    final remoteFirestore = await FirestoreSyncService.instance.fetchDuoPartner();
    if (remoteFirestore != null) {
      await prefs.setString(_partnerKey, jsonEncode(remoteFirestore));
      return DuoPartner.fromJson(remoteFirestore);
    }
    final remote = await ApiGatewayClient.instance.fetchDuoPartner();
    if (remote != null) {
      await prefs.setString(_partnerKey, jsonEncode(remote));
      return DuoPartner.fromJson(remote);
    }
    return localPartner;
  }

  Future<void> savePartner(DuoPartner partner) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = partner.toJson();
    await prefs.setString(_partnerKey, jsonEncode(payload));
    await FirestoreSyncService.instance.saveDuoPartner(payload);
    await ApiGatewayClient.instance.saveDuoPartner(payload);
  }

  Future<void> clearPartner() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_partnerKey);
    await ApiGatewayClient.instance.clearDuoPartner();
  }

  String _partnerIdentity(DuoPartner p) {
    if (p.code != null && p.code!.trim().isNotEmpty) {
      return p.code!.trim().toUpperCase();
    }
    return 'name:${p.name.trim().toLowerCase()}';
  }

  /// Loads up to [maxCircleSize] Close Circle friends, migrating any legacy Duo partner.
  Future<List<DuoPartner>> loadCircle() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getString(_circleKey);
    final circle = <DuoPartner>[];
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            circle.add(DuoPartner.fromJson(item));
          }
        }
      } catch (_) {}
    }

    if (circle.isEmpty) {
      final legacy = await loadPartner();
      if (legacy != null) {
        circle.add(legacy);
        await prefs.setString(
          _circleKey,
          jsonEncode(circle.map((e) => e.toJson()).toList()),
        );
      }
      return circle;
    }

    // Refresh any ROI-XXXXXX friends live from Firestore.
    var changed = false;
    for (var i = 0; i < circle.length; i++) {
      final p = circle[i];
      if (p.code != null && p.code!.toUpperCase().startsWith(_shortPrefix)) {
        final live = await FirestoreSyncService.instance
            .lookupDuoProfileByCode(p.code!);
        if (live != null) {
          circle[i] = DuoPartner.fromJson({...live, 'c': p.code});
          changed = true;
        }
      }
    }
    if (changed) {
      await prefs.setString(
        _circleKey,
        jsonEncode(circle.map((e) => e.toJson()).toList()),
      );
    }
    return circle;
  }

  Future<({List<DuoPartner> circle, String? error})> addPartnerToCircle(
    DuoPartner partner,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadCircle();
    final id = _partnerIdentity(partner);
    final idx = current.indexWhere((e) => _partnerIdentity(e) == id);
    if (idx >= 0) {
      current[idx] = partner;
    } else {
      if (current.length >= maxCircleSize) {
        return (
          circle: current,
          error:
              'Your Close Circle is full ($maxCircleSize friends max). Remove someone first.',
        );
      }
      current.add(partner);
    }
    await prefs.setString(
      _circleKey,
      jsonEncode(current.map((e) => e.toJson()).toList()),
    );
    await savePartner(partner);
    return (circle: current, error: null);
  }

  Future<List<DuoPartner>> removeFromCircle(DuoPartner partner) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadCircle();
    final id = _partnerIdentity(partner);
    current.removeWhere((e) => _partnerIdentity(e) == id);
    await prefs.setString(
      _circleKey,
      jsonEncode(current.map((e) => e.toJson()).toList()),
    );
    if (current.isEmpty) {
      await clearPartner();
    } else {
      await savePartner(current.first);
    }
    return current;
  }

  /// Sends a gentle nudge to a friend's ROI-XXXXXX profile in Firestore.
  Future<bool> sendNudge({
    required DuoPartner target,
    required String fromName,
    String? emoji,
  }) async {
    final code = target.code;
    if (code == null || !code.toUpperCase().startsWith(_shortPrefix)) {
      return false;
    }
    final sender = fromName.trim().isEmpty ? 'A friend' : fromName.trim();
    await FirestoreSyncService.instance.publishDuoProfile(code, {
      'lastNudgeFrom': emoji != null ? '$sender $emoji' : sender,
      'lastNudgeAt': DateTime.now().toIso8601String(),
    });
    return true;
  }

  Future<({String from, DateTime at})?> fetchIncomingNudge(String myCode) async {
    if (myCode.trim().isEmpty) return null;
    final data = await FirestoreSyncService.instance.lookupDuoProfileByCode(myCode);
    if (data == null) return null;
    final from = data['lastNudgeFrom'] as String?;
    final at = DateTime.tryParse((data['lastNudgeAt'] as String?) ?? '');
    if (from == null || from.isEmpty || at == null) return null;
    if (DateTime.now().difference(at).inHours >= 24) return null;
    return (from: from, at: at);
  }

  /// Notifies [targetCode] in Firestore so they can 1-tap Follow Back.
  Future<void> notifyFollowed({
    required String targetCode,
    required String myCode,
    required String myName,
  }) async {
    if (!targetCode.toUpperCase().startsWith(_shortPrefix) ||
        myCode.trim().isEmpty) {
      return;
    }
    final upperMyCode = myCode.trim().toUpperCase();
    await FirestoreSyncService.instance.publishDuoProfile(targetCode, {
      'followers': {
        upperMyCode: {
          'c': upperMyCode,
          'n': myName.trim().isEmpty ? 'A friend' : myName.trim(),
          'at': DateTime.now().toIso8601String(),
        },
      },
    });
  }

  /// Returns friends who added [myCode] and are not yet in [currentCircle].
  Future<List<({String code, String name})>> fetchPendingFollowers({
    required String myCode,
    required List<DuoPartner> currentCircle,
  }) async {
    if (myCode.trim().isEmpty) return const [];
    final data =
        await FirestoreSyncService.instance.lookupDuoProfileByCode(myCode);
    if (data == null) return const [];
    final raw = data['followers'];
    if (raw is! Map) return const [];

    final existingCodes = currentCircle
        .map((e) => (e.code ?? '').trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet();
    final upperMyCode = myCode.trim().toUpperCase();

    final pending = <({String code, String name})>[];
    for (final entry in raw.entries) {
      final val = entry.value;
      if (val is! Map) continue;
      final code = ((val['c'] as String?) ?? entry.key.toString())
          .trim()
          .toUpperCase();
      if (code.isEmpty ||
          code == upperMyCode ||
          existingCodes.contains(code)) {
        continue;
      }
      final name = ((val['n'] as String?) ?? 'Friend').trim();
      pending.add((code: code, name: name.isEmpty ? 'Friend' : name));
    }
    return pending;
  }

  /// Publishes a lightweight live activity status (e.g. "In 15m Swap Timer").
  Future<void> publishLiveStatus({
    required String myCode,
    String? status,
  }) async {
    final cleanCode = myCode.trim().toUpperCase();
    if (cleanCode.isEmpty) return;
    await FirestoreSyncService.instance.publishDuoProfile(cleanCode, {
      'ls': status?.trim() ?? '',
      'lst': DateTime.now().toIso8601String(),
      'u': DateTime.now().toIso8601String(),
    });
  }

  /// Real-time stream of a partner's DuoProfile updates.
  Stream<DuoPartner?> watchPartnerPresence(String partnerCode) {
    final clean = partnerCode.trim().toUpperCase();
    if (clean.isEmpty) return const Stream.empty();
    return FirestoreSyncService.instance
        .watchDuoProfile(clean)
        .map((data) => data == null ? null : DuoPartner.fromJson(data));
  }

  /// Real-time stream of incoming nudges addressed to [myCode].
  Stream<({String from, DateTime at})?> watchIncomingNudges(String myCode) {
    final clean = myCode.trim().toUpperCase();
    if (clean.isEmpty) return const Stream.empty();
    return FirestoreSyncService.instance.watchDuoProfile(clean).map((data) {
      if (data == null) return null;
      final from = data['lastNudgeFrom'] as String?;
      final at = DateTime.tryParse((data['lastNudgeAt'] as String?) ?? '');
      if (from == null || from.isEmpty || at == null) return null;
      if (DateTime.now().difference(at).inHours >= 24) return null;
      return (from: from, at: at);
    });
  }

  // --- Multiple Close Groups & Admin-Approved Public Groups ---

  String generateGroupCode() {
    final rng = math.Random.secure();
    final chars =
        List.generate(6, (_) => _alphabet[rng.nextInt(_alphabet.length)]).join();
    return '$_groupPrefix$chars';
  }

  Future<List<CloseGroup>> loadGroups() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_groupsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(CloseGroup.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveGroups(List<CloseGroup> groups) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _groupsKey,
      jsonEncode(groups.map((g) => g.toJson()).toList()),
    );
  }

  Future<CloseGroup> createGroup({
    required String name,
    String emoji = '👥',
    required String adminCode,
    bool isPublic = false,
    List<String> initialMemberCodes = const [],
  }) async {
    final cleanName = name.trim().isEmpty ? 'Close Group' : name.trim();
    final cleanAdmin = adminCode.trim().toUpperCase();
    final code = generateGroupCode();
    final members = <String>{
      if (cleanAdmin.isNotEmpty) cleanAdmin,
      ...initialMemberCodes.map((c) => c.trim().toUpperCase()).where((c) => c.isNotEmpty),
    }.toList();

    final group = CloseGroup(
      id: 'grp_${DateTime.now().millisecondsSinceEpoch}',
      name: cleanName,
      emoji: emoji.trim().isEmpty ? '👥' : emoji.trim(),
      code: code,
      adminCode: cleanAdmin,
      isPublic: isPublic,
      memberCodes: members,
      createdAt: DateTime.now(),
    );

    final current = await loadGroups();
    final updated = [...current, group];
    await saveGroups(updated);

    if (isPublic) {
      await FirestoreSyncService.instance.publishGroup(code, group.toJson());
    }
    return group;
  }

  Future<List<CloseGroup>> deleteGroup(String groupId) async {
    final current = await loadGroups();
    final updated = current.where((g) => g.id != groupId).toList();
    await saveGroups(updated);
    return updated;
  }

  Future<List<CloseGroup>> toggleMemberInGroup({
    required String groupId,
    required String memberCode,
  }) async {
    final cleanMember = memberCode.trim().toUpperCase();
    final current = await loadGroups();
    final updated = <CloseGroup>[];
    for (final g in current) {
      if (g.id != groupId) {
        updated.add(g);
        continue;
      }
      final nextMembers = List<String>.from(g.memberCodes);
      if (nextMembers.contains(cleanMember)) {
        nextMembers.remove(cleanMember);
      } else {
        nextMembers.add(cleanMember);
      }
      final nextGroup = g.copyWith(memberCodes: nextMembers);
      updated.add(nextGroup);
      if (nextGroup.isPublic) {
        await FirestoreSyncService.instance.publishGroup(
          nextGroup.code,
          nextGroup.toJson(),
        );
      }
    }
    await saveGroups(updated);
    return updated;
  }

  Future<List<CloseGroup>> fetchPublicGroups() async {
    final docs = await FirestoreSyncService.instance.listPublicGroups();
    return docs.map(CloseGroup.fromJson).toList();
  }

  Future<({bool ok, String message})> requestJoinPublicGroup({
    required String groupCode,
    required String myCode,
    required String myName,
  }) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    if (cleanGroup.isEmpty) {
      return (ok: false, message: 'Enter a valid group code (e.g. GRP-XXXXXX).');
    }
    final data = await FirestoreSyncService.instance.fetchGroupByCode(cleanGroup);
    if (data == null) {
      return (ok: false, message: 'No public group found for $cleanGroup.');
    }
    final group = CloseGroup.fromJson(data);
    if (!group.isPublic) {
      return (ok: false, message: 'This group is private and invite-only.');
    }
    final cleanMyCode = myCode.trim().toUpperCase();
    if (group.memberCodes.contains(cleanMyCode)) {
      return (ok: true, message: 'You are already a member of ${group.name}.');
    }
    final ok = await FirestoreSyncService.instance.requestJoinGroup(
      groupCode: cleanGroup,
      requesterCode: cleanMyCode,
      requesterName: myName,
    );
    return ok
        ? (
            ok: true,
            message: 'Join request sent to ${group.name} admin for approval.',
          )
        : (ok: false, message: 'Could not send request. Try again when online.');
  }

  /// Syncs local groups with Firestore to pull incoming join requests (for admins)
  /// and newly approved memberships (for public groups).
  Future<List<CloseGroup>> syncGroupsWithRemote(String myCode) async {
    final local = await loadGroups();
    final updated = <CloseGroup>[];
    for (final g in local) {
      if (!g.isPublic) {
        updated.add(g);
        continue;
      }
      final remoteData =
          await FirestoreSyncService.instance.fetchGroupByCode(g.code);
      if (remoteData != null) {
        updated.add(CloseGroup.fromJson(remoteData));
      } else {
        updated.add(g);
      }
    }
    await saveGroups(updated);
    return updated;
  }

  Future<List<CloseGroup>> resolveJoinRequest({
    required CloseGroup group,
    required String requesterCode,
    required bool approve,
  }) async {
    final reqUpper = requesterCode.trim().toUpperCase();
    await FirestoreSyncService.instance.resolveGroupJoinRequest(
      groupCode: group.code,
      requesterCode: reqUpper,
      approve: approve,
    );

    final nextPending = group.pendingRequests
        .where((r) => r.code.toUpperCase() != reqUpper)
        .toList();
    final nextMembers = List<String>.from(group.memberCodes);
    if (approve && !nextMembers.contains(reqUpper)) {
      nextMembers.add(reqUpper);
    }
    final updatedGroup = group.copyWith(
      memberCodes: nextMembers,
      pendingRequests: nextPending,
    );

    final current = await loadGroups();
    final updated = current
        .map((g) => g.id == group.id ? updatedGroup : g)
        .toList();
    await saveGroups(updated);
    return updated;
  }
}

class GroupJoinRequest {
  final String code;
  final String name;
  final DateTime requestedAt;

  const GroupJoinRequest({
    required this.code,
    required this.name,
    required this.requestedAt,
  });

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'requestedAt': requestedAt.toIso8601String(),
      };

  factory GroupJoinRequest.fromJson(Map<String, dynamic> json) =>
      GroupJoinRequest(
        code: (json['code'] as String?)?.trim().toUpperCase() ?? '',
        name: (json['name'] as String?) ?? 'Friend',
        requestedAt:
            DateTime.tryParse((json['requestedAt'] as String?) ?? '') ??
                DateTime.now(),
      );
}

class CloseGroup {
  final String id;
  final String name;
  final String emoji;
  final String code;
  final String adminCode;
  final bool isPublic;
  final List<String> memberCodes;
  final List<GroupJoinRequest> pendingRequests;
  final DateTime createdAt;

  const CloseGroup({
    required this.id,
    required this.name,
    required this.emoji,
    required this.code,
    required this.adminCode,
    required this.isPublic,
    this.memberCodes = const [],
    this.pendingRequests = const [],
    required this.createdAt,
  });

  bool isAdmin(String myCode) =>
      myCode.trim().isNotEmpty &&
      adminCode.trim().toUpperCase() == myCode.trim().toUpperCase();

  CloseGroup copyWith({
    String? name,
    String? emoji,
    bool? isPublic,
    List<String>? memberCodes,
    List<GroupJoinRequest>? pendingRequests,
  }) {
    return CloseGroup(
      id: id,
      name: name ?? this.name,
      emoji: emoji ?? this.emoji,
      code: code,
      adminCode: adminCode,
      isPublic: isPublic ?? this.isPublic,
      memberCodes: memberCodes ?? this.memberCodes,
      pendingRequests: pendingRequests ?? this.pendingRequests,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'code': code,
        'adminCode': adminCode,
        'isPublic': isPublic,
        'memberCodes': memberCodes,
        'pendingRequests': {
          for (final r in pendingRequests) r.code: r.toJson(),
        },
        'createdAt': createdAt.toIso8601String(),
      };

  factory CloseGroup.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['memberCodes'] as List<dynamic>? ?? const [];
    final rawPending = json['pendingRequests'];
    final parsedPending = <GroupJoinRequest>[];
    if (rawPending is Map) {
      for (final entry in rawPending.values) {
        if (entry is Map<String, dynamic>) {
          parsedPending.add(GroupJoinRequest.fromJson(entry));
        } else if (entry is Map) {
          parsedPending.add(
            GroupJoinRequest.fromJson(Map<String, dynamic>.from(entry)),
          );
        }
      }
    }
    return CloseGroup(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Close Group',
      emoji: (json['emoji'] as String?) ?? '👥',
      code: (json['code'] as String?) ?? '',
      adminCode: (json['adminCode'] as String?) ?? '',
      isPublic: json['isPublic'] as bool? ?? false,
      memberCodes: rawMembers.map((e) => e.toString().toUpperCase()).toList(),
      pendingRequests: parsedPending,
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
              DateTime.now(),
    );
  }
}
