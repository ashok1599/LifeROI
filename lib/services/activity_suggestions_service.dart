import 'package:flutter/material.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../models/weekly_digest.dart';
import 'place_activity_service.dart';

class ActivitySuggestion {
  final String title;
  final String description;
  final int durationMinutes;
  final LifeBucket targetBucket;
  final String energyTag;
  final IconData icon;

  const ActivitySuggestion({
    required this.title,
    required this.description,
    required this.durationMinutes,
    required this.targetBucket,
    required this.energyTag,
    required this.icon,
  });
}

class ReclaimInsight {
  final String headline;
  final String detail;
  final List<ActivitySuggestion> recommended;

  const ReclaimInsight({
    required this.headline,
    required this.detail,
    required this.recommended,
  });
}

/// Generates offline, privacy-first activity alternatives to replace
/// passive home/scroll time based on the user's actual WeeklyDigest.
class ActivitySuggestionsService {
  ActivitySuggestionsService._();
  static final ActivitySuggestionsService instance =
      ActivitySuggestionsService._();

  static const List<ActivitySuggestion> catalog = [
    ActivitySuggestion(
      title: '5-Min Breathe & Eye Reset',
      description: 'Put the phone face down, look 20ft away, and take 10 slow breaths.',
      durationMinutes: 5,
      targetBucket: LifeBucket.fitness,
      energyTag: 'SOS Reset',
      icon: Icons.air_rounded,
    ),
    ActivitySuggestion(
      title: '15-Min Sunlight Walk',
      description: 'Leave your phone in your pocket and walk one loop around the block.',
      durationMinutes: 15,
      targetBucket: LifeBucket.fitness,
      energyTag: 'Reset',
      icon: Icons.directions_walk_rounded,
    ),
    ActivitySuggestion(
      title: 'Voice Note to a Friend',
      description: 'Send a 2-minute voice catch-up instead of scrolling a feed.',
      durationMinutes: 15,
      targetBucket: LifeBucket.thirdPlaceSocial,
      energyTag: 'Connect',
      icon: Icons.record_voice_over_rounded,
    ),
    ActivitySuggestion(
      title: 'Quick Mobility & Stretch',
      description: 'Undo desk posture with 15 minutes of neck, hip, and back mobility.',
      durationMinutes: 15,
      targetBucket: LifeBucket.fitness,
      energyTag: 'Move',
      icon: Icons.self_improvement_rounded,
    ),
    ActivitySuggestion(
      title: 'Coffee Shop Analog Hour',
      description: 'Take a notebook or book to a nearby cafe—no social feeds allowed.',
      durationMinutes: 45,
      targetBucket: LifeBucket.thirdPlaceSocial,
      energyTag: 'Focus',
      icon: Icons.local_cafe_rounded,
    ),
    ActivitySuggestion(
      title: '30-Min Zone 2 Run or Ride',
      description: 'Easy-pace cardio to boost mood and break up long indoor stretches.',
      durationMinutes: 30,
      targetBucket: LifeBucket.fitness,
      energyTag: 'Energize',
      icon: Icons.directions_run_rounded,
    ),
    ActivitySuggestion(
      title: 'Cook One Fresh Meal',
      description: 'Put on music and cook a real meal from scratch instead of ordering in.',
      durationMinutes: 45,
      targetBucket: LifeBucket.errands,
      energyTag: 'Create',
      icon: Icons.restaurant_rounded,
    ),
    ActivitySuggestion(
      title: 'Library or Bookstore Browse',
      description: 'Spend an hour exploring physical books or magazines in a quiet third place.',
      durationMinutes: 60,
      targetBucket: LifeBucket.thirdPlaceSocial,
      energyTag: 'Explore',
      icon: Icons.menu_book_rounded,
    ),
    ActivitySuggestion(
      title: 'Gym / Strength Session',
      description: 'Swap an hour of evening screen time for a structured strength workout.',
      durationMinutes: 60,
      targetBucket: LifeBucket.fitness,
      energyTag: 'Build',
      icon: Icons.fitness_center_rounded,
    ),
    ActivitySuggestion(
      title: 'Evening Errand + Walk',
      description: 'Walk to pick up groceries or drop off a package to stack movement + errands.',
      durationMinutes: 30,
      targetBucket: LifeBucket.errands,
      energyTag: 'Momentum',
      icon: Icons.shopping_bag_rounded,
    ),
  ];

  List<ActivitySuggestion> suggestionsForMaxMinutes(int maxMinutes) {
    return catalog.where((s) => s.durationMinutes <= maxMinutes).toList();
  }

  ReclaimInsight buildInsight(
    WeeklyDigest digest, {
    List<StayPoint>? stays,
  }) {
    final doomStays = (stays ?? const <StayPoint>[])
        .where((s) =>
            !s.startTime.isBefore(digest.weekStart) &&
            !s.startTime.isAfter(digest.weekEnd) &&
            s.activities.contains(PlaceActivityService.doomscrollingLabel))
        .toList();
    final doomMins =
        doomStays.fold<int>(0, (sum, s) => sum + s.durationMinutes);

    final fitnessPct = digest.percentageFor(LifeBucket.fitness);
    final socialPct = digest.percentageFor(LifeBucket.thirdPlaceSocial);
    final doomHrs = (doomMins / 60.0).toStringAsFixed(1);
    final transitHrs =
        (digest.totalTransitDuration.inMinutes / 60.0).toStringAsFixed(1);

    final picked = <ActivitySuggestion>[];

    if (fitnessPct < 10) {
      picked.addAll(
        catalog.where((s) => s.targetBucket == LifeBucket.fitness).take(2),
      );
    }
    if (socialPct < 12) {
      picked.addAll(
        catalog
            .where((s) => s.targetBucket == LifeBucket.thirdPlaceSocial)
            .take(2),
      );
    }
    for (final item in catalog) {
      if (picked.length >= 3) break;
      if (!picked.contains(item)) {
        picked.add(item);
      }
    }

    final String headline;
    final String detail;

    if (doomMins > 0) {
      final windowCounts = <String, int>{};
      final bucketCounts = <String, int>{};
      for (final s in doomStays) {
        final h = s.startTime.hour;
        final win = h < 12
            ? 'Morning'
            : h < 17
                ? 'Afternoon'
                : h < 21
                    ? 'Evening'
                    : 'Late Night';
        windowCounts[win] = (windowCounts[win] ?? 0) + s.durationMinutes;
        bucketCounts[s.bucket.shortLabel] =
            (bucketCounts[s.bucket.shortLabel] ?? 0) + s.durationMinutes;
      }
      final topWindow = windowCounts.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
      final topPlace = bucketCounts.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
      headline =
          '${doomHrs}h tagged as Doomscrolling (mostly $topWindow · $topPlace)';
      detail =
          'Try scheduling one of these off-screen swaps right before your $topWindow window.';
    } else if (digest.totalTransitDuration.inMinutes >= 240) {
      headline = '${transitHrs}h spent in Transit this week';
      detail =
          'Pair nearby errands on foot or reclaim one evening block for an energizing third place.';
    } else {
      headline = 'Explore off-screen activities for your week';
      detail =
          'Tag activities on your Timeline stays, or try one of these ideas whenever you have a spare block.';
    }

    return ReclaimInsight(
      headline: headline,
      detail: detail,
      recommended: picked.take(3).toList(),
    );
  }
}
