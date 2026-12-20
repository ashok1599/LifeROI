import 'dart:math' as math;
import '../models/known_place.dart';

/// Pure geographic & stay-point math (no Google Maps SDK required).
class GeoMath {
  static const double earthRadiusMeters = 6371000.0;
  static const double defaultStayRadiusMeters = 50.0;
  static const Duration minStayDuration = Duration(minutes: 10);

  /// Computes great-circle distance in meters between two WGS84 coordinates.
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final rLat1 = _toRadians(lat1);
    final rLat2 = _toRadians(lat2);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rLat1) *
            math.cos(rLat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;

  /// Computes average speed in m/s between two points over [duration].
  static double speedMps(double distanceMeters, Duration duration) {
    final seconds = duration.inSeconds;
    if (seconds <= 0) return 0.0;
    return distanceMeters / seconds;
  }

  /// Finds the nearest [KnownPlace] whose [radiusMeters] contains (lat, lon).
  static KnownPlace? matchKnownPlace(
    double lat,
    double lon,
    List<KnownPlace> places,
  ) {
    KnownPlace? best;
    double bestDist = double.infinity;
    for (final place in places) {
      final dist = haversineMeters(lat, lon, place.latitude, place.longitude);
      if (dist <= place.radiusMeters && dist < bestDist) {
        best = place;
        bestDist = dist;
      }
    }
    return best;
  }

  /// Evaluates a chronological list of (lat, lon, timestamp) points to see if
  /// the user has been stationary within [radiusMeters] for at least [minDuration].
  static StayClusterResult? detectStayCluster(
    List<({double lat, double lon, DateTime time})> pings, {
    double radiusMeters = defaultStayRadiusMeters,
    Duration minDuration = minStayDuration,
  }) {
    if (pings.length < 2) return null;

    final anchor = pings.first;
    final cluster = <({double lat, double lon, DateTime time})>[anchor];

    for (var i = 1; i < pings.length; i++) {
      final p = pings[i];
      final dist = haversineMeters(anchor.lat, anchor.lon, p.lat, p.lon);
      if (dist <= radiusMeters) {
        cluster.add(p);
      } else {
        break;
      }
    }

    if (cluster.length < 2) return null;
    final duration = cluster.last.time.difference(cluster.first.time);
    if (duration < minDuration) return null;

    final avgLat =
        cluster.map((e) => e.lat).reduce((a, b) => a + b) / cluster.length;
    final avgLon =
        cluster.map((e) => e.lon).reduce((a, b) => a + b) / cluster.length;

    return StayClusterResult(
      centerLat: avgLat,
      centerLon: avgLon,
      startTime: cluster.first.time,
      endTime: cluster.last.time,
    );
  }
}

class StayClusterResult {
  final double centerLat;
  final double centerLon;
  final DateTime startTime;
  final DateTime endTime;

  const StayClusterResult({
    required this.centerLat,
    required this.centerLon,
    required this.startTime,
    required this.endTime,
  });

  Duration get duration => endTime.difference(startTime);
}
