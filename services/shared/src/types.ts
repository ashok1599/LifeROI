export type LifeBucket =
  | 'home'
  | 'workClient'
  | 'fitness'
  | 'thirdPlaceSocial'
  | 'errands'
  | 'untagged';

export const CORE_BUCKETS: LifeBucket[] = [
  'home',
  'workClient',
  'fitness',
  'thirdPlaceSocial',
  'errands',
];

export const ALL_BUCKETS: LifeBucket[] = [...CORE_BUCKETS, 'untagged'];

export type MoodRating = 'energized' | 'neutral' | 'drained';

export function moodScore(mood: MoodRating): number {
  switch (mood) {
    case 'energized':
      return 1;
    case 'neutral':
      return 0;
    case 'drained':
      return -1;
  }
}

export type TransitMode = 'walking' | 'cycling' | 'driving';

export interface StayPoint {
  id: string;
  knownPlaceId?: string | null;
  placeLabel: string;
  calendarTitle?: string | null;
  bucket: LifeBucket;
  latitude: number;
  longitude: number;
  address?: string | null;
  startTime: string;
  endTime: string;
  mood?: MoodRating | null;
  moodNote?: string | null;
  isOngoing?: boolean;
}

export interface TransitLeg {
  id: string;
  fromStayId?: string | null;
  toStayId?: string | null;
  fromLabel: string;
  toLabel: string;
  startTime: string;
  endTime: string;
  distanceMeters: number;
  avgSpeedMps: number;
  mode: TransitMode;
}

export interface KnownPlace {
  id: string;
  name: string;
  bucket: LifeBucket;
  latitude: number;
  longitude: number;
  radiusMeters: number;
  address?: string | null;
  visitCount: number;
  createdAt: string;
}

export interface CoordinateStrippedStay {
  place_label: string;
  bucket: LifeBucket;
  start_time: string;
  end_time: string;
  duration_minutes: number;
  mood: MoodRating | null;
  mood_note: string | null;
}

export interface CoordinateStrippedLeg {
  from_label: string;
  to_label: string;
  start_time: string;
  end_time: string;
  duration_minutes: number;
  distance_km: number;
  mode: TransitMode;
}

export interface CoordinateStrippedPayload {
  stays: CoordinateStrippedStay[];
  transit_legs: CoordinateStrippedLeg[];
}

export interface PlaceEnergySummary {
  placeLabel: string;
  bucket: LifeBucket;
  visitCount: number;
  totalDurationMinutes: number;
  averageMoodScore: number;
}

export interface WeeklyDigest {
  weekStart: string;
  weekEnd: string;
  bucketDurationsMinutes: Record<LifeBucket, number>;
  totalTrackedStayMinutes: number;
  totalTransitMinutes: number;
  totalTransitKm: number;
  topEnergizingPlaces: PlaceEnergySummary[];
  topDrainingPlaces: PlaceEnergySummary[];
  energizedCount: number;
  neutralCount: number;
  drainedCount: number;
}
