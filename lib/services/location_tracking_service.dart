import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';
import '../models/life_bucket.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import 'database_service.dart';
import 'geo_math.dart';
import 'geocoding_service.dart';
import 'if_then_rule_service.dart';
import 'notification_service.dart';
import 'smart_defaults_service.dart';
import 'wifi_awareness_service.dart';

/// Manages passive background GPS tracking, stay-point detection (>10m within ~50m),
/// transit leg recording, and 1-tap mood check-in triggers.
class LocationTrackingService {
  LocationTrackingService._();
  static final LocationTrackingService instance = LocationTrackingService._();

  static const _uuid = Uuid();
  static Future<void> _pingQueue = Future<void>.value();
  static const double _ongoingDepartureRadiusMeters = 100.0;
  bool _isRunning = false;

  bool get isRunning => _isRunning;

  Future<bool> hasLocationPermission() async {
    try {
      return await Permission.locationWhenInUse.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// 1-tap setup: starts tracking immediately once location is granted,
  /// then requests notification permissions without blocking.
  Future<bool> enableAutoPilot() async {
    final locOk = await requestLocationPermissions();
    if (!locOk) return false;
    await startTracking();
    unawaited(NotificationService.instance.requestPermissions());
    return true;
  }

  Future<bool> requestLocationPermissions() async {
    final locWhenInUse = await Permission.locationWhenInUse.request();
    if (!locWhenInUse.isGranted) return false;
    await Permission.locationAlways.request();
    return true;
  }

  Future<void> initializeBackgroundService() async {
    await NotificationService.instance.initialize();
    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onStart,
        autoStart: false,
        isForegroundMode: true,
        notificationChannelId: 'liferoi_tracking',
        initialNotificationTitle: 'TimeLine Active',
        initialNotificationContent:
            'Passively auditing stay points & transit on-device.',
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: _onStart,
        onBackground: _onIosBackground,
      ),
    );
  }

  Future<void> startTracking() async {
    final granted = await requestLocationPermissions();
    if (!granted) return;
    await initializeBackgroundService();
    final service = FlutterBackgroundService();
    await service.startService();
    _isRunning = true;
  }

  Future<void> stopTracking() async {
    final service = FlutterBackgroundService();
    service.invoke('stopService');
    _isRunning = false;
  }

  /// Grabs an immediate high-accuracy GPS fix on demand and updates stays/transit.
  Future<({bool ok, double speedMps})> pingNow() async {
    try {
      final hasPerm = await hasLocationPermission();
      if (!hasPerm) return (ok: false, speedMps: 0.0);
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      final speed = pos.speed < 0 ? 0.0 : pos.speed;
      await processIncomingPing(
        latitude: pos.latitude,
        longitude: pos.longitude,
        speedMps: speed,
        timestamp: DateTime.now(),
      );
      return (ok: true, speedMps: speed);
    } catch (_) {
      return (ok: false, speedMps: 0.0);
    }
  }

  @pragma('vm:entry-point')
  static Future<bool> _onIosBackground(ServiceInstance service) async {
    DartPluginRegistrant.ensureInitialized();
    return true;
  }

