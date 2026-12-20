import {
  ALL_BUCKETS,
  LifeBucket,
  moodScore,
  PlaceEnergySummary,
  StayPoint,
  TransitLeg,
  WeeklyDigest,
} from '@life-roi/shared';

function durationMinutes(startIso: string, endIso: string): number {
  const start = Date.parse(startIso);
  const end = Date.parse(endIso);
  if (Number.isNaN(start) || Number.isNaN(end)) return 0;
  return Math.max(0, Math.floor((end - start) / 60000));
}

export function computeWeeklyDigest(params: {
  weekStart: string;
  weekEnd: string;
  stays: StayPoint[];
  legs: TransitLeg[];
}): WeeklyDigest {
  const bucketDurationsMinutes: Record<LifeBucket, number> = {
    home: 0,
    workClient: 0,
    fitness: 0,
    thirdPlaceSocial: 0,
    errands: 0,
    untagged: 0,
  };

  for (const b of ALL_BUCKETS) {
    bucketDurationsMinutes[b] = 0;
  }

  let totalTrackedStayMinutes = 0;
  let energizedCount = 0;
  let neutralCount = 0;
  let drainedCount = 0;

  const staysByPlace = new Map<string, StayPoint[]>();

  for (const stay of params.stays) {
    const mins = durationMinutes(stay.startTime, stay.endTime);
    bucketDurationsMinutes[stay.bucket] =
      (bucketDurationsMinutes[stay.bucket] ?? 0) + mins;
    totalTrackedStayMinutes += mins;

    if (stay.mood === 'energized') energizedCount++;
    if (stay.mood === 'neutral') neutralCount++;
    if (stay.mood === 'drained') drainedCount++;

    if (stay.mood && stay.bucket !== 'home') {
      const list = staysByPlace.get(stay.placeLabel) ?? [];
      list.push(stay);
      staysByPlace.set(stay.placeLabel, list);
    }
  }

  let totalTransitMinutes = 0;
  let totalTransitKm = 0;
  for (const leg of params.legs) {
    totalTransitMinutes += durationMinutes(leg.startTime, leg.endTime);
    totalTransitKm += leg.distanceMeters / 1000.0;
  }

  const summaries: PlaceEnergySummary[] = [];
  for (const [placeLabel, placeStays] of staysByPlace.entries()) {
    const totalDurationMinutes = placeStays.reduce(
      (acc, s) => acc + durationMinutes(s.startTime, s.endTime),
      0,
    );
    const avgScore =
      placeStays.reduce(
        (acc, s) => acc + (s.mood ? moodScore(s.mood) : 0),
        0,
      ) / placeStays.length;

    summaries.push({
      placeLabel,
      bucket: placeStays[0].bucket,
      visitCount: placeStays.length,
      totalDurationMinutes,
      averageMoodScore: Number(avgScore.toFixed(3)),
    });
  }

  const topEnergizingPlaces = summaries
    .filter((s) => s.averageMoodScore > 0)
    .sort((a, b) => b.averageMoodScore - a.averageMoodScore)
    .slice(0, 3);

  const topDrainingPlaces = summaries
    .filter((s) => s.averageMoodScore < 0)
    .sort((a, b) => a.averageMoodScore - b.averageMoodScore)
    .slice(0, 3);

  return {
    weekStart: params.weekStart,
    weekEnd: params.weekEnd,
    bucketDurationsMinutes,
    totalTrackedStayMinutes,
    totalTransitMinutes,
    totalTransitKm: Number(totalTransitKm.toFixed(2)),
    topEnergizingPlaces,
    topDrainingPlaces,
    energizedCount,
    neutralCount,
    drainedCount,
  };
}
