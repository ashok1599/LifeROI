import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';

/// Cloud Firestore sync service designed for the Firebase Spark (free) plan.
/// Uses built-in Firestore offline persistence + anonymous Firebase Auth and
/// falls back silently to local SQLite when offline or unconfigured.
class FirestoreSyncService {
  FirestoreSyncService._();
  static final FirestoreSyncService instance = FirestoreSyncService._();

  static const String _enabledPref = 'firestore_sync_enabled';
  static const String _fallbackUidPref = 'firestore_fallback_uid';

  bool _initialized = false;
  String? _lastError;

  bool get isInitialized => _initialized;
  String? get lastError => _lastError;

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledPref) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledPref, enabled);
  }

  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
      _initialized = true;
      _lastError = null;
      await _ensureUid();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<String?> _ensureUid() async {
    if (!_initialized) return null;
    try {
      final auth = FirebaseAuth.instance;
      if (auth.currentUser != null) {
        return auth.currentUser!.uid;
      }
      final cred = await auth.signInAnonymously();
      return cred.user?.uid;
    } catch (e) {
      _lastError = e.toString();
      // Fallback local device ID if Anonymous Auth is not enabled yet.
      final prefs = await SharedPreferences.getInstance();
      var uid = prefs.getString(_fallbackUidPref);
      if (uid == null || uid.isEmpty) {
        uid = 'device_${DateTime.now().millisecondsSinceEpoch}';
        await prefs.setString(_fallbackUidPref, uid);
      }
      return uid;
    }
  }

  DocumentReference<Map<String, dynamic>>? _userDoc(String uid) {
    if (!_initialized) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid);
  }

  Future<({bool ok, String message})> checkConnection() async {
    if (!await isEnabled()) {
      return (ok: false, message: 'Firestore sync is disabled');
    }
    final ready = await initialize();
    if (!ready) {
      return (ok: false, message: _lastError ?? 'Firebase not initialized');
    }
    final uid = await _ensureUid();
    if (uid == null) {
      return (ok: false, message: _lastError ?? 'Unable to resolve user ID');
    }
    try {
      final doc = _userDoc(uid)!.collection('meta').doc('health');
      await doc.set({
        'lastPing': DateTime.now().toIso8601String(),
        'plan': 'spark',
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 6));
      return (ok: true, message: 'Connected (uid: ${uid.substring(0, 6)}…)');
    } catch (e) {
      _lastError = e.toString();
      return (ok: false, message: 'Offline or rules blocked: $e');
    }
  }

  Future<bool> syncAll({
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
    required List<KnownPlace> places,
  }) async {
    if (!await isEnabled()) return false;
    if (!await initialize()) return false;
    final uid = await _ensureUid();
    if (uid == null) return false;

    try {
      final userRef = _userDoc(uid)!;
      final ops = <({DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data})>[
        for (final p in places)
          (ref: userRef.collection('places').doc(p.id), data: _placeToJson(p)),
        for (final s in stays)
          (ref: userRef.collection('stays').doc(s.id), data: _stayToJson(s)),
        for (final l in legs)
          (ref: userRef.collection('legs').doc(l.id), data: _legToJson(l)),
      ];

      // Firestore WriteBatch supports up to 500 operations per commit.
      for (var i = 0; i < ops.length; i += 450) {
        final batch = FirebaseFirestore.instance.batch();
        final chunk = ops.sublist(i, (i + 450).clamp(0, ops.length));
        for (final op in chunk) {
          batch.set(op.ref, op.data, SetOptions(merge: true));
        }
        await batch.commit().timeout(const Duration(seconds: 8));
      }
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> tagStay({
    required String stayId,
    required String placeLabel,
    required LifeBucket bucket,
    required String knownPlaceId,
  }) async {
    if (!await isEnabled() || !await initialize()) return false;
    final uid = await _ensureUid();
    if (uid == null) return false;

    try {
      await _userDoc(uid)!
          .collection('stays')
          .doc(stayId)
          .set({
            'placeLabel': placeLabel,
            'bucket': bucket.name,
            'knownPlaceId': knownPlaceId,
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 6));
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> updateStayMood({
    required String stayId,
    required MoodRating mood,
    String? note,
  }) async {
    if (!await isEnabled() || !await initialize()) return false;
    final uid = await _ensureUid();
    if (uid == null) return false;

    try {
      await _userDoc(uid)!
          .collection('stays')
          .doc(stayId)
          .set({
            'mood': mood.name,
            'moodNote': note,
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 6));
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> logReclaim(Map<String, dynamic> entry) async {
    if (!await isEnabled() || !await initialize()) return false;
    final uid = await _ensureUid();
    if (uid == null) return false;

    try {
      final id = entry['timestamp'] as String? ??
          DateTime.now().toIso8601String();
      await _userDoc(uid)!
          .collection('reclaim_logs')
          .doc(id.replaceAll(':', '-'))
          .set(entry, SetOptions(merge: true))
          .timeout(const Duration(seconds: 6));
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<List<Map<String, dynamic>>?> fetchReclaims() async {
    if (!await isEnabled() || !await initialize()) return null;
    final uid = await _ensureUid();
    if (uid == null) return null;

    try {
      final snap = await _userDoc(uid)!
          .collection('reclaim_logs')
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get()
          .timeout(const Duration(seconds: 6));
      return snap.docs.map((d) => d.data()).toList();
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveDuoPartner(Map<String, dynamic> partner) async {
    if (!await isEnabled() || !await initialize()) return false;
    final uid = await _ensureUid();
    if (uid == null) return false;

    try {
      await _userDoc(uid)!
          .collection('meta')
          .doc('duo_partner')
          .set(partner, SetOptions(merge: true))
          .timeout(const Duration(seconds: 6));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchDuoPartner() async {
    if (!await isEnabled() || !await initialize()) return null;
    final uid = await _ensureUid();
    if (uid == null) return null;

    try {
      final doc = await _userDoc(uid)!
          .collection('meta')
          .doc('duo_partner')
          .get()
          .timeout(const Duration(seconds: 6));
      return doc.data();
    } catch (_) {
      return null;
    }
  }

  Future<void> publishDuoProfile(
    String code,
    Map<String, dynamic> profile,
  ) async {
    if (!await isEnabled() || !await initialize()) return;
    try {
      await FirebaseFirestore.instance
          .collection('duo_profiles')
          .doc(code.trim().toUpperCase())
          .set(profile, SetOptions(merge: true));
    } catch (e) {
      _lastError = e.toString();
    }
  }

  Future<Map<String, dynamic>?> lookupDuoProfileByCode(String code) async {
    if (!await isEnabled() || !await initialize()) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('duo_profiles')
          .doc(code.trim().toUpperCase())
          .get()
          .timeout(const Duration(seconds: 6));
      _lastError = null;
      return doc.data();
    } catch (e) {
      _lastError = e.toString();
      return null;
    }
  }

  /// Real-time Firestore stream for a Duo profile (`duo_profiles/{code}`).
  Stream<Map<String, dynamic>?> watchDuoProfile(String code) async* {
    if (!await isEnabled() || !await initialize()) return;
    final docId = code.trim().toUpperCase();
    if (docId.isEmpty) return;
    yield* FirebaseFirestore.instance
        .collection('duo_profiles')
        .doc(docId)
        .snapshots()
        .map((doc) => doc.data());
  }

  // --- Public & Close Groups (Admin-Approved Join Requests) ---

  Future<void> publishGroup(
    String groupCode,
    Map<String, dynamic> groupData,
  ) async {
    if (!await isEnabled() || !await initialize()) return;
    final docId = groupCode.trim().toUpperCase();
    if (docId.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('groups')
          .doc(docId)
          .set(groupData, SetOptions(merge: true));
    } catch (e) {
      _lastError = e.toString();
    }
  }

  Future<Map<String, dynamic>?> fetchGroupByCode(String groupCode) async {
    if (!await isEnabled() || !await initialize()) return null;
    final docId = groupCode.trim().toUpperCase();
    if (docId.isEmpty) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('groups')
          .doc(docId)
          .get()
          .timeout(const Duration(seconds: 6));
      return doc.data();
    } catch (e) {
      _lastError = e.toString();
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> listPublicGroups({int limit = 20}) async {
    if (!await isEnabled() || !await initialize()) return const [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection('groups')
          .where('isPublic', isEqualTo: true)
          .limit(limit)
          .get()
          .timeout(const Duration(seconds: 6));
      return snap.docs.map((d) => d.data()).toList();
    } catch (e) {
      _lastError = e.toString();
      return const [];
    }
  }

  Future<bool> requestJoinGroup({
    required String groupCode,
    required String requesterCode,
    required String requesterName,
  }) async {
    if (!await isEnabled() || !await initialize()) return false;
    final docId = groupCode.trim().toUpperCase();
    final reqCode = requesterCode.trim().toUpperCase();
    if (docId.isEmpty || reqCode.isEmpty) return false;
    try {
      await FirebaseFirestore.instance.collection('groups').doc(docId).set({
        'pendingRequests': {
          reqCode: {
            'code': reqCode,
            'name': requesterName.trim().isEmpty ? 'Friend' : requesterName.trim(),
            'requestedAt': DateTime.now().toIso8601String(),
          },
        },
      }, SetOptions(merge: true));
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<bool> resolveGroupJoinRequest({
    required String groupCode,
    required String requesterCode,
    required bool approve,
  }) async {
    if (!await isEnabled() || !await initialize()) return false;
    final docId = groupCode.trim().toUpperCase();
    final reqCode = requesterCode.trim().toUpperCase();
    if (docId.isEmpty || reqCode.isEmpty) return false;
    try {
      final ref = FirebaseFirestore.instance.collection('groups').doc(docId);
      final updates = <String, dynamic>{
        'pendingRequests.$reqCode': FieldValue.delete(),
      };
      if (approve) {
        updates['memberCodes'] = FieldValue.arrayUnion([reqCode]);
      }
      await ref.update(updates);
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    }
  }

  Future<void> clearRemoteData() async {
    if (!await isEnabled() || !await initialize()) return;
    final uid = await _ensureUid();
    if (uid == null) return;

    try {
      final userRef = _userDoc(uid)!;
      for (final col in ['stays', 'legs', 'places', 'reclaim_logs']) {
        final snap = await userRef.collection(col).get();
        if (snap.docs.isEmpty) continue;
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      await userRef.collection('meta').doc('duo_partner').delete();
    } catch (e) {
      _lastError = e.toString();
    }
  }

  static Map<String, dynamic> _stayToJson(StayPoint s) => {
        'id': s.id,
        'knownPlaceId': s.knownPlaceId,
        'placeLabel': s.placeLabel,
        'calendarTitle': s.calendarTitle,
        'bucket': s.bucket.name,
        'latitude': s.latitude,
        'longitude': s.longitude,
        'address': s.address,
        'startTime': s.startTime.toIso8601String(),
        'endTime': s.endTime.toIso8601String(),
        'mood': s.mood?.name,
        'moodNote': s.moodNote,
        'isOngoing': s.isOngoing,
      };

  static Map<String, dynamic> _legToJson(TransitLeg l) => {
        'id': l.id,
        'fromStayId': l.fromStayId,
        'toStayId': l.toStayId,
        'fromLabel': l.fromLabel,
        'toLabel': l.toLabel,
        'startTime': l.startTime.toIso8601String(),
        'endTime': l.endTime.toIso8601String(),
        'distanceMeters': l.distanceMeters,
        'avgSpeedMps': l.avgSpeedMps,
        'mode': l.mode.name,
      };

  static Map<String, dynamic> _placeToJson(KnownPlace p) => {
        'id': p.id,
        'name': p.name,
        'bucket': p.bucket.name,
        'latitude': p.latitude,
        'longitude': p.longitude,
        'radiusMeters': p.radiusMeters,
        'address': p.address,
        'visitCount': p.visitCount,
        'createdAt': p.createdAt.toIso8601String(),
      };
}
