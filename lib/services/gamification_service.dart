import 'package:flutter/material.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import 'place_activity_service.dart';
import 'reclaim_log_service.dart';

class WeeklyQuest {
  final String title;
  final int current;
  final int target;
  final String unit;

  const WeeklyQuest({
    required this.title,
    required this.current,
    required this.target,
    this.unit = '',
  });

  bool get completed => current >= target;
  double get progress => target == 0 ? 1.0 : (current / target).clamp(0.0, 1.0);
}

class AchievementBadge {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final bool unlocked;

  const AchievementBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.unlocked,
  });
}

class GamificationProfile {
  final int xp;
  final int level;
  final String levelTitle;
  final int currentLevelMinXp;
  final int nextLevelXp;
  final int streakDays;
  final int totalReclaimedMinutes;
  final int newPlacesThisMonth;
  final List<AchievementBadge> badges;
  final List<WeeklyQuest> quests;

  const GamificationProfile({
    required this.xp,
    required this.level,
    required this.levelTitle,
    required this.currentLevelMinXp,
    required this.nextLevelXp,
    required this.streakDays,
    required this.totalReclaimedMinutes,
    required this.newPlacesThisMonth,
    required this.badges,
    required this.quests,
  });

  double get levelProgress {
    final span = nextLevelXp - currentLevelMinXp;
    if (span <= 0) return 1.0;
    return ((xp - currentLevelMinXp) / span).clamp(0.0, 1.0);
  }

  int get unlockedCount => badges.where((b) => b.unlocked).length;
}

/// Computes offline-first XP, levels, streaks, and badges from the user's
/// tagged stays, mood check-ins, and completed off-screen swaps.
class GamificationService {
  GamificationService._();
  static final GamificationService instance = GamificationService._();

  static const _levelThresholds = [
    (1, 0, 'Observer'),
    (2, 100, 'Time Explorer'),
    (3, 250, 'Intentional Builder'),
    (4, 500, 'Focus Architect'),
    (5, 900, 'Life ROI Master'),
  ];

