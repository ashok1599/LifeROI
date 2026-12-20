import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import '../models/weekly_digest.dart';

/// Client for the LifeROI Microservices API Gateway.
/// All methods are designed to be non-blocking / fall back gracefully to local
/// SQLite & on-device computation when the gateway is unreachable or disabled.
class ApiGatewayClient {
  ApiGatewayClient._();
  static final ApiGatewayClient instance = ApiGatewayClient._();

  static const String _baseUrlPref = 'gateway_base_url';
  static const String _enabledPref = 'gateway_sync_enabled';
  static const String _apiKeyPref = 'gateway_api_key';
  static const String defaultBaseUrl = 'http://localhost:8080';
  static const Duration _timeout = Duration(seconds: 4);

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_baseUrlPref)?.trim();
    if (url == null || url.isEmpty) return defaultBaseUrl;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final cleaned = url.trim();
    await prefs.setString(
      _baseUrlPref,
      cleaned.isEmpty ? defaultBaseUrl : cleaned,
    );
  }

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledPref) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledPref, enabled);
  }

  Future<String?> getGatewayApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString(_apiKeyPref)?.trim();
    return (key == null || key.isEmpty) ? null : key;
  }

  Future<void> setGatewayApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyPref, key.trim());
  }

  Future<Map<String, String>> _headers({
    Map<String, String>? extra,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    final apiKey = await getGatewayApiKey();
    if (apiKey != null) {
      headers['X-API-Key'] = apiKey;
    }
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  Future<bool> checkHealth() async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .get(Uri.parse('$base/health'), headers: await _headers())
          .timeout(_timeout);
      return resp.statusCode == 200 || resp.statusCode == 207;
    } catch (_) {
      return false;
    }
  }

  Future<bool> syncAll({
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
    required List<KnownPlace> places,
  }) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .post(
            Uri.parse('$base/api/v1/location/sync'),
            headers: await _headers(),
            body: jsonEncode({
              'stays': stays.map(_stayToApiJson).toList(),
              'legs': legs.map(_legToApiJson).toList(),
              'places': places.map(_placeToApiJson).toList(),
            }),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> tagStay({
    required String stayId,
    required String placeLabel,
    required LifeBucket bucket,
    required String knownPlaceId,
  }) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .patch(
            Uri.parse('$base/api/v1/location/stays/$stayId/tag'),
            headers: await _headers(),
            body: jsonEncode({
              'placeLabel': placeLabel,
              'bucket': bucket.name,
              'knownPlaceId': knownPlaceId,
            }),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateStayMood({
    required String stayId,
    required MoodRating mood,
    String? note,
  }) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .patch(
            Uri.parse('$base/api/v1/location/stays/$stayId/mood'),
            headers: await _headers(),
            body: jsonEncode({
              'mood': mood.name,
              'moodNote': note,
            }),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateStayActivity({
    required String stayId,
    required String? activityLabel,
    LifeBucket? bucket,
  }) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .patch(
            Uri.parse('$base/api/v1/location/stays/$stayId/activity'),
            headers: await _headers(),
            body: jsonEncode({
              'activityLabel': activityLabel ?? '',
              if (bucket != null) 'bucket': bucket.name,
            }),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearDemoData() async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .delete(
            Uri.parse('$base/api/v1/location/demo'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>?> fetchReclaims() async {
    if (!await isEnabled()) return null;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .get(
            Uri.parse('$base/api/v1/workflows/reclaims'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = json['entries'] as List<dynamic>?;
      return list?.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return null;
    }
  }

  Future<bool> logReclaim(Map<String, dynamic> entry) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .post(
            Uri.parse('$base/api/v1/workflows/reclaims'),
            headers: await _headers(),
            body: jsonEncode(entry),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchIfThenRule() async {
    if (!await isEnabled()) return null;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .get(
            Uri.parse('$base/api/v1/workflows/rules/if-then'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      return json['rule'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveIfThenRule(Map<String, dynamic> rule) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .put(
            Uri.parse('$base/api/v1/workflows/rules/if-then'),
            headers: await _headers(),
            body: jsonEncode(rule),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchDuoPartner() async {
    if (!await isEnabled()) return null;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .get(
            Uri.parse('$base/api/v1/workflows/duo'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      return json['partner'] as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }

  Future<bool> saveDuoPartner(Map<String, dynamic> partner) async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .put(
            Uri.parse('$base/api/v1/workflows/duo'),
            headers: await _headers(),
            body: jsonEncode(partner),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearDuoPartner() async {
    if (!await isEnabled()) return false;
    try {
      final base = await getBaseUrl();
      final resp = await http
          .delete(
            Uri.parse('$base/api/v1/workflows/duo'),
            headers: await _headers(),
          )
          .timeout(_timeout);
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<WeeklyDigest?> fetchWeeklyDigest({
    required DateTime weekStart,
    required DateTime weekEnd,
  }) async {
    if (!await isEnabled()) return null;
    try {
      final base = await getBaseUrl();
      final uri = Uri.parse('$base/api/v1/analytics/digest/weekly').replace(
        queryParameters: {
          'from': weekStart.toIso8601String(),
          'to': weekEnd.toIso8601String(),
        },
      );
      final resp = await http
          .get(uri, headers: await _headers())
          .timeout(_timeout);
      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final d = json['digest'] as Map<String, dynamic>?;
      if (d == null) return null;
      return _digestFromApiJson(d);
    } catch (_) {
      return null;
    }
  }

  Future<String?> askInsights({
    required String question,
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
    String? geminiApiKey,
  }) async {
    if (!await isEnabled()) return null;
    try {
      final base = await getBaseUrl();
      final extra = <String, String>{};
      if (geminiApiKey != null && geminiApiKey.trim().isNotEmpty) {
        extra['X-Gemini-Api-Key'] = geminiApiKey.trim();
      }
      final resp = await http
          .post(
            Uri.parse('$base/api/v1/insights/ask'),
            headers: await _headers(extra: extra),
            body: jsonEncode({
              'question': question,
              'stays': stays.map((s) => s.toCoordinateStrippedJson()).toList(),
              'transit_legs':
                  legs.map((l) => l.toCoordinateStrippedJson()).toList(),
              'legs': legs.map((l) => l.toCoordinateStrippedJson()).toList(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      return (json['answer'] as String?)?.trim();
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _stayToApiJson(StayPoint s) => {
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

  static Map<String, dynamic> _legToApiJson(TransitLeg l) => {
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

  static Map<String, dynamic> _placeToApiJson(KnownPlace p) => {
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

  static WeeklyDigest _digestFromApiJson(Map<String, dynamic> d) {
    final rawBuckets =
        (d['bucketDurationsMinutes'] as Map<String, dynamic>?) ?? {};
    final bucketDurations = <LifeBucket, Duration>{
      for (final b in LifeBucket.values)
        b: Duration(minutes: (rawBuckets[b.name] as num?)?.toInt() ?? 0),
    };

    List<PlaceEnergySummary> parsePlaces(dynamic raw) {
      if (raw is! List) return const [];
      return raw.whereType<Map<String, dynamic>>().map((p) {
        return PlaceEnergySummary(
          placeLabel: p['placeLabel'] as String? ?? 'Unknown',
          bucket: LifeBucket.fromStorage(p['bucket'] as String?),
          visitCount: (p['visitCount'] as num?)?.toInt() ?? 0,
          totalDuration: Duration(
            minutes: (p['totalDurationMinutes'] as num?)?.toInt() ?? 0,
          ),
          averageMoodScore: (p['averageMoodScore'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList();
    }

    return WeeklyDigest(
      weekStart: DateTime.parse(d['weekStart'] as String),
      weekEnd: DateTime.parse(d['weekEnd'] as String),
      bucketDurations: bucketDurations,
      totalTrackedStayDuration: Duration(
        minutes: (d['totalTrackedStayMinutes'] as num?)?.toInt() ?? 0,
      ),
      totalTransitDuration: Duration(
        minutes: (d['totalTransitMinutes'] as num?)?.toInt() ?? 0,
      ),
      totalTransitKm: (d['totalTransitKm'] as num?)?.toDouble() ?? 0.0,
      topEnergizingPlaces: parsePlaces(d['topEnergizingPlaces']),
      topDrainingPlaces: parsePlaces(d['topDrainingPlaces']),
      energizedCount: (d['energizedCount'] as num?)?.toInt() ?? 0,
      neutralCount: (d['neutralCount'] as num?)?.toInt() ?? 0,
      drainedCount: (d['drainedCount'] as num?)?.toInt() ?? 0,
    );
  }
}
