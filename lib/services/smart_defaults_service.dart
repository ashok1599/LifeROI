import '../models/life_bucket.dart';

/// Reduces manual tagging by inferring [LifeBucket] from place names,
/// addresses, or local calendar titles, and detecting overnight sleep.
class SmartDefaultsService {
  SmartDefaultsService._();
  static final SmartDefaultsService instance = SmartDefaultsService._();

  static const List<(LifeBucket, List<String>)> _keywordRules = [
    (
      LifeBucket.fitness,
      [
        'gym',
        'fitness',
        'crossfit',
        'yoga',
        'pilates',
        'workout',
        'run',
        'swim',
        'sports',
        'stadium',
        'park',
      ],
    ),
    (
      LifeBucket.workClient,
      [
        'office',
        'work',
        'wework',
        'cowork',
        'standup',
        'meeting',
        'client',
        'sprint',
        'review',
        'hq',
        'studio',
        'campus',
      ],
    ),
    (
      LifeBucket.thirdPlaceSocial,
      [
        'cafe',
        'coffee',
        'roaster',
        'starbucks',
        'bakery',
        'bistro',
        'restaurant',
        'bar',
        'pub',
        'library',
        'bookstore',
        'cinema',
        'dinner',
        'lunch',
        'brunch',
      ],
    ),
    (
      LifeBucket.errands,
      [
        'grocery',
        'supermarket',
        'mart',
        'market',
        'pharmacy',
        'clinic',
        'hospital',
        'dentist',
        'bank',
        'post office',
        'salon',
        'mall',
      ],
    ),
  ];

  /// Infers a [LifeBucket] from [placeLabel] and optional [calendarTitle].
  /// Returns [LifeBucket.untagged] if no confident match is found.
  LifeBucket inferBucket({
    required String placeLabel,
    String? calendarTitle,
  }) {
    final text = '${calendarTitle ?? ''} $placeLabel'.toLowerCase();
    for (final rule in _keywordRules) {
      for (final kw in rule.$2) {
        if (text.contains(kw)) {
          return rule.$1;
        }
      }
    }
    return LifeBucket.untagged;
  }

  /// Returns true if a Home stay clearly represents overnight sleep (>= 5h
  /// starting at night between 9 PM and 3 AM).
  bool isOvernightSleep({
    required LifeBucket bucket,
    required DateTime startTime,
    required DateTime endTime,
  }) {
    if (bucket != LifeBucket.home) return false;
    final hours = endTime.difference(startTime).inMinutes / 60.0;
    final startHour = startTime.hour;
    final startedAtNight = startHour >= 21 || startHour <= 3;
    return startedAtNight && hours >= 5.0;
  }
}
