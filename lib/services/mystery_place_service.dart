import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import 'geo_math.dart';
import 'smart_defaults_service.dart';

class MysteryCluster {
  final String suggestedName;
  final LifeBucket suggestedBucket;
  final double latitude;
  final double longitude;
  final String? address;
  final int visitCount;
  final int totalMinutes;
  final List<String> stayIds;

  const MysteryCluster({
    required this.suggestedName,
    required this.suggestedBucket,
    required this.latitude,
    required this.longitude,
    this.address,
    required this.visitCount,
    required this.totalMinutes,
    required this.stayIds,
  });
}

/// Scans recent stays not linked to a KnownPlace, clusters repeated visits
/// within ~80m, and surfaces 1-tap "Mystery Spot" discovery cards.
class MysteryPlaceService {
  MysteryPlaceService._();
  static final MysteryPlaceService instance = MysteryPlaceService._();

  static const double _clusterRadiusMeters = 80.0;

  List<MysteryCluster> findMysteryClusters(
    List<StayPoint> stays, {
    int minVisits = 2,
  }) {
    final candidates = stays
        .where((s) =>
            s.knownPlaceId == null &&
            (s.latitude != 0.0 || s.longitude != 0.0))
        .toList();
    if (candidates.isEmpty) return const [];

    final groups = <List<StayPoint>>[];
    for (final stay in candidates) {
      var placed = false;
      for (final group in groups) {
        final anchor = group.first;
        final dist = GeoMath.haversineMeters(
          anchor.latitude,
          anchor.longitude,
          stay.latitude,
          stay.longitude,
        );
        if (dist <= _clusterRadiusMeters) {
          group.add(stay);
          placed = true;
          break;
        }
      }
      if (!placed) {
        groups.add([stay]);
      }
    }

    final results = <MysteryCluster>[];
    for (final group in groups) {
      if (group.length < minVisits) continue;
      final avgLat =
          group.map((s) => s.latitude).reduce((a, b) => a + b) / group.length;
      final avgLon =
          group.map((s) => s.longitude).reduce((a, b) => a + b) / group.length;
      final totalMins = group.fold<int>(0, (sum, s) => sum + s.durationMinutes);
      final rep = group.first;
      final rawName = (rep.address != null && rep.address!.trim().isNotEmpty)
          ? rep.address!.split(',').first.trim()
          : rep.placeLabel;
      final cleanName = rawName.isEmpty ? 'Frequent Spot' : rawName;
      final bucket = SmartDefaultsService.instance.inferBucket(
        placeLabel: cleanName,
      );

      results.add(
        MysteryCluster(
          suggestedName: cleanName,
          suggestedBucket: bucket,
          latitude: avgLat,
          longitude: avgLon,
          address: rep.address,
          visitCount: group.length,
          totalMinutes: totalMins,
          stayIds: group.map((s) => s.id).toList(),
        ),
      );
    }

    results.sort((a, b) => b.visitCount.compareTo(a.visitCount));
    return results;
  }
}
