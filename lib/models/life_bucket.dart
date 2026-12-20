import 'package:flutter/material.dart';

/// The 5 core LifeROI time buckets plus untagged for newly discovered spots.
enum LifeBucket {
  home,
  workClient,
  fitness,
  thirdPlaceSocial,
  errands,
  untagged;

  String get label {
    switch (this) {
      case LifeBucket.home:
        return 'Home';
      case LifeBucket.workClient:
        return 'Work / Client';
      case LifeBucket.fitness:
        return 'Fitness';
      case LifeBucket.thirdPlaceSocial:
        return 'Third Place / Social';
      case LifeBucket.errands:
        return 'Errands';
      case LifeBucket.untagged:
        return 'Untagged';
    }
  }

  String get shortLabel {
    switch (this) {
      case LifeBucket.home:
        return 'Home';
      case LifeBucket.workClient:
        return 'Work';
      case LifeBucket.fitness:
        return 'Fitness';
      case LifeBucket.thirdPlaceSocial:
        return 'Social';
      case LifeBucket.errands:
        return 'Errands';
      case LifeBucket.untagged:
        return 'New';
    }
  }

  Color get color {
    switch (this) {
      case LifeBucket.home:
        return const Color(0xFF5C7AEA);
      case LifeBucket.workClient:
        return const Color(0xFFF59E0B);
      case LifeBucket.fitness:
        return const Color(0xFF10B981);
      case LifeBucket.thirdPlaceSocial:
        return const Color(0xFFEC4899);
      case LifeBucket.errands:
        return const Color(0xFF8B5CF6);
      case LifeBucket.untagged:
        return const Color(0xFF64748B);
    }
  }

  IconData get icon {
    switch (this) {
      case LifeBucket.home:
        return Icons.home_rounded;
      case LifeBucket.workClient:
        return Icons.work_rounded;
      case LifeBucket.fitness:
        return Icons.fitness_center_rounded;
      case LifeBucket.thirdPlaceSocial:
        return Icons.coffee_rounded;
      case LifeBucket.errands:
        return Icons.shopping_bag_rounded;
      case LifeBucket.untagged:
        return Icons.help_outline_rounded;
    }
  }

  static List<LifeBucket> get coreBuckets => const [
        LifeBucket.home,
        LifeBucket.workClient,
        LifeBucket.fitness,
        LifeBucket.thirdPlaceSocial,
        LifeBucket.errands,
      ];

  static LifeBucket fromStorage(String? value) {
    return LifeBucket.values.firstWhere(
      (b) => b.name == value,
      orElse: () => LifeBucket.untagged,
    );
  }
}
