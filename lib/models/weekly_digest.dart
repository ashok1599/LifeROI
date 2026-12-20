import 'life_bucket.dart';
import 'mood_rating.dart';
import 'stay_point.dart';
import 'transit_leg.dart';

class PlaceEnergySummary {
  final String placeLabel;
  final LifeBucket bucket;
  final int visitCount;
  final Duration totalDuration;
  final double averageMoodScore; // -1.0 (Drained) to +1.0 (Energized)

  const PlaceEnergySummary({
    required this.placeLabel,
    required this.bucket,
    required this.visitCount,
    required this.totalDuration,
    required this.averageMoodScore,
  });
}

/// Weekly "Life ROI" Mirror summarizing time split, transit cost, and energy impact.
class WeeklyDigest {
  final DateTime weekStart;
  final DateTime weekEnd;
  final Map<LifeBucket, Duration> bucketDurations;
  final Duration totalTrackedStayDuration;
  final Duration totalTransitDuration;
  final double totalTransitKm;
  final List<PlaceEnergySummary> topEnergizingPlaces;
  final List<PlaceEnergySummary> topDrainingPlaces;
  final int energizedCount;
  final int neutralCount;
  final int drainedCount;

  const WeeklyDigest({
    required this.weekStart,
    required this.weekEnd,
    required this.bucketDurations,
    required this.totalTrackedStayDuration,
    required this.totalTransitDuration,
    required this.totalTransitKm,
    required this.topEnergizingPlaces,
    required this.topDrainingPlaces,
    required this.energizedCount,
    required this.neutralCount,
    required this.drainedCount,
  });

  Duration get totalAuditedDuration =>
      totalTrackedStayDuration + totalTransitDuration;

  double percentageFor(LifeBucket bucket) {
    final totalMins = totalTrackedStayDuration.inMinutes;
    if (totalMins == 0) return 0;
    final bucketMins = (bucketDurations[bucket] ?? Duration.zero).inMinutes;
    return (bucketMins / totalMins) * 100.0;
  }

  /// Generates a clean text version for sharing the Weekly Digest Card.
  String toShareableText({
    int? level,
    String? levelTitle,
    int? streakDays,
    int? reclaimedMinutes,
  }) {
    final buf = StringBuffer();
    buf.writeln('📊 My Weekly Life ROI Mirror');
    buf.writeln(
      '${weekStart.month}/${weekStart.day} – ${weekEnd.month}/${weekEnd.day}',
    );
    if (level != null && levelTitle != null) {
      final streakPart = streakDays != null ? ' · 🔥 ${streakDays}d streak' : '';
      final reclaimPart = (reclaimedMinutes ?? 0) > 0
          ? ' · ⏱️ ${(reclaimedMinutes! / 60.0).toStringAsFixed(1)}h reclaimed'
          : '';
      buf.writeln('🏆 Lv $level ($levelTitle)$streakPart$reclaimPart');
    }
    buf.writeln('');
    buf.writeln('⏱️ Time Split:');
    for (final bucket in LifeBucket.coreBuckets) {
      final dur = bucketDurations[bucket] ?? Duration.zero;
      final hrs = (dur.inMinutes / 60.0).toStringAsFixed(1);
      final pct = percentageFor(bucket).toStringAsFixed(0);
      buf.writeln('• ${bucket.label}: ${hrs}h ($pct%)');
    }
    buf.writeln('');
    final transitHrs =
        (totalTransitDuration.inMinutes / 60.0).toStringAsFixed(1);
    buf.writeln(
      '🚗 Transit: ${transitHrs}h (${totalTransitKm.toStringAsFixed(1)} km)',
    );
    if (topEnergizingPlaces.isNotEmpty) {
      buf.writeln(
        '⚡ Top Energizer: ${topEnergizingPlaces.first.placeLabel}',
      );
    }
    if (topDrainingPlaces.isNotEmpty) {
      buf.writeln(
        '🪫 Top Drain: ${topDrainingPlaces.first.placeLabel}',
      );
    }
    buf.writeln('');
    buf.writeln('Tracked privately on-device with TimeLine.');
    return buf.toString();
  }

  static WeeklyDigest compute({
    required DateTime weekStart,
    required DateTime weekEnd,
    required List<StayPoint> stays,
    required List<TransitLeg> legs,
  }) {
    final Map<LifeBucket, Duration> bucketDurations = {
      for (final b in LifeBucket.values) b: Duration.zero,
    };

    var totalStay = Duration.zero;
    var energizedCount = 0;
    var neutralCount = 0;
    var drainedCount = 0;

    final Map<String, List<StayPoint>> staysByPlace = {};

    for (final stay in stays) {
      final dur = stay.duration;
      bucketDurations[stay.bucket] =
          (bucketDurations[stay.bucket] ?? Duration.zero) + dur;
      totalStay += dur;

      if (stay.mood == MoodRating.energized) energizedCount++;
      if (stay.mood == MoodRating.neutral) neutralCount++;
      if (stay.mood == MoodRating.drained) drainedCount++;

      if (stay.mood != null && stay.bucket != LifeBucket.home) {
        staysByPlace.putIfAbsent(stay.placeLabel, () => []).add(stay);
      }
    }

    var totalTransit = Duration.zero;
    var totalKm = 0.0;
    for (final leg in legs) {
      totalTransit += leg.duration;
      totalKm += leg.distanceKm;
    }

    final summaries = <PlaceEnergySummary>[];
    staysByPlace.forEach((label, placeStays) {
      final totalDur = placeStays.fold<Duration>(
        Duration.zero,
        (acc, s) => acc + s.duration,
      );
      final avgScore = placeStays
              .map((s) => s.mood!.score)
              .reduce((a, b) => a + b) /
          placeStays.length;
      summaries.add(
        PlaceEnergySummary(
          placeLabel: label,
          bucket: placeStays.first.bucket,
          visitCount: placeStays.length,
          totalDuration: totalDur,
          averageMoodScore: avgScore,
        ),
      );
    });

    final energizing = summaries
        .where((s) => s.averageMoodScore > 0)
        .toList()
      ..sort((a, b) => b.averageMoodScore.compareTo(a.averageMoodScore));

    final draining = summaries
        .where((s) => s.averageMoodScore < 0)
        .toList()
      ..sort((a, b) => a.averageMoodScore.compareTo(b.averageMoodScore));

    return WeeklyDigest(
      weekStart: weekStart,
      weekEnd: weekEnd,
      bucketDurations: bucketDurations,
      totalTrackedStayDuration: totalStay,
      totalTransitDuration: totalTransit,
      totalTransitKm: totalKm,
      topEnergizingPlaces: energizing.take(3).toList(),
      topDrainingPlaces: draining.take(3).toList(),
      energizedCount: energizedCount,
      neutralCount: neutralCount,
      drainedCount: drainedCount,
    );
  }
}
