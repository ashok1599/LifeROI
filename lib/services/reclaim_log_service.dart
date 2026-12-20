import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_suggestions_service.dart';
import 'api_gateway_client.dart';
import 'firestore_sync_service.dart';

class ReclaimEntry {
  final String title;
  final int durationMinutes;
  final String bucketName;
  final DateTime timestamp;

  const ReclaimEntry({
    required this.title,
    required this.durationMinutes,
    required this.bucketName,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'durationMinutes': durationMinutes,
        'bucketName': bucketName,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ReclaimEntry.fromJson(Map<String, dynamic> json) => ReclaimEntry(
        title: json['title'] as String,
        durationMinutes: (json['durationMinutes'] as num).toInt(),
        bucketName: json['bucketName'] as String,
        timestamp: DateTime.parse(json['timestamp'] as String),
      );
}

class ReclaimStats {
  final int totalMinutes;
  final int swapCount;

  const ReclaimStats({required this.totalMinutes, required this.swapCount});

  String get formattedHours => (totalMinutes / 60.0).toStringAsFixed(1);
}

/// Tracks off-screen activity swaps completed by the user to replace scroll time.
class ReclaimLogService {
  ReclaimLogService._();
  static final ReclaimLogService instance = ReclaimLogService._();

  static const String _prefsKey = 'reclaim_swap_log_v1';

  Future<List<ReclaimEntry>> getAllEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final remoteFirestore = await FirestoreSyncService.instance.fetchReclaims();
    if (remoteFirestore != null && remoteFirestore.isNotEmpty) {
      await prefs.setString(_prefsKey, jsonEncode(remoteFirestore));
      return remoteFirestore.map(ReclaimEntry.fromJson).toList();
    }
    final remote = await ApiGatewayClient.instance.fetchReclaims();
    if (remote != null && remote.isNotEmpty) {
      await prefs.setString(_prefsKey, jsonEncode(remote));
      return remote.map(ReclaimEntry.fromJson).toList();
    }
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => ReclaimEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> logSwap(ActivitySuggestion suggestion) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await getAllEntries();
    final entry = ReclaimEntry(
      title: suggestion.title,
      durationMinutes: suggestion.durationMinutes,
      bucketName: suggestion.targetBucket.name,
      timestamp: DateTime.now(),
    );
    entries.insert(0, entry);
    // Keep last 100 entries locally.
    final trimmed = entries.take(100).map((e) => e.toJson()).toList();
    await prefs.setString(_prefsKey, jsonEncode(trimmed));
    await FirestoreSyncService.instance.logReclaim(entry.toJson());
    await ApiGatewayClient.instance.logReclaim(entry.toJson());
  }

  Future<ReclaimStats> getWeeklyStats({DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 7));
    final entries = await getAllEntries();
    final recent = entries.where((e) => !e.timestamp.isBefore(cutoff)).toList();
    final mins = recent.fold<int>(0, (sum, e) => sum + e.durationMinutes);
    return ReclaimStats(totalMinutes: mins, swapCount: recent.length);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }
}
