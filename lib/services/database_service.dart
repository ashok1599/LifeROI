import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import 'geo_math.dart';

class RawPing {
  final int? id;
  final double latitude;
  final double longitude;
  final double speedMps;
  final DateTime timestamp;

  const RawPing({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.speedMps,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'latitude': latitude,
        'longitude': longitude,
        'speed_mps': speedMps,
        'timestamp': timestamp.toIso8601String(),
      };

  factory RawPing.fromMap(Map<String, dynamic> map) => RawPing(
        id: (map['id'] as num?)?.toInt(),
        latitude: (map['latitude'] as num).toDouble(),
        longitude: (map['longitude'] as num).toDouble(),
        speedMps: (map['speed_mps'] as num).toDouble(),
        timestamp: DateTime.parse(map['timestamp'] as String),
      );
}

/// On-device SQLite storage for LifeROI. Raw GPS coordinates never leave the device.
class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'life_roi.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE known_places (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            bucket TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            radius_meters REAL NOT NULL DEFAULT 60.0,
            address TEXT,
            visit_count INTEGER NOT NULL DEFAULT 1,
            created_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE stay_points (
            id TEXT PRIMARY KEY,
            known_place_id TEXT,
            place_label TEXT NOT NULL,
            calendar_title TEXT,
            bucket TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            address TEXT,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            mood TEXT,
            mood_note TEXT,
            is_ongoing INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE transit_legs (
            id TEXT PRIMARY KEY,
            from_stay_id TEXT,
            to_stay_id TEXT,
            from_label TEXT NOT NULL,
            to_label TEXT NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            distance_meters REAL NOT NULL,
            avg_speed_mps REAL NOT NULL,
            mode TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE raw_pings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            speed_mps REAL NOT NULL,
            timestamp TEXT NOT NULL
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_stay_start ON stay_points(start_time DESC)',
        );
        await db.execute(
          'CREATE INDEX idx_leg_start ON transit_legs(start_time DESC)',
        );
      },
    );
  }

  // --- Known Places ---

  Future<void> upsertKnownPlace(KnownPlace place) async {
    final db = await database;
    await db.insert(
      'known_places',
      place.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<KnownPlace>> getAllKnownPlaces() async {
    final db = await database;
    final rows = await db.query('known_places', orderBy: 'visit_count DESC');
    return rows.map(KnownPlace.fromMap).toList();
  }

  Future<void> deleteKnownPlace(String id) async {
    final db = await database;
    await db.delete('known_places', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> incrementPlaceVisit(String placeId) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE known_places SET visit_count = visit_count + 1 WHERE id = ?',
      [placeId],
    );
  }

  // --- Stay Points ---

  Future<void> upsertStayPoint(StayPoint stay) async {
    final db = await database;
    await db.insert(
      'stay_points',
      stay.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<StayPoint?> getOngoingStay() async {
    final db = await database;
    final rows = await db.query(
      'stay_points',
      where: 'is_ongoing = 1',
      orderBy: 'start_time DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return StayPoint.fromMap(rows.first);
  }

  Future<StayPoint?> getLatestStay() async {
    final db = await database;
    final rows = await db.query(
      'stay_points',
      orderBy: 'end_time DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return StayPoint.fromMap(rows.first);
  }

  Future<List<StayPoint>> getStayPointsInRange(
    DateTime start,
    DateTime end,
  ) async {
    final db = await database;
    final rows = await db.query(
      'stay_points',
      where: 'start_time >= ? AND start_time <= ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'start_time DESC',
    );
    return rows.map(StayPoint.fromMap).toList();
  }

  Future<void> updateStayMood({
    required String stayId,
    required MoodRating mood,
    String? note,
  }) async {
    final db = await database;
    await db.update(
      'stay_points',
      {
        'mood': mood.name,
        if (note != null) 'mood_note': note,
      },
      where: 'id = ?',
      whereArgs: [stayId],
    );
  }

  /// Updates the activity context (e.g. "Working from Home · Chores")
  /// for a single stay without altering the underlying KnownPlace default.
  Future<void> updateStayActivity({
    required String stayId,
    required String? activityLabel,
    LifeBucket? bucket,
  }) async {
    final db = await database;
    final cleaned = activityLabel?.trim();
    await db.update(
      'stay_points',
      {
        'calendar_title': (cleaned == null || cleaned.isEmpty) ? null : cleaned,
        if (bucket != null) 'bucket': bucket.name,
      },
      where: 'id = ?',
      whereArgs: [stayId],
    );
  }

  Future<void> tagStayAndPlace({
    required String stayId,
    required String placeLabel,
    required LifeBucket bucket,
    required String knownPlaceId,
  }) async {
    final db = await database;
    final targetRows = await db.query(
      'stay_points',
      where: 'id = ?',
      whereArgs: [stayId],
      limit: 1,
    );

    await db.update(
      'stay_points',
      {
        'place_label': placeLabel,
        'bucket': bucket.name,
        'known_place_id': knownPlaceId,
      },
      where: 'id = ?',
      whereArgs: [stayId],
    );

    // Retroactively auto-tag any other untagged stays within 60m of this spot
    // so the user never has to tag the same place twice.
    if (targetRows.isNotEmpty) {
      final target = StayPoint.fromMap(targetRows.first);
      final untaggedRows = await db.query(
        'stay_points',
        where: 'bucket = ? AND id != ?',
        whereArgs: [LifeBucket.untagged.name, stayId],
      );
      for (final row in untaggedRows) {
        final other = StayPoint.fromMap(row);
        final dist = GeoMath.haversineMeters(
          target.latitude,
          target.longitude,
          other.latitude,
          other.longitude,
        );
        if (dist <= 60.0) {
          await db.update(
            'stay_points',
            {
              'place_label': placeLabel,
              'bucket': bucket.name,
              'known_place_id': knownPlaceId,
            },
            where: 'id = ?',
            whereArgs: [other.id],
          );
        }
      }
    }
  }

  // --- Transit Legs ---

  Future<void> insertTransitLeg(TransitLeg leg) async {
    final db = await database;
    await db.insert(
      'transit_legs',
      leg.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<TransitLeg>> getTransitLegsInRange(
    DateTime start,
    DateTime end,
  ) async {
    final db = await database;
    final rows = await db.query(
      'transit_legs',
      where: 'start_time >= ? AND start_time <= ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'start_time DESC',
    );
    return rows.map(TransitLeg.fromMap).toList();
  }

  // --- Raw Pings ---

  Future<void> insertRawPing(RawPing ping) async {
    final db = await database;
    await db.insert('raw_pings', ping.toMap());
  }

  Future<List<RawPing>> getRecentPings({int limit = 60}) async {
    final db = await database;
    final rows = await db.query(
      'raw_pings',
      orderBy: 'timestamp ASC',
      limit: limit,
    );
    return rows.map(RawPing.fromMap).toList();
  }

  Future<void> prunePingsBefore(DateTime cutoff) async {
    final db = await database;
    await db.delete(
      'raw_pings',
      where: 'timestamp < ?',
      whereArgs: [cutoff.toIso8601String()],
    );
  }

  Future<void> clearDemoData() async {
    final db = await database;
    await db.delete('transit_legs', where: "id LIKE 'demo-%'");
    await db.delete('stay_points', where: "id LIKE 'demo-%'");
    await db.delete('known_places', where: "id LIKE 'demo-%'");
  }
}
