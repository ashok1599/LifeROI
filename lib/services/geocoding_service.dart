import 'dart:convert';
import 'package:geocoding/geocoding.dart' as native_geo;
import 'package:http/http.dart' as http;

class PlaceSearchResult {
  final String displayName;
  final String shortName;
  final double latitude;
  final double longitude;

  const PlaceSearchResult({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
  });
}

/// Converts coordinates to human-readable street/neighborhood names on-device
/// via OS-native geocoding, falling back to OpenStreetMap Nominatim if needed.
class GeocodingService {
  GeocodingService._();
  static final GeocodingService instance = GeocodingService._();

  /// Forward-searches places via OpenStreetMap Nominatim (zero API key).
  Future<List<PlaceSearchResult>> searchPlaces(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': trimmed,
        'format': 'jsonv2',
        'limit': '5',
      });
      final resp = await http.get(
        uri,
        headers: {'User-Agent': 'LifeROI/1.0 (privacy-first-time-auditor)'},
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return const [];
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().map((item) {
        final display = (item['display_name'] as String?) ?? trimmed;
        final name = (item['name'] as String?)?.trim();
        final short = (name != null && name.isNotEmpty)
            ? name
            : display.split(',').first.trim();
        return PlaceSearchResult(
          displayName: display,
          shortName: short.isEmpty ? display : short,
          latitude: double.tryParse(item['lat']?.toString() ?? '') ?? 0.0,
          longitude: double.tryParse(item['lon']?.toString() ?? '') ?? 0.0,
        );
      }).where((r) => r.latitude != 0.0 || r.longitude != 0.0).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<String> reverseGeocode(double latitude, double longitude) async {
    try {
      final placemarks = await native_geo.placemarkFromCoordinates(
        latitude,
        longitude,
      );
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[
          if (p.name != null && p.name!.isNotEmpty) p.name!,
          if (p.subLocality != null && p.subLocality!.isNotEmpty)
            p.subLocality!,
          if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
        ];
        if (parts.isNotEmpty) {
          return parts.take(2).join(', ');
        }
      }
    } catch (_) {
      // Fall back to OpenStreetMap Nominatim below.
    }

    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$latitude&lon=$longitude',
      );
      final resp = await http.get(
        uri,
        headers: {'User-Agent': 'LifeROI/1.0 (privacy-first-time-auditor)'},
      ).timeout(const Duration(seconds: 5));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final name = data['name'] as String?;
        final address = data['address'] as Map<String, dynamic>?;
        final road = address?['road'] as String?;
        final suburb =
            (address?['suburb'] ?? address?['neighbourhood']) as String?;
        final city =
            (address?['city'] ?? address?['town'] ?? address?['village'])
                as String?;
        final parts = [name, road, suburb, city]
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .toList();
        if (parts.isNotEmpty) {
          return parts.take(2).join(', ');
        }
      }
    } catch (_) {
      // Offline or rate-limited; return generic fallback.
    }

    return 'Spot (${latitude.toStringAsFixed(3)}, ${longitude.toStringAsFixed(3)})';
  }
}
