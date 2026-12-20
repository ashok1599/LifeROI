import 'package:flutter_test/flutter_test.dart';
import 'package:life_roi/models/known_place.dart';
import 'package:life_roi/models/life_bucket.dart';
import 'package:life_roi/models/mood_rating.dart';
import 'package:life_roi/models/stay_point.dart';
import 'package:life_roi/models/transit_leg.dart';
import 'package:life_roi/models/weekly_digest.dart';
import 'package:life_roi/services/activity_suggestions_service.dart';
import 'package:life_roi/services/gemini_insights_service.dart';
import 'package:life_roi/services/geo_math.dart';
import 'package:life_roi/services/smart_defaults_service.dart';

void main() {
  group('GeoMath', () {
    test('haversineMeters computes realistic short distance', () {
      // ~111m per 0.001 degree latitude
      final d = GeoMath.haversineMeters(12.9716, 77.5946, 12.9726, 77.5946);
      expect(d, inInclusiveRange(105.0, 115.0));
    });

    test('detectStayCluster triggers when stationary >10 mins within 50m', () {
      final t0 = DateTime(2026, 12, 20, 9, 0);
      final pings = [
        (lat: 12.97160, lon: 77.59460, time: t0),
        (lat: 12.97165, lon: 77.59462, time: t0.add(const Duration(minutes: 5))),
        (lat: 12.97162, lon: 77.59464, time: t0.add(const Duration(minutes: 12))),
      ];
      final cluster = GeoMath.detectStayCluster(pings);
      expect(cluster, isNotNull);
      expect(cluster!.duration.inMinutes, 12);
    });

    test('detectStayCluster returns null if duration < 10 mins', () {
      final t0 = DateTime(2026, 12, 20, 9, 0);
      final pings = [
        (lat: 12.97160, lon: 77.59460, time: t0),
        (lat: 12.97162, lon: 77.59462, time: t0.add(const Duration(minutes: 7))),
      ];
      expect(GeoMath.detectStayCluster(pings), isNull);
    });

    test('matchKnownPlace matches within radius', () {
      final place = KnownPlace(
        id: 'p1',
        name: 'IronCore Fitness',
        bucket: LifeBucket.fitness,
        latitude: 12.9784,
        longitude: 77.6408,
        radiusMeters: 60,
        createdAt: DateTime(2026, 12, 1),
      );
      final matched = GeoMath.matchKnownPlace(12.9785, 77.6409, [place]);
      expect(matched?.id, 'p1');
    });
  });

  group('Privacy & WeeklyDigest', () {
    test('coordinate-stripped payload omits latitude and longitude', () {
      final stay = StayPoint(
        id: 's1',
        placeLabel: 'Third Wave Roasters',
        calendarTitle: 'Client Meeting — Acme',
        bucket: LifeBucket.workClient,
        latitude: 12.9698,
        longitude: 77.6382,
        startTime: DateTime(2026, 12, 20, 10, 0),
        endTime: DateTime(2026, 12, 20, 11, 30),
        mood: MoodRating.energized,
      );

      final payload = GeminiInsightsService.buildCoordinateStrippedPayload(
        stays: [stay],
        legs: const [],
      );
      final stayJson = (payload['stays'] as List).first as Map<String, dynamic>;
      expect(stayJson.containsKey('latitude'), isFalse);
      expect(stayJson.containsKey('longitude'), isFalse);
      expect(stayJson['place_label'], 'Third Wave Roasters');
      expect(stayJson['calendar_context'], 'Client Meeting — Acme');
    });

    test('GeminiInsightsService.answerLocally works without API key', () {
      final t0 = DateTime.now().subtract(const Duration(hours: 4));
      final stays = [
        StayPoint(
          id: '1',
          placeLabel: 'IronCore Fitness',
          bucket: LifeBucket.fitness,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 1)),
          mood: MoodRating.energized,
        ),
        StayPoint(
          id: '2',
          placeLabel: 'Home',
          calendarTitle: 'Doomscrolling',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0.add(const Duration(hours: 2)),
          endTime: t0.add(const Duration(hours: 3)),
        ),
      ];

      final scrollAnswer = GeminiInsightsService.answerLocally(
        question: 'Where am I losing time to scrolling?',
        stays: stays,
        legs: const [],
      );
      expect(scrollAnswer, contains('1.0h'));
      expect(scrollAnswer, contains('Doomscrolling'));

      final gymAnswer = GeminiInsightsService.answerLocally(
        question: 'How much time at the gym vs commute?',
        stays: stays,
        legs: const [],
      );
      expect(gymAnswer, contains('Fitness: 1.0h'));
    });

    test('WeeklyDigest computes bucket split, transit, and top energizer/drain', () {
      final t0 = DateTime(2026, 12, 20, 8, 0);
      final stays = [
        StayPoint(
          id: '1',
          placeLabel: 'IronCore Fitness',
          bucket: LifeBucket.fitness,
          latitude: 12.97,
          longitude: 77.64,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 1)),
          mood: MoodRating.energized,
        ),
        StayPoint(
          id: '2',
          placeLabel: 'Acme Office',
          bucket: LifeBucket.workClient,
          latitude: 12.93,
          longitude: 77.62,
          startTime: t0.add(const Duration(hours: 2)),
          endTime: t0.add(const Duration(hours: 5)),
          mood: MoodRating.drained,
        ),
      ];
      final legs = [
        TransitLeg(
          id: 'l1',
          fromLabel: 'IronCore Fitness',
          toLabel: 'Acme Office',
          startTime: t0.add(const Duration(hours: 1)),
          endTime: t0.add(const Duration(hours: 2)),
          distanceMeters: 5000,
          avgSpeedMps: 1.38,
          mode: TransitMode.walking,
        ),
      ];

      final digest = WeeklyDigest.compute(
        weekStart: t0,
        weekEnd: t0.add(const Duration(days: 7)),
        stays: stays,
        legs: legs,
      );

      expect(digest.bucketDurations[LifeBucket.fitness]?.inHours, 1);
      expect(digest.bucketDurations[LifeBucket.workClient]?.inHours, 3);
      expect(digest.totalTransitKm, 5.0);
      expect(digest.topEnergizingPlaces.first.placeLabel, 'IronCore Fitness');
      expect(digest.topDrainingPlaces.first.placeLabel, 'Acme Office');
    });
  });

  group('ActivitySuggestionsService', () {
    test('buildInsight stays neutral when no Doomscrolling is logged', () {
      final digest = WeeklyDigest(
        weekStart: DateTime(2026, 12, 13),
        weekEnd: DateTime(2026, 12, 20),
        bucketDurations: const {
          LifeBucket.home: Duration(hours: 40),
          LifeBucket.workClient: Duration(hours: 20),
          LifeBucket.fitness: Duration(hours: 1),
          LifeBucket.thirdPlaceSocial: Duration(hours: 2),
          LifeBucket.errands: Duration(hours: 2),
        },
        totalTrackedStayDuration: const Duration(hours: 65),
        totalTransitDuration: const Duration(hours: 2),
        totalTransitKm: 18.0,
        topEnergizingPlaces: const [],
        topDrainingPlaces: const [],
        energizedCount: 1,
        neutralCount: 2,
        drainedCount: 1,
      );

      final insight = ActivitySuggestionsService.instance.buildInsight(digest);
      expect(insight.headline, 'Explore off-screen activities for your week');
      expect(insight.recommended.length, 3);
    });

    test('buildInsight highlights Doomscrolling when explicitly tagged', () {
      final t0 = DateTime(2026, 12, 14, 21, 0);
      final digest = WeeklyDigest(
        weekStart: DateTime(2026, 12, 13),
        weekEnd: DateTime(2026, 12, 20),
        bucketDurations: const {
          LifeBucket.home: Duration(hours: 40),
          LifeBucket.workClient: Duration(hours: 20),
          LifeBucket.fitness: Duration(hours: 10),
          LifeBucket.thirdPlaceSocial: Duration(hours: 10),
          LifeBucket.errands: Duration(hours: 2),
        },
        totalTrackedStayDuration: const Duration(hours: 82),
        totalTransitDuration: const Duration(hours: 1),
        totalTransitKm: 10.0,
        topEnergizingPlaces: const [],
        topDrainingPlaces: const [],
        energizedCount: 2,
        neutralCount: 1,
        drainedCount: 0,
      );

      final stays = [
        StayPoint(
          id: 'h1',
          placeLabel: 'Home',
          calendarTitle: 'Deep Focus / Hobby · Doomscrolling',
          bucket: LifeBucket.home,
          latitude: 12.97,
          longitude: 77.59,
          startTime: t0,
          endTime: t0.add(const Duration(hours: 2)),
        ),
      ];

      final insight = ActivitySuggestionsService.instance.buildInsight(
        digest,
        stays: stays,
      );
      expect(insight.headline, contains('Doomscrolling'));
      expect(insight.headline, contains('Late Night'));
      expect(insight.headline, contains('Home'));
    });

    test('suggestionsForMaxMinutes filters by duration cap', () {
      final quick =
          ActivitySuggestionsService.instance.suggestionsForMaxMinutes(15);
      expect(quick, isNotEmpty);
      expect(quick.every((s) => s.durationMinutes <= 15), isTrue);
    });
  });

  group('SmartDefaultsService', () {
    test('inferBucket matches place names and calendar titles', () {
      expect(
        SmartDefaultsService.instance.inferBucket(
          placeLabel: 'IronCore Fitness',
        ),
        LifeBucket.fitness,
      );
      expect(
        SmartDefaultsService.instance.inferBucket(
          placeLabel: '123 Main St',
          calendarTitle: 'Client Sprint Review',
        ),
        LifeBucket.workClient,
      );
      expect(
        SmartDefaultsService.instance.inferBucket(
          placeLabel: 'Third Wave Coffee Roasters',
        ),
        LifeBucket.thirdPlaceSocial,
      );
      expect(
        SmartDefaultsService.instance.inferBucket(
          placeLabel: '42 Elm Street',
        ),
        LifeBucket.untagged,
      );
    });

    test('isOvernightSleep detects >= 5h Home stays starting at night', () {
      final nightStart = DateTime(2026, 12, 19, 23, 0);
      expect(
        SmartDefaultsService.instance.isOvernightSleep(
          bucket: LifeBucket.home,
          startTime: nightStart,
          endTime: nightStart.add(const Duration(hours: 7)),
        ),
        isTrue,
      );
      expect(
        SmartDefaultsService.instance.isOvernightSleep(
          bucket: LifeBucket.home,
          startTime: DateTime(2026, 12, 20, 14, 0),
          endTime: DateTime(2026, 12, 20, 19, 30),
        ),
        isFalse,
      );
    });
  });
}
