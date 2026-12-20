import 'package:uuid/uuid.dart';
import '../models/known_place.dart';
import '../models/life_bucket.dart';
import '../models/mood_rating.dart';
import '../models/stay_point.dart';
import '../models/transit_leg.dart';
import 'database_service.dart';

/// Seeds a realistic 7-day LifeROI dataset on-device so users can explore
/// Stay Points, Transit Legs, Mood Check-Ins, Weekly Mirror, Map, and Ask My Week.
class DemoDataService {
  static const _uuid = Uuid();
  static String _demoId() => 'demo-${_uuid.v4()}';

  static Future<void> seedSampleWeek() async {
    final db = DatabaseService.instance;
    await db.clearDemoData();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final home = KnownPlace(
      id: _demoId(),
      name: 'Home Apartment',
      bucket: LifeBucket.home,
      latitude: 12.9716,
      longitude: 77.5946,
      address: 'Indiranagar, Bengaluru',
      visitCount: 7,
      createdAt: today.subtract(const Duration(days: 14)),
    );

    final office = KnownPlace(
      id: _demoId(),
      name: 'Acme Studio Office',
      bucket: LifeBucket.workClient,
      latitude: 12.9352,
      longitude: 77.6245,
      address: 'Koramangala 4th Block',
      visitCount: 5,
      createdAt: today.subtract(const Duration(days: 14)),
    );

    final gym = KnownPlace(
      id: _demoId(),
      name: 'IronCore Fitness',
      bucket: LifeBucket.fitness,
      latitude: 12.9784,
      longitude: 77.6408,
      address: '100 Feet Road, Indiranagar',
      visitCount: 4,
      createdAt: today.subtract(const Duration(days: 14)),
    );

    final cafe = KnownPlace(
      id: _demoId(),
      name: 'Third Wave Roasters',
      bucket: LifeBucket.thirdPlaceSocial,
      latitude: 12.9698,
      longitude: 77.6382,
      address: '12th Main, Indiranagar',
      visitCount: 3,
      createdAt: today.subtract(const Duration(days: 10)),
    );

    final grocery = KnownPlace(
      id: _demoId(),
      name: 'FreshMart Groceries',
      bucket: LifeBucket.errands,
      latitude: 12.9735,
      longitude: 77.6120,
      address: 'CMH Road',
      visitCount: 2,
      createdAt: today.subtract(const Duration(days: 7)),
    );

    for (final p in [home, office, gym, cafe, grocery]) {
      await db.upsertKnownPlace(p);
    }

    // Generate 5 days of realistic stays & transit legs.
    for (var d = 4; d >= 0; d--) {
      final day = today.subtract(Duration(days: d));

      final morningHome = StayPoint(
        id: _demoId(),
        knownPlaceId: home.id,
        placeLabel: home.name,
        bucket: LifeBucket.home,
        latitude: home.latitude,
        longitude: home.longitude,
        address: home.address,
        startTime: day.add(const Duration(hours: 0)),
        endTime: day.add(const Duration(hours: 8, minutes: 30)),
      );

      final workStay = StayPoint(
        id: _demoId(),
        knownPlaceId: office.id,
        placeLabel: office.name,
        calendarTitle: d % 2 == 0 ? 'Product Sprint — Acme Corp' : null,
        bucket: LifeBucket.workClient,
        latitude: office.latitude,
        longitude: office.longitude,
        address: office.address,
        startTime: day.add(const Duration(hours: 9, minutes: 10)),
        endTime: day.add(const Duration(hours: 17, minutes: 30)),
        mood: d == 1 ? MoodRating.drained : MoodRating.neutral,
        moodNote: d == 1 ? 'Back-to-back status calls' : null,
      );

      final commuteOut = TransitLeg(
        id: _demoId(),
        fromStayId: morningHome.id,
        toStayId: workStay.id,
        fromLabel: home.name,
        toLabel: office.name,
        startTime: day.add(const Duration(hours: 8, minutes: 30)),
        endTime: day.add(const Duration(hours: 9, minutes: 10)),
        distanceMeters: 6400,
        avgSpeedMps: 2.66,
        mode: TransitMode.driving,
      );

      await db.upsertStayPoint(morningHome);
      await db.upsertStayPoint(workStay);
      await db.insertTransitLeg(commuteOut);

      if (d % 2 == 0) {
        final gymStay = StayPoint(
          id: _demoId(),
          knownPlaceId: gym.id,
          placeLabel: gym.name,
          bucket: LifeBucket.fitness,
          latitude: gym.latitude,
          longitude: gym.longitude,
          address: gym.address,
          startTime: day.add(const Duration(hours: 18, minutes: 5)),
          endTime: day.add(const Duration(hours: 19, minutes: 15)),
          mood: MoodRating.energized,
          moodNote: 'Great strength session',
        );

        final toGym = TransitLeg(
          id: _demoId(),
          fromStayId: workStay.id,
          toStayId: gymStay.id,
          fromLabel: office.name,
          toLabel: gym.name,
          startTime: day.add(const Duration(hours: 17, minutes: 30)),
          endTime: day.add(const Duration(hours: 18, minutes: 5)),
          distanceMeters: 5200,
          avgSpeedMps: 2.47,
          mode: TransitMode.driving,
        );

        await db.upsertStayPoint(gymStay);
        await db.insertTransitLeg(toGym);
      } else {
        final cafeStay = StayPoint(
          id: _demoId(),
          knownPlaceId: cafe.id,
          placeLabel: cafe.name,
          calendarTitle: 'Coffee Catchup — Maya',
          bucket: LifeBucket.thirdPlaceSocial,
          latitude: cafe.latitude,
          longitude: cafe.longitude,
          address: cafe.address,
          startTime: day.add(const Duration(hours: 18, minutes: 0)),
          endTime: day.add(const Duration(hours: 19, minutes: 20)),
          mood: MoodRating.energized,
          moodNote: 'Deep conversation, felt recharged',
        );

        final toCafe = TransitLeg(
          id: _demoId(),
          fromStayId: workStay.id,
          toStayId: cafeStay.id,
          fromLabel: office.name,
          toLabel: cafe.name,
          startTime: day.add(const Duration(hours: 17, minutes: 30)),
          endTime: day.add(const Duration(hours: 18, minutes: 0)),
          distanceMeters: 4300,
          avgSpeedMps: 2.38,
          mode: TransitMode.driving,
        );

        await db.upsertStayPoint(cafeStay);
        await db.insertTransitLeg(toCafe);
      }
    }

    // Add one untagged spot today so the user can experience 1-tap bucket tagging.
    await db.upsertStayPoint(
      StayPoint(
        id: _demoId(),
        placeLabel: '12th Main Road, Indiranagar',
        bucket: LifeBucket.untagged,
        latitude: 12.9702,
        longitude: 77.6412,
        address: '12th Main Road, Indiranagar',
        startTime: today.add(const Duration(hours: 19, minutes: 30)),
        endTime: today.add(const Duration(hours: 20, minutes: 25)),
      ),
    );
  }
}
