import 'life_bucket.dart';
import 'mood_rating.dart';

/// A detected stationary period (>10 mins within ~50m radius).
/// Raw coordinates stay strictly on-device; [toCoordinateStrippedJson] omits lat/lng.
class StayPoint {
  final String id;
  final String? knownPlaceId;
  final String placeLabel;
  final String? calendarTitle;
  final LifeBucket bucket;
  final double latitude;
  final double longitude;
  final String? address;
  final DateTime startTime;
  final DateTime endTime;
  final MoodRating? mood;
  final String? moodNote;
  final bool isOngoing;

  const StayPoint({
    required this.id,
    this.knownPlaceId,
    required this.placeLabel,
    this.calendarTitle,
    required this.bucket,
    required this.latitude,
    required this.longitude,
    this.address,
    required this.startTime,
    required this.endTime,
    this.mood,
    this.moodNote,
    this.isOngoing = false,
  });

  Duration get duration => endTime.difference(startTime);

  int get durationMinutes => duration.inMinutes;

  /// Parsed list of selected activities stored in [calendarTitle].
  List<String> get activities {
    if (calendarTitle == null || calendarTitle!.trim().isEmpty) return const [];
    return calendarTitle!
        .split(' · ')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// Effective display label, upgrading generic tags with calendar/activity context if available.
  String get effectiveLabel {
    if (calendarTitle != null && calendarTitle!.trim().isNotEmpty) {
      return '${calendarTitle!} ($placeLabel)';
    }
    return placeLabel;
  }

  bool get needsTagging => bucket == LifeBucket.untagged;

  bool get isNotableNonHome =>
      bucket != LifeBucket.home && durationMinutes >= 45;

  StayPoint copyWith({
    String? id,
    String? knownPlaceId,
    String? placeLabel,
    String? calendarTitle,
    LifeBucket? bucket,
    double? latitude,
    double? longitude,
    String? address,
    DateTime? startTime,
    DateTime? endTime,
    MoodRating? mood,
    String? moodNote,
    bool? isOngoing,
  }) {
    return StayPoint(
      id: id ?? this.id,
      knownPlaceId: knownPlaceId ?? this.knownPlaceId,
      placeLabel: placeLabel ?? this.placeLabel,
      calendarTitle: calendarTitle ?? this.calendarTitle,
      bucket: bucket ?? this.bucket,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      mood: mood ?? this.mood,
      moodNote: moodNote ?? this.moodNote,
      isOngoing: isOngoing ?? this.isOngoing,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'known_place_id': knownPlaceId,
      'place_label': placeLabel,
      'calendar_title': calendarTitle,
      'bucket': bucket.name,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'start_time': startTime.toIso8601String(),
      'end_time': endTime.toIso8601String(),
      'mood': mood?.name,
      'mood_note': moodNote,
      'is_ongoing': isOngoing ? 1 : 0,
    };
  }

  factory StayPoint.fromMap(Map<String, dynamic> map) {
    return StayPoint(
      id: map['id'] as String,
      knownPlaceId: map['known_place_id'] as String?,
      placeLabel: map['place_label'] as String,
      calendarTitle: map['calendar_title'] as String?,
      bucket: LifeBucket.fromStorage(map['bucket'] as String?),
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      address: map['address'] as String?,
      startTime: DateTime.parse(map['start_time'] as String),
      endTime: DateTime.parse(map['end_time'] as String),
      mood: MoodRating.fromStorage(map['mood'] as String?),
      moodNote: map['mood_note'] as String?,
      isOngoing: (map['is_ongoing'] as num?)?.toInt() == 1,
    );
  }

  /// Privacy-preserving representation for Gemini "Ask My Week" — strips all coordinates & raw addresses.
  Map<String, dynamic> toCoordinateStrippedJson() {
    return {
      'date': startTime.toIso8601String().split('T').first,
      'start': '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}',
      'end': '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}',
      'duration_minutes': durationMinutes,
      'bucket': bucket.label,
      'place_label': placeLabel,
      if (calendarTitle != null && calendarTitle!.isNotEmpty)
        'calendar_context': calendarTitle,
      if (mood != null) 'mood': mood!.label,
      if (moodNote != null && moodNote!.isNotEmpty) 'mood_note': moodNote,
    };
  }
}
