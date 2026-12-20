enum TransitMode {
  walking,
  cycling,
  driving;

  String get label {
    switch (this) {
      case TransitMode.walking:
        return 'Walking';
      case TransitMode.cycling:
        return 'Cycling';
      case TransitMode.driving:
        return 'Transit / Drive';
    }
  }

  static TransitMode fromSpeedMps(double speedMps) {
    if (speedMps < 2.2) return TransitMode.walking; // < ~8 km/h
    if (speedMps < 6.5) return TransitMode.cycling; // < ~23 km/h
    return TransitMode.driving;
  }

  static TransitMode fromStorage(String? value) {
    return TransitMode.values.firstWhere(
      (m) => m.name == value,
      orElse: () => TransitMode.driving,
    );
  }
}

/// Movement leg between two stay points, computed via Haversine distance & speed thresholds.
class TransitLeg {
  final String id;
  final String? fromStayId;
  final String? toStayId;
  final String fromLabel;
  final String toLabel;
  final DateTime startTime;
  final DateTime endTime;
  final double distanceMeters;
  final double avgSpeedMps;
  final TransitMode mode;

  const TransitLeg({
    required this.id,
    this.fromStayId,
    this.toStayId,
    required this.fromLabel,
    required this.toLabel,
    required this.startTime,
    required this.endTime,
    required this.distanceMeters,
    required this.avgSpeedMps,
    required this.mode,
  });

  Duration get duration => endTime.difference(startTime);

  int get durationMinutes => duration.inMinutes;

  double get distanceKm => distanceMeters / 1000.0;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'from_stay_id': fromStayId,
      'to_stay_id': toStayId,
      'from_label': fromLabel,
      'to_label': toLabel,
      'start_time': startTime.toIso8601String(),
      'end_time': endTime.toIso8601String(),
      'distance_meters': distanceMeters,
      'avg_speed_mps': avgSpeedMps,
      'mode': mode.name,
    };
  }

  factory TransitLeg.fromMap(Map<String, dynamic> map) {
    return TransitLeg(
      id: map['id'] as String,
      fromStayId: map['from_stay_id'] as String?,
      toStayId: map['to_stay_id'] as String?,
      fromLabel: map['from_label'] as String,
      toLabel: map['to_label'] as String,
      startTime: DateTime.parse(map['start_time'] as String),
      endTime: DateTime.parse(map['end_time'] as String),
      distanceMeters: (map['distance_meters'] as num).toDouble(),
      avgSpeedMps: (map['avg_speed_mps'] as num).toDouble(),
      mode: TransitMode.fromStorage(map['mode'] as String?),
    );
  }

  /// Privacy-preserving representation for Gemini "Ask My Week".
  Map<String, dynamic> toCoordinateStrippedJson() {
    return {
      'date': startTime.toIso8601String().split('T').first,
      'from': fromLabel,
      'to': toLabel,
      'duration_minutes': durationMinutes,
      'distance_km': double.parse(distanceKm.toStringAsFixed(2)),
      'mode': mode.label,
    };
  }
}
