import 'package:device_calendar/device_calendar.dart';

class CalendarFreeGap {
  final DateTime start;
  final DateTime end;

  const CalendarFreeGap({required this.start, required this.end});

  int get durationMinutes => end.difference(start).inMinutes;
}

/// Read-only local OS calendar fusion. Never sends calendar data to any server.
class CalendarService {
  CalendarService._();
  static final CalendarService instance = CalendarService._();

  final DeviceCalendarPlugin _plugin = DeviceCalendarPlugin();

  /// Computes open windows (>= [minGapMinutes]) between [now] and [dayEnd].
  static List<CalendarFreeGap> computeFreeGaps({
    required DateTime now,
    required DateTime dayEnd,
    required List<({DateTime start, DateTime end})> busyIntervals,
    int minGapMinutes = 30,
  }) {
    if (!dayEnd.isAfter(now)) return const [];

    final sorted = busyIntervals
        .where((b) => b.end.isAfter(now) && b.start.isBefore(dayEnd))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final gaps = <CalendarFreeGap>[];
    var cursor = now;

    for (final interval in sorted) {
      if (interval.start.isAfter(cursor)) {
        final gapMins = interval.start.difference(cursor).inMinutes;
        if (gapMins >= minGapMinutes) {
          gaps.add(CalendarFreeGap(start: cursor, end: interval.start));
        }
      }
      if (interval.end.isAfter(cursor)) {
        cursor = interval.end;
      }
    }

    if (dayEnd.difference(cursor).inMinutes >= minGapMinutes) {
      gaps.add(CalendarFreeGap(start: cursor, end: dayEnd));
    }
    return gaps;
  }

  /// Finds the next open 30m+ gap in today's local calendar (until 10 PM).
  Future<CalendarFreeGap?> findNextFreeGapToday({DateTime? now}) async {
    try {
      final permitted = await hasPermission();
      if (!permitted) return null;

      final current = now ?? DateTime.now();
      final dayEnd = DateTime(current.year, current.month, current.day, 22, 0);
      if (!dayEnd.isAfter(current)) return null;

      final calendarsResult = await _plugin.retrieveCalendars();
      final calendars = calendarsResult.data;
      if (calendars == null || calendars.isEmpty) return null;

      final busy = <({DateTime start, DateTime end})>[];
      for (final cal in calendars) {
        if (cal.id == null) continue;
        final eventsResult = await _plugin.retrieveEvents(
          cal.id!,
          RetrieveEventsParams(startDate: current, endDate: dayEnd),
        );
        for (final event in eventsResult.data ?? const <Event>[]) {
          if (event.allDay == true) continue;
          if (event.start != null && event.end != null) {
            busy.add((start: event.start!, end: event.end!));
          }
        }
      }

      final gaps = computeFreeGaps(
        now: current,
        dayEnd: dayEnd,
        busyIntervals: busy,
      );
      return gaps.isEmpty ? null : gaps.first;
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasPermission() async {
    final result = await _plugin.hasPermissions();
    return result.isSuccess && (result.data ?? false);
  }

  Future<bool> requestPermission() async {
    final result = await _plugin.requestPermissions();
    return result.isSuccess && (result.data ?? false);
  }

  /// Finds the best overlapping local calendar event title for a stay window.
  Future<String?> findMatchingEventTitle(
    DateTime start,
    DateTime end,
  ) async {
    try {
      final permitted = await hasPermission();
      if (!permitted) return null;

      final calendarsResult = await _plugin.retrieveCalendars();
      final calendars = calendarsResult.data;
      if (calendars == null || calendars.isEmpty) return null;

      String? bestTitle;
      int bestOverlapMinutes = 0;

      for (final cal in calendars) {
        if (cal.id == null) continue;
        final eventsResult = await _plugin.retrieveEvents(
          cal.id!,
          RetrieveEventsParams(
            startDate: start.subtract(const Duration(minutes: 15)),
            endDate: end.add(const Duration(minutes: 15)),
          ),
        );
        final events = eventsResult.data ?? const <Event>[];
        for (final event in events) {
          if (event.allDay == true) continue;
          final evStart = event.start;
          final evEnd = event.end;
          final title = event.title?.trim();
          if (evStart == null || evEnd == null || title == null || title.isEmpty) {
            continue;
          }

          final overlapStart = evStart.isAfter(start) ? evStart : start;
          final overlapEnd = evEnd.isBefore(end) ? evEnd : end;
          final overlapMins = overlapEnd.difference(overlapStart).inMinutes;

          if (overlapMins >= 15 && overlapMins > bestOverlapMinutes) {
            bestOverlapMinutes = overlapMins;
            bestTitle = title;
          }
        }
      }
      return bestTitle;
    } catch (_) {
      return null;
    }
  }
}
