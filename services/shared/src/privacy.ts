import {
  CoordinateStrippedLeg,
  CoordinateStrippedPayload,
  CoordinateStrippedStay,
  StayPoint,
  TransitLeg,
} from './types.js';

function diffMinutes(startIso: string, endIso: string): number {
  const start = Date.parse(startIso);
  const end = Date.parse(endIso);
  if (Number.isNaN(start) || Number.isNaN(end)) return 0;
  return Math.max(0, Math.round((end - start) / 60000));
}

/**
 * Strips all raw coordinates (latitude, longitude, address) from stays and legs
 * before sending any activity context to an LLM.
 */
export function stripCoordinates(
  stays: Array<Partial<StayPoint> & Record<string, unknown>>,
  legs: Array<Partial<TransitLeg> & Record<string, unknown>>,
): CoordinateStrippedPayload {
  const strippedStays: CoordinateStrippedStay[] = stays.map((s) => {
    const startTime = String(s.startTime ?? s.start_time ?? '');
    const endTime = String(s.endTime ?? s.end_time ?? '');
    const placeLabel = String(s.placeLabel ?? s.place_label ?? 'Unknown');
    const calendarTitle = s.calendarTitle ?? s.calendar_title;
    const effectiveLabel =
      typeof calendarTitle === 'string' && calendarTitle.trim().length > 0
        ? `${calendarTitle} (${placeLabel})`
        : placeLabel;

    return {
      place_label: effectiveLabel,
      bucket: (s.bucket as StayPoint['bucket']) ?? 'untagged',
      start_time: startTime,
      end_time: endTime,
      duration_minutes:
        typeof s.duration_minutes === 'number'
          ? s.duration_minutes
          : diffMinutes(startTime, endTime),
      mood: (s.mood as StayPoint['mood']) ?? null,
      mood_note:
        typeof (s.moodNote ?? s.mood_note) === 'string'
          ? String(s.moodNote ?? s.mood_note)
          : null,
    };
  });

  const strippedLegs: CoordinateStrippedLeg[] = legs.map((l) => {
    const startTime = String(l.startTime ?? l.start_time ?? '');
    const endTime = String(l.endTime ?? l.end_time ?? '');
    const distanceMeters = Number(
      l.distanceMeters ?? l.distance_meters ?? 0,
    );

    return {
      from_label: String(l.fromLabel ?? l.from_label ?? 'Unknown'),
      to_label: String(l.toLabel ?? l.to_label ?? 'Unknown'),
      start_time: startTime,
      end_time: endTime,
      duration_minutes:
        typeof l.duration_minutes === 'number'
          ? l.duration_minutes
          : diffMinutes(startTime, endTime),
      distance_km:
        typeof l.distance_km === 'number'
          ? l.distance_km
          : Number((distanceMeters / 1000).toFixed(2)),
      mode: (l.mode as TransitLeg['mode']) ?? 'driving',
    };
  });

  return {
    stays: strippedStays,
    transit_legs: strippedLegs,
  };
}
