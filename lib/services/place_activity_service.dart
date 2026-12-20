import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';

/// Provides place-specific activity categories (including Doomscrolling)
/// and persists user-created custom activities per [LifeBucket].
class PlaceActivityService {
  PlaceActivityService._();
  static final PlaceActivityService instance = PlaceActivityService._();

  static const String _prefsKey = 'custom_place_activities_v1';
  static const String doomscrollingLabel = 'Doomscrolling';

  static const Map<LifeBucket, List<String>> defaultCategories = {
    LifeBucket.home: [
      'Working from Home',
      'Deep Focus / Hobby',
      'Rest / Sleep',
      'Chores / Cooking',
      'Family / Social',
      doomscrollingLabel,
    ],
    LifeBucket.workClient: [
      'Deep Work',
      'Meetings',
      'Collaboration',
      'Break / Lunch',
      doomscrollingLabel,
    ],
    LifeBucket.fitness: [
      'Strength Training',
      'Cardio / Run',
      'Mobility / Yoga',
      'Sports',
      doomscrollingLabel,
    ],
    LifeBucket.thirdPlaceSocial: [
      'Coffee / Catch-up',
      'Reading / Analog',
      'Dining / Social',
      'Remote Work',
      doomscrollingLabel,
    ],
    LifeBucket.errands: [
      'Groceries / Shopping',
      'Appointments',
      'Admin / Bank',
      'Pickup / Drop-off',
      doomscrollingLabel,
    ],
    LifeBucket.untagged: [
      'Work / Study',
      'Social',
      'Rest',
      doomscrollingLabel,
    ],
  };

  Map<LifeBucket, List<String>> _customCache = {};

  Future<void> loadCustomActivities() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      _customCache = {};
      return;
    }
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final next = <LifeBucket, List<String>>{};
    for (final entry in decoded.entries) {
      final bucket = LifeBucket.values.firstWhere(
        (b) => b.name == entry.key,
        orElse: () => LifeBucket.untagged,
      );
      next[bucket] =
          (entry.value as List<dynamic>).map((e) => e.toString()).toList();
    }
    _customCache = next;
  }

  List<String> activitiesForBucket(LifeBucket bucket) {
    final defaults = defaultCategories[bucket] ?? const [doomscrollingLabel];
    final custom = _customCache[bucket] ?? const [];
    final combined = <String>[...defaults];
    for (final item in custom) {
      if (!combined.contains(item)) {
        combined.add(item);
      }
    }
    return combined;
  }

  Future<void> addCustomActivity(LifeBucket bucket, String label) async {
    final cleaned = label.trim();
    if (cleaned.isEmpty) return;

    await loadCustomActivities();
    final list = List<String>.from(_customCache[bucket] ?? const []);
    final defaults = defaultCategories[bucket] ?? const [];
    if (!list.contains(cleaned) && !defaults.contains(cleaned)) {
      list.add(cleaned);
      _customCache[bucket] = list;
      await _persist();
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = <String, List<String>>{};
    for (final entry in _customCache.entries) {
      encoded[entry.key.name] = entry.value;
    }
    await prefs.setString(_prefsKey, jsonEncode(encoded));
  }
}
