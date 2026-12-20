import fs from 'node:fs';
import path from 'node:path';
import { LifeBucket } from '@life-roi/shared';

export interface ReclaimEntry {
  id?: string;
  title: string;
  durationMinutes: number;
  bucketName: string;
  timestamp: string;
}

export interface IfThenRule {
  enabled: boolean;
  bucket: LifeBucket;
  minMinutes: number;
  afterHour: number;
  suggestion: string;
}

export interface DuoPartner {
  n: string;
  l: number;
  lt: string;
  s: number;
  r: number;
  u: string;
}

interface PersistedWorkflows {
  reclaimEntries: ReclaimEntry[];
  ifThenRule: IfThenRule;
  duoPartner: DuoPartner | null;
}

const DEFAULT_RULE: IfThenRule = {
  enabled: false,
  bucket: 'home',
  minMinutes: 90,
  afterHour: 20,
  suggestion: '15-Min Walk or Reading',
};

export class WorkflowsStore {
  private reclaimEntries: ReclaimEntry[] = [];
  private ifThenRule: IfThenRule = { ...DEFAULT_RULE };
  private duoPartner: DuoPartner | null = null;
  private readonly filePath: string | null;

  constructor(dataDir?: string) {
    if (dataDir) {
      fs.mkdirSync(dataDir, { recursive: true });
      this.filePath = path.join(dataDir, 'workflows-store.json');
      this.load();
    } else {
      this.filePath = null;
    }
  }

  private load(): void {
    if (!this.filePath || !fs.existsSync(this.filePath)) return;
    try {
      const raw = fs.readFileSync(this.filePath, 'utf-8');
      const parsed = JSON.parse(raw) as Partial<PersistedWorkflows>;
      this.reclaimEntries = parsed.reclaimEntries ?? [];
      this.ifThenRule = parsed.ifThenRule ?? { ...DEFAULT_RULE };
      this.duoPartner = parsed.duoPartner ?? null;
    } catch (err) {
      console.warn('Failed to load workflows store, starting fresh:', err);
    }
  }

  private persist(): void {
    if (!this.filePath) return;
    const data: PersistedWorkflows = {
      reclaimEntries: this.reclaimEntries,
      ifThenRule: this.ifThenRule,
      duoPartner: this.duoPartner,
    };
    const tmp = `${this.filePath}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(data, null, 2), 'utf-8');
    fs.renameSync(tmp, this.filePath);
  }

  getReclaims(): ReclaimEntry[] {
    return this.reclaimEntries;
  }

  addReclaim(entry: ReclaimEntry): ReclaimEntry[] {
    this.reclaimEntries = [entry, ...this.reclaimEntries].slice(0, 100);
    this.persist();
    return this.reclaimEntries;
  }

  getWeeklyReclaimStats(nowMs = Date.now()): {
    totalMinutes: number;
    swapCount: number;
  } {
    const cutoff = nowMs - 7 * 24 * 60 * 60 * 1000;
    const recent = this.reclaimEntries.filter((e) => {
      const t = Date.parse(e.timestamp);
      return !Number.isNaN(t) && t >= cutoff;
    });
    const totalMinutes = recent.reduce((sum, e) => sum + e.durationMinutes, 0);
    return { totalMinutes, swapCount: recent.length };
  }

  getIfThenRule(): IfThenRule {
    return this.ifThenRule;
  }

  setIfThenRule(rule: IfThenRule): IfThenRule {
    this.ifThenRule = rule;
    this.persist();
    return this.ifThenRule;
  }

  getDuoPartner(): DuoPartner | null {
    return this.duoPartner;
  }

  setDuoPartner(partner: DuoPartner): DuoPartner {
    this.duoPartner = partner;
    this.persist();
    return this.duoPartner;
  }

  clearDuoPartner(): void {
    this.duoPartner = null;
    this.persist();
  }
}
