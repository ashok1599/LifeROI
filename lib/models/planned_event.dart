import 'life_bucket.dart';

enum PlannedEventStatus {
  planned,
  completed,
  missed,
}

class PlannedEvent {
  final String id;
  final String title;
  final String placeName;
  final double latitude;
  final double longitude;
  final LifeBucket bucket;
  final DateTime scheduledAt;
  final int durationMinutes;
  final PlannedEventStatus status;
  final DateTime createdAt;

  const PlannedEvent({
    required this.id,
    required this.title,
    required this.placeName,
    required this.latitude,
    required this.longitude,
    required this.bucket,
    required this.scheduledAt,
    this.durationMinutes = 60,
    this.status = PlannedEventStatus.planned,
    required this.createdAt,
  });

  DateTime get endTime =>
      scheduledAt.add(Duration(minutes: durationMinutes));

  bool get isUpcoming =>
      status == PlannedEventStatus.planned &&
      endTime.isAfter(DateTime.now());

  PlannedEvent copyWith({
    String? title,
    String? placeName,
    LifeBucket? bucket,
    DateTime? scheduledAt,
    int? durationMinutes,
    PlannedEventStatus? status,
  }) {
    return PlannedEvent(
      id: id,
      title: title ?? this.title,
      placeName: placeName ?? this.placeName,
      latitude: latitude,
      longitude: longitude,
      bucket: bucket ?? this.bucket,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'placeName': placeName,
        'latitude': latitude,
        'longitude': longitude,
        'bucket': bucket.name,
        'scheduledAt': scheduledAt.toIso8601String(),
        'durationMinutes': durationMinutes,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PlannedEvent.fromJson(Map<String, dynamic> json) {
    final bucketName = (json['bucket'] as String?) ?? LifeBucket.home.name;
    final statusName =
        (json['status'] as String?) ?? PlannedEventStatus.planned.name;
    return PlannedEvent(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Planned Event',
      placeName: (json['placeName'] as String?) ?? 'Selected Spot',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      bucket: LifeBucket.values.firstWhere(
        (b) => b.name == bucketName,
        orElse: () => LifeBucket.thirdPlaceSocial,
      ),
      scheduledAt:
          DateTime.tryParse((json['scheduledAt'] as String?) ?? '') ??
              DateTime.now(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 60,
      status: PlannedEventStatus.values.firstWhere(
        (s) => s.name == statusName,
        orElse: () => PlannedEventStatus.planned,
      ),
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
              DateTime.now(),
    );
  }
}
