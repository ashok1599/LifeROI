import fs from 'node:fs';
import path from 'node:path';
import {
  haversineMeters,
  KnownPlace,
  LifeBucket,
  MoodRating,
  StayPoint,
  TransitLeg,
} from '@life-roi/shared';

interface PersistedData {
  stays: StayPoint[];
  legs: TransitLeg[];
  places: KnownPlace[];
}

export class LocationStore {
  private stays = new Map<string, StayPoint>();
  private legs = new Map<string, TransitLeg>();
  private places = new Map<string, KnownPlace>();
  private readonly filePath: string | null;

  constructor(dataDir?: string) {
    if (dataDir) {
      fs.mkdirSync(dataDir, { recursive: true });
      this.filePath = path.join(dataDir, 'location-store.json');
      this.load();
    } else {
      this.filePath = null;
    }
  }

  private load(): void {
    if (!this.filePath || !fs.existsSync(this.filePath)) return;
    try {
      const raw = fs.readFileSync(this.filePath, 'utf-8');
      const parsed = JSON.parse(raw) as Partial<PersistedData>;
      for (const s of parsed.stays ?? []) this.stays.set(s.id, s);
      for (const l of parsed.legs ?? []) this.legs.set(l.id, l);
      for (const p of parsed.places ?? []) this.places.set(p.id, p);
    } catch (err) {
      console.warn('Failed to load location store, starting empty:', err);
    }
  }

  private persist(): void {
    if (!this.filePath) return;
    const data: PersistedData = {
      stays: Array.from(this.stays.values()),
      legs: Array.from(this.legs.values()),
      places: Array.from(this.places.values()),
    };
    const tmp = `${this.filePath}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(data, null, 2), 'utf-8');
    fs.renameSync(tmp, this.filePath);
  }

  /** Matches an untagged stay against known places within radiusMeters. */
  private autoTagStay(stay: StayPoint): StayPoint {
    if (stay.bucket !== 'untagged') return stay;
    for (const place of this.places.values()) {
      const dist = haversineMeters(
        stay.latitude,
        stay.longitude,
        place.latitude,
        place.longitude,
      );
      if (dist <= (place.radiusMeters || 60)) {
        return {
          ...stay,
          knownPlaceId: place.id,
          placeLabel: place.name,
          bucket: place.bucket,
        };
      }
    }
    return stay;
  }

  getStays(fromIso?: string, toIso?: string): StayPoint[] {
    const fromMs = fromIso ? Date.parse(fromIso) : -Infinity;
    const toMs = toIso ? Date.parse(toIso) : Infinity;
    return Array.from(this.stays.values())
      .filter((s) => {
        const t = Date.parse(s.startTime);
        return t >= fromMs && t <= toMs;
      })
      .sort((a, b) => Date.parse(b.startTime) - Date.parse(a.startTime));
  }

  upsertStays(items: StayPoint[]): StayPoint[] {
    const saved: StayPoint[] = [];
    for (const item of items) {
      const tagged = this.autoTagStay(item);
      this.stays.set(tagged.id, tagged);
      saved.push(tagged);
    }
    this.persist();
    return saved;
  }

  tagStay(
    stayId: string,
    placeLabel: string,
    bucket: LifeBucket,
    knownPlaceId?: string,
  ): StayPoint | null {
    const existing = this.stays.get(stayId);
    if (!existing) return null;
    const updated: StayPoint = {
      ...existing,
      placeLabel: placeLabel.trim(),
      bucket,
      knownPlaceId: knownPlaceId ?? existing.knownPlaceId ?? null,
    };
    this.stays.set(stayId, updated);
    this.persist();
    return updated;
  }

  updateStayMood(
    stayId: string,
    mood: MoodRating,
    moodNote?: string | null,
  ): StayPoint | null {
    const existing = this.stays.get(stayId);
    if (!existing) return null;
    const updated: StayPoint = {
      ...existing,
      mood,
      moodNote: moodNote ?? existing.moodNote ?? null,
    };
    this.stays.set(stayId, updated);
    this.persist();
    return updated;
  }

  updateStayActivity(
    stayId: string,
    activityLabel: string | null,
    bucket?: LifeBucket,
  ): StayPoint | null {
    const existing = this.stays.get(stayId);
    if (!existing) return null;
    const cleaned = activityLabel?.trim();
    const updated: StayPoint = {
      ...existing,
      calendarTitle: cleaned ? cleaned : null,
      bucket: bucket ?? existing.bucket,
    };
    this.stays.set(stayId, updated);
    this.persist();
    return updated;
  }

  getLegs(fromIso?: string, toIso?: string): TransitLeg[] {
    const fromMs = fromIso ? Date.parse(fromIso) : -Infinity;
    const toMs = toIso ? Date.parse(toIso) : Infinity;
    return Array.from(this.legs.values())
      .filter((l) => {
        const t = Date.parse(l.startTime);
        return t >= fromMs && t <= toMs;
      })
      .sort((a, b) => Date.parse(b.startTime) - Date.parse(a.startTime));
  }

  upsertLegs(items: TransitLeg[]): TransitLeg[] {
    for (const item of items) {
      this.legs.set(item.id, item);
    }
    this.persist();
    return items;
  }

  getPlaces(): KnownPlace[] {
    return Array.from(this.places.values()).sort(
      (a, b) => b.visitCount - a.visitCount,
    );
  }

  upsertPlaces(items: KnownPlace[]): KnownPlace[] {
    for (const item of items) {
      this.places.set(item.id, item);
    }
    this.persist();
    return items;
  }

  syncAll(payload: {
    stays?: StayPoint[];
    legs?: TransitLeg[];
    places?: KnownPlace[];
  }): { staysCount: number; legsCount: number; placesCount: number } {
    if (payload.places?.length) this.upsertPlaces(payload.places);
    if (payload.stays?.length) this.upsertStays(payload.stays);
    if (payload.legs?.length) this.upsertLegs(payload.legs);
    return {
      staysCount: this.stays.size,
      legsCount: this.legs.size,
      placesCount: this.places.size,
    };
  }

  clearDemoData(): { removedStays: number; removedLegs: number; removedPlaces: number } {
    let removedStays = 0;
    let removedLegs = 0;
    let removedPlaces = 0;
    for (const id of Array.from(this.stays.keys())) {
      if (id.startsWith('demo-')) {
        this.stays.delete(id);
        removedStays++;
      }
    }
    for (const id of Array.from(this.legs.keys())) {
      if (id.startsWith('demo-')) {
        this.legs.delete(id);
        removedLegs++;
      }
    }
    for (const id of Array.from(this.places.keys())) {
      if (id.startsWith('demo-')) {
        this.places.delete(id);
        removedPlaces++;
      }
    }
    this.persist();
    return { removedStays, removedLegs, removedPlaces };
  }
}
