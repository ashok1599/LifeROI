import 'life_bucket.dart';

/// A user-tagged real-world spot so future visits auto-tag within [radiusMeters].
class KnownPlace {
  final String id;
  final String name;
  final LifeBucket bucket;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final String? address;
  final int visitCount;
  final DateTime createdAt;

  const KnownPlace({
    required this.id,
    required this.name,
    required this.bucket,
    required this.latitude,
    required this.longitude,
    this.radiusMeters = 60.0,
    this.address,
    this.visitCount = 1,
    required this.createdAt,
  });

  KnownPlace copyWith({
    String? id,
    String? name,
    LifeBucket? bucket,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    String? address,
    int? visitCount,
    DateTime? createdAt,
  }) {
    return KnownPlace(
      id: id ?? this.id,
      name: name ?? this.name,
      bucket: bucket ?? this.bucket,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      address: address ?? this.address,
      visitCount: visitCount ?? this.visitCount,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'bucket': bucket.name,
      'latitude': latitude,
      'longitude': longitude,
      'radius_meters': radiusMeters,
      'address': address,
      'visit_count': visitCount,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory KnownPlace.fromMap(Map<String, dynamic> map) {
    return KnownPlace(
      id: map['id'] as String,
      name: map['name'] as String,
      bucket: LifeBucket.fromStorage(map['bucket'] as String?),
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      radiusMeters: (map['radius_meters'] as num?)?.toDouble() ?? 60.0,
      address: map['address'] as String?,
      visitCount: (map['visit_count'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