  @pragma('vm:entry-point')
  static void _onStart(ServiceInstance service) async {
    DartPluginRegistrant.ensureInitialized();

    // High accuracy + 25m distance filter tracks real live movement via GPS
    // instead of returning stale Wi-Fi/cell fixes.
    final LocationSettings locationSettings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
        intervalDuration: const Duration(seconds: 45),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      locationSettings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
        pauseLocationUpdatesAutomatically: false,
        activityType: ActivityType.other,
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 25,
      );
    }

    Future<void> recordPosition(Position position) async {
      await processIncomingPing(
        latitude: position.latitude,
        longitude: position.longitude,
        speedMps: position.speed < 0 ? 0 : position.speed,
        timestamp: DateTime.now(),
      );
    }

    // Grab a fresh high-accuracy fix on startup (fall back to cached only if needed).
    try {
      final initial = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      await recordPosition(initial);
    } catch (_) {
      try {
        final cached = await Geolocator.getLastKnownPosition();
        if (cached != null) {
          await recordPosition(cached);
        }
      } catch (_) {}
    }

    StreamSubscription<Position>? positionSub;
    positionSub = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(recordPosition);

    // Periodic fallback ensures stationary stays accumulate pings even if
    // the OS throttles the location stream while stationary.
    // When connected to a Known Place's bound Wi-Fi, skip waking GPS and
    // extend the ongoing stay directly to save battery.
    final periodicTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) async {
        try {
          final wifiPlaceId = await WifiAwarenessService.instance
              .getMatchedPlaceIdForCurrentWifi();
          if (wifiPlaceId != null) {
            final ongoing = await DatabaseService.instance.getOngoingStay();
            if (ongoing != null && ongoing.knownPlaceId == wifiPlaceId) {
              await DatabaseService.instance.upsertStayPoint(
                ongoing.copyWith(endTime: DateTime.now()),
              );
              return;
            }
          }
          final pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 10),
          );
          await recordPosition(pos);
        } catch (_) {
          // Ignore transient location errors.
        }
      },
    );

    service.on('stopService').listen((_) async {
      periodicTimer.cancel();
      await positionSub?.cancel();
      service.stopSelf();
    });
  }

  /// Processes a single GPS ping: updates raw buffer, detects stay points,
  /// closes departing stays, logs transit legs, and triggers mood check-ins.
  static Future<void> processIncomingPing({
    required double latitude,
    required double longitude,
    required double speedMps,
    required DateTime timestamp,
  }) {
    final next = _pingQueue.then(
      (_) => _processIncomingPingSerialized(
        latitude: latitude,
        longitude: longitude,
        speedMps: speedMps,
        timestamp: timestamp,
      ),
    );
    _pingQueue = next.catchError((_) {});
    return next;
  }

  static Future<void> _processIncomingPingSerialized({
    required double latitude,
    required double longitude,
    required double speedMps,
    required DateTime timestamp,
  }) async {
    final db = DatabaseService.instance;
    await db.insertRawPing(
      RawPing(
        latitude: latitude,
        longitude: longitude,
        speedMps: speedMps,
        timestamp: timestamp,
      ),
    );

    final ongoing = await db.getOngoingStay();

    if (ongoing != null) {
      final distFromStay = GeoMath.haversineMeters(
        ongoing.latitude,
        ongoing.longitude,
        latitude,
        longitude,
      );

      if (distFromStay <= _ongoingDepartureRadiusMeters) {
        // Still at the same stay point; throttle SQLite writes to once per minute.
        if (timestamp.difference(ongoing.endTime).inSeconds >= 60) {
          final updated = ongoing.copyWith(endTime: timestamp);
          await db.upsertStayPoint(updated);
          final rule = await IfThenRuleService.instance.loadRule();
          if (rule.matches(updated, timestamp)) {
            await NotificationService.instance
                .sendCustomRuleNudge(updated, rule.suggestion);
          } else if (updated.bucket == LifeBucket.home &&
              updated.durationMinutes >= 90 &&
              (updated.calendarTitle == null ||
                  updated.calendarTitle!.isEmpty)) {
            await NotificationService.instance.sendIdleHomeNudge(updated);
          }
        }
        return;
      }

      // User has left the ongoing stay! Finalize it.
      final autoSleep = (ongoing.calendarTitle == null ||
              ongoing.calendarTitle!.trim().isEmpty) &&
          SmartDefaultsService.instance.isOvernightSleep(
            bucket: ongoing.bucket,
            startTime: ongoing.startTime,
            endTime: timestamp,
          );
      final finalized = ongoing.copyWith(
        endTime: timestamp,
        isOngoing: false,
        calendarTitle: autoSleep ? 'Rest / Sleep' : ongoing.calendarTitle,
      );
      await db.upsertStayPoint(finalized);

      // Trigger 1-Tap Mood Check-In if notable non-home stay (>45 mins).
      if (finalized.isNotableNonHome) {
        await NotificationService.instance.sendMoodCheckIn(finalized);
      }

      // Prune pings belonging to the finalized stay so they cannot be
      // re-clustered into duplicate stays on subsequent ticks.
      await db.prunePingsBefore(timestamp);
    }

    // Check recent pings for a new stay cluster (>10 mins within ~50m).
    final recent = await db.getRecentPings(limit: 40);
    final cluster = GeoMath.detectStayCluster(
      recent
          .map((p) => (lat: p.latitude, lon: p.longitude, time: p.timestamp))
          .toList(),
    );

    if (cluster != null) {
      // Guard against overlapping duplicate stays at the same spot.
      final prevStay = await db.getLatestStay();
      if (prevStay != null &&
          !cluster.startTime.isAfter(prevStay.endTime) &&
          GeoMath.haversineMeters(
                prevStay.latitude,
                prevStay.longitude,
                cluster.centerLat,
                cluster.centerLon,
              ) <=
              120.0) {
        final resumed = prevStay.copyWith(
          endTime: cluster.endTime.isAfter(prevStay.endTime)
              ? cluster.endTime
              : prevStay.endTime,
          isOngoing: true,
        );
        await db.upsertStayPoint(resumed);
        await db.prunePingsBefore(cluster.endTime);
        return;
      }

      final knownPlaces = await db.getAllKnownPlaces();
      final matched = GeoMath.matchKnownPlace(
        cluster.centerLat,
        cluster.centerLon,
        knownPlaces,
      );

      final address = await GeocodingService.instance.reverseGeocode(
        cluster.centerLat,
        cluster.centerLon,
      );

      final inferredBucket = matched?.bucket ??
          SmartDefaultsService.instance.inferBucket(
            placeLabel: address,
          );
      final newStayId = _uuid.v4();
      final newStay = StayPoint(
        id: newStayId,
        knownPlaceId: matched?.id,
        placeLabel: matched?.name ?? address,
        bucket: inferredBucket,
        latitude: cluster.centerLat,
        longitude: cluster.centerLon,
        address: address,
        startTime: cluster.startTime,
        endTime: cluster.endTime,
        isOngoing: true,
      );

      if (matched != null) {
        await db.incrementPlaceVisit(matched.id);
      }

      // Create transit leg from previous stay if one exists.
      if (prevStay != null &&
          prevStay.id != newStayId &&
          cluster.startTime.isAfter(prevStay.endTime)) {
        final dist = GeoMath.haversineMeters(
          prevStay.latitude,
          prevStay.longitude,
          newStay.latitude,
          newStay.longitude,
        );
        final legDuration = cluster.startTime.difference(prevStay.endTime);
        final avgSpeed = GeoMath.speedMps(dist, legDuration);
        await db.insertTransitLeg(
          TransitLeg(
            id: _uuid.v4(),
            fromStayId: prevStay.id,
            toStayId: newStayId,
            fromLabel: prevStay.placeLabel,
            toLabel: newStay.placeLabel,
            startTime: prevStay.endTime,
            endTime: cluster.startTime,
            distanceMeters: dist,
            avgSpeedMps: avgSpeed,
            mode: TransitMode.fromSpeedMps(avgSpeed),
          ),
        );
      }

      await db.upsertStayPoint(newStay);
      await db.prunePingsBefore(cluster.startTime);
    }
  }
}
