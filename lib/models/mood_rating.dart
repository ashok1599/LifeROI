import 'package:flutter/material.dart';

/// 1-Tap Mood Check-In rating captured after leaving notable non-home stays.
enum MoodRating {
  energized,
  neutral,
  drained;

  String get label {
    switch (this) {
      case MoodRating.energized:
        return 'Energized';
      case MoodRating.neutral:
        return 'Neutral';
      case MoodRating.drained:
        return 'Drained';
    }
  }

  String get emoji {
    switch (this) {
      case MoodRating.energized:
        return '⚡';
      case MoodRating.neutral:
        return '😐';
      case MoodRating.drained:
        return '🪫';
    }
  }

  int get score {
    switch (this) {
      case MoodRating.energized:
        return 1;
      case MoodRating.neutral:
        return 0;
      case MoodRating.drained:
        return -1;
    }
  }

  Color get color {
    switch (this) {
      case MoodRating.energized:
        return const Color(0xFF10B981);
      case MoodRating.neutral:
        return const Color(0xFF94A3B8);
      case MoodRating.drained:
        return const Color(0xFFEF4444);
    }
  }

  static MoodRating? fromStorage(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final rating in MoodRating.values) {
      if (rating.name == value) return rating;
    }
    return null;
  }
}
