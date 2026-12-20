import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/life_bucket.dart';
import '../models/planned_event.dart';
import '../models/stay_point.dart';
import 'geo_math.dart';

class PlannedAchievementStats {
  final int totalEvents;
  final int completedCount;
  final int missedCount;
  final int upcomingCount;

  const PlannedAchievementStats({
    required this.totalEvents,
    required this.completedCount,
    required this.missedCount,
    required this.upcomingCount,
  });

  int get resolvedCount => completedCount + missedCount;

  /// Ratio in `0.0..1.0` of completed events out of resolved (completed + missed).
  double get ratio => resolvedCount == 0 ? 0.0 : completedCount / resolvedCount;

  int get percent => (ratio * 100).round();
}

/// Persists upcoming planned events, auto-matches them against real stays,
/// and computes the user's planned-event achievement ratio.
class PlannedEventService {
  PlannedEventService._();
  static final PlannedEventService instance = PlannedEventService._();

  static const String _storageKey = 'planned_events_v1';
  static const double _matchRadiusMeters = 150.0;

  Future<List<PlannedEvent>> loadEvents() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final events = list
          .whereType<Map<String, dynamic>>()
          .map(PlannedEvent.fromJson)
          .toList()
        ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
      return events;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveEvents(List<PlannedEvent> events) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(events.map((e) => e.toJson()).toList()),
    );
  }

  Future<PlannedEvent> addEvent({
    required String title,
    required String placeName,
    required double latitude,
    required double longitude,
    required LifeBucket bucket,
    required DateTime scheduledAt,
    int durationMinutes = 60,
  }) async {
    final event = PlannedEvent(
      id: 'plan_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim().isEmpty ? placeName.trim() : title.trim(),
      placeName: placeName.trim(),
      latitude: latitude,
      longitude: longitude,
      bucket: bucket,
      scheduledAt: scheduledAt,
      durationMinutes: durationMinutes,
      status: PlannedEventStatus.planned,
      createdAt: DateTime.now(),
    );
    final current = await loadEvents();
    final updated = [...current, event]
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    await saveEvents(updated);
    return event;
  }

  Future<List<PlannedEvent>> setStatus(
    String eventId,
    PlannedEventStatus status,
  ) async {
    final current = await loadEvents();
    final updated = current
        .map((e) => e.id == eventId ? e.copyWith(status: status) : e)
        .toList();
    await saveEvents(updated);
    return updated;
  }

  Future<List<PlannedEvent>> deleteEvent(String eventId) async {
    final current = await loadEvents();
    final updated = current.where((e) => e.id != eventId).toList();
    await saveEvents(updated);
    return updated;
  }

  /// Auto-completes planned events when a recorded StayPoint matches the
  /// target location (~150m) and time window (+/- 30m), and marks past
  /// unmatched events (>30m after endTime) as missed.
  Future<List<PlannedEvent>> reconcileWithStays(
    List<StayPoint> stays, {
    DateTime? now,
  }) async {
    final ref = now ?? DateTime.now();
    final current = await loadEvents();
    var changed = false;
    final updated = <PlannedEvent>[];

    for (final event in current) {
      if (event.status != PlannedEventStatus.planned) {
        updated.add(event);
        continue;
      }

      final windowStart =
          event.scheduledAt.subtract(const Duration(minutes: 30));
      final windowEnd = event.endTime.add(const Duration(minutes: 30));

      final matched = stays.any((stay) {
        final overlaps = !stay.endTime.isBefore(windowStart) &&
            !stay.startTime.isAfter(windowEnd);
        if (!overlaps) return false;
        final dist = GeoMath.haversineMeters(
          event.latitude,
          event.longitude,
          stay.latitude,
          stay.longitude,
        );
        return dist <= _matchRadiusMeters;
      });

      if (matched) {
        changed = true;
        updated.add(event.copyWith(status: PlannedEventStatus.completed));
      } else if (ref.isAfter(windowEnd)) {
        changed = true;
        updated.add(event.copyWith(status: PlannedEventStatus.missed));
      } else {
        updated.add(event);
      }
    }

    if (changed) {
      await saveEvents(updated);
    }
    return updated;
  }

  PlannedAchievementStats computeStats(
    List<PlannedEvent> events, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    var completed = 0;
    var missed = 0;
    var upcoming = 0;
    for (final e in events) {
      if (e.status == PlannedEventStatus.completed) {
        completed++;
      } else if (e.status == PlannedEventStatus.missed) {
        missed++;
      } else if (e.endTime.isAfter(ref)) {
        upcoming++;
      } else {
        missed++;
      }
    }
    return PlannedAchievementStats(
      totalEvents: events.length,
      completedCount: completed,
      missedCount: missed,
      upcomingCount: upcoming,
    );
  }
}