  GamificationProfile compute({
    required List<StayPoint> stays,
    required List<ReclaimEntry> swaps,
    List<KnownPlace> knownPlaces = const [],
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final monthCutoff = effectiveNow.subtract(const Duration(days: 30));

    final taggedActivityStays =
        stays.where((s) => s.activities.isNotEmpty).length;
    final moodStays = stays.where((s) => s.mood != null).length;
    final totalReclaimedMins =
        swaps.fold<int>(0, (sum, e) => sum + e.durationMinutes);

    final newPlaceNames = <String>{};
    for (final p in knownPlaces) {
      if (!p.createdAt.isBefore(monthCutoff) &&
          p.bucket != LifeBucket.home &&
          p.bucket != LifeBucket.untagged) {
        newPlaceNames.add(p.name.toLowerCase());
      }
    }
    if (newPlaceNames.isEmpty) {
      for (final s in stays) {
        if (!s.startTime.isBefore(monthCutoff) &&
            s.bucket != LifeBucket.home &&
            s.bucket != LifeBucket.untagged) {
          newPlaceNames.add(s.placeLabel.toLowerCase());
        }
      }
    }
    final newPlacesThisMonth = newPlaceNames.length;

    final xp = (taggedActivityStays * 10) +
        (moodStays * 15) +
        (swaps.length * 25) +
        totalReclaimedMins +
        (newPlacesThisMonth * 30);

    var level = 1;
    var levelTitle = 'Observer';
    var currentMin = 0;
    var nextMin = 100;

    for (var i = 0; i < _levelThresholds.length; i++) {
      final entry = _levelThresholds[i];
      if (xp >= entry.$2) {
        level = entry.$1;
        levelTitle = entry.$3;
        currentMin = entry.$2;
        nextMin = i + 1 < _levelThresholds.length
            ? _levelThresholds[i + 1].$2
            : entry.$2 + 400;
      }
    }

    final streakDays = _computeStreakDays(
      stays: stays,
      swaps: swaps,
      now: now ?? DateTime.now(),
    );

    final taggedPlaces = stays
        .where((s) => s.bucket != LifeBucket.untagged)
        .map((s) => s.placeLabel)
        .toSet()
        .length;

    final badges = [
      AchievementBadge(
        id: 'first_swap',
        title: 'First Swap',
        description: 'Log your first off-screen activity swap',
        icon: Icons.swap_horiz_rounded,
        color: const Color(0xFF10B981),
        unlocked: swaps.isNotEmpty,
      ),
      AchievementBadge(
        id: 'reclaim_1h',
        title: '1h Reclaimed',
        description: 'Reclaim 60+ minutes from scroll time',
        icon: Icons.hourglass_top_rounded,
        color: const Color(0xFF3B82F6),
        unlocked: totalReclaimedMins >= 60,
      ),
      AchievementBadge(
        id: 'streak_3',
        title: '3-Day Streak',
        description: 'Stay intentional 3 days in a row',
        icon: Icons.local_fire_department_rounded,
        color: Colors.amber,
        unlocked: streakDays >= 3,
      ),
      AchievementBadge(
        id: 'places_5',
        title: 'Place Mapper',
        description: 'Tag 5 distinct places',
        icon: Icons.place_rounded,
        color: const Color(0xFFA855F7),
        unlocked: taggedPlaces >= 5,
      ),
      AchievementBadge(
        id: 'city_explorer',
        title: 'City Explorer',
        description: 'Discover 3 new non-home places this month',
        icon: Icons.explore_rounded,
        color: const Color(0xFF22F3A8),
        unlocked: newPlacesThisMonth >= 3,
      ),
      AchievementBadge(
        id: 'mood_3',
        title: 'Energy Aware',
        description: 'Log 3 mood check-ins',
        icon: Icons.bolt_rounded,
        color: const Color(0xFFF59E0B),
        unlocked: moodStays >= 3,
      ),
    ];

    final weekCutoff = effectiveNow.subtract(const Duration(days: 7));
    final weekReclaimedMins = swaps
        .where((e) => !e.timestamp.isBefore(weekCutoff))
        .fold<int>(0, (sum, e) => sum + e.durationMinutes);
    final weekTaggedStays = stays
        .where((s) =>
            !s.startTime.isBefore(weekCutoff) && s.activities.isNotEmpty)
        .length;
    final weekActiveOutings = stays
        .where((s) =>
            !s.startTime.isBefore(weekCutoff) &&
            (s.bucket == LifeBucket.fitness ||
                s.bucket == LifeBucket.thirdPlaceSocial))
        .length;

    final quests = [
      WeeklyQuest(
        title: 'Tag 3 stay activities',
        current: weekTaggedStays,
        target: 3,
      ),
      WeeklyQuest(
        title: 'Reclaim 60m off-screen',
        current: weekReclaimedMins,
        target: 60,
        unit: 'm',
      ),
      WeeklyQuest(
        title: 'Log 2 Fitness or Social stops',
        current: weekActiveOutings,
        target: 2,
      ),
      WeeklyQuest(
        title: 'Discover 3 new spots this month',
        current: newPlacesThisMonth,
        target: 3,
      ),
    ];

    return GamificationProfile(
      xp: xp,
      level: level,
      levelTitle: levelTitle,
      currentLevelMinXp: currentMin,
      nextLevelXp: nextMin,
      streakDays: streakDays,
      totalReclaimedMinutes: totalReclaimedMins,
      newPlacesThisMonth: newPlacesThisMonth,
      badges: badges,
      quests: quests,
    );
  }

  int _computeStreakDays({
    required List<StayPoint> stays,
    required List<ReclaimEntry> swaps,
    required DateTime now,
  }) {
    final activeDays = <String>{};
    String dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

    for (final swap in swaps) {
      activeDays.add(dayKey(swap.timestamp));
    }
    for (final stay in stays) {
      final hasIntentionalActivity = stay.activities.any(
        (a) => a != PlaceActivityService.doomscrollingLabel,
      );
      if (hasIntentionalActivity) {
        activeDays.add(dayKey(stay.startTime));
      }
    }

    var streak = 0;
    var cursor = DateTime(now.year, now.month, now.day);
    // Allow streak to continue if today has activity or yesterday had activity.
    if (!activeDays.contains(dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (activeDays.contains(dayKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
