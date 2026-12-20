#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline';
import { fileURLToPath } from 'node:url';
import {
  LifeBucket,
  StayPoint,
  TransitLeg,
  stripCoordinates,
} from '@life-roi/shared';

interface JsonRpcRequest {
  jsonrpc?: string;
  id?: string | number | null;
  method: string;
  params?: Record<string, unknown>;
}

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const LOCATION_SERVICE_URL =
  process.env.LOCATION_SERVICE_URL ?? 'http://localhost:3001';
const ANALYTICS_SERVICE_URL =
  process.env.ANALYTICS_SERVICE_URL ?? 'http://localhost:3002';
const DEFAULT_DATA_FILE = path.resolve(
  __dirname,
  '../../location-service/data/location-store.json',
);

async function loadLocalFallbackData(): Promise<{
  stays: StayPoint[];
  legs: TransitLeg[];
}> {
  const dataFile = process.env.LIFEROI_DATA_FILE ?? DEFAULT_DATA_FILE;
  if (!fs.existsSync(dataFile)) {
    return { stays: [], legs: [] };
  }
  try {
    const raw = fs.readFileSync(dataFile, 'utf8');
    const parsed = JSON.parse(raw) as {
      stays?: StayPoint[];
      legs?: TransitLeg[];
    };
    return {
      stays: parsed.stays ?? [],
      legs: parsed.legs ?? [],
    };
  } catch {
    return { stays: [], legs: [] };
  }
}

async function fetchStaysAndLegs(): Promise<{
  stays: StayPoint[];
  legs: TransitLeg[];
}> {
  try {
    const [staysRes, legsRes] = await Promise.all([
      fetch(`${LOCATION_SERVICE_URL}/stays`, {
        signal: AbortSignal.timeout(2500),
      }),
      fetch(`${LOCATION_SERVICE_URL}/legs`, {
        signal: AbortSignal.timeout(2500),
      }),
    ]);
    if (staysRes.ok && legsRes.ok) {
      const staysJson = (await staysRes.json()) as { stays?: StayPoint[] };
      const legsJson = (await legsRes.json()) as { legs?: TransitLeg[] };
      return {
        stays: staysJson.stays ?? [],
        legs: legsJson.legs ?? [],
      };
    }
  } catch {
    // Fall back to local store file if HTTP service is not running.
  }
  return loadLocalFallbackData();
}

function computeDigestSummary(
  stays: StayPoint[],
  legs: TransitLeg[],
  days: number,
) {
  const now = new Date();
  const cutoff = new Date(now.getTime() - days * 24 * 60 * 60 * 1000);
  const filteredStays = stays.filter(
    (s) => Date.parse(s.startTime) >= cutoff.getTime(),
  );
  const filteredLegs = legs.filter(
    (l) => Date.parse(l.startTime) >= cutoff.getTime(),
  );

  const bucketMinutes: Record<LifeBucket, number> = {
    home: 0,
    workClient: 0,
    fitness: 0,
    thirdPlaceSocial: 0,
    errands: 0,
    untagged: 0,
  };

  let doomscrollingMinutes = 0;
  let energizedCount = 0;
  let neutralCount = 0;
  let drainedCount = 0;

  for (const s of filteredStays) {
    const mins = Math.max(
      0,
      Math.round((Date.parse(s.endTime) - Date.parse(s.startTime)) / 60000),
    );
    const b = s.bucket ?? 'untagged';
    bucketMinutes[b] = (bucketMinutes[b] ?? 0) + mins;
    if ((s.calendarTitle ?? '').toLowerCase().includes('doomscrolling')) {
      doomscrollingMinutes += mins;
    }
    if (s.mood === 'energized') energizedCount++;
    if (s.mood === 'neutral') neutralCount++;
    if (s.mood === 'drained') drainedCount++;
  }

  let totalTransitMinutes = 0;
  let totalTransitKm = 0;
  for (const l of filteredLegs) {
    totalTransitMinutes += Math.max(
      0,
      Math.round((Date.parse(l.endTime) - Date.parse(l.startTime)) / 60000),
    );
    totalTransitKm += (l.distanceMeters ?? 0) / 1000;
  }

  return {
    windowDays: days,
    stayCount: filteredStays.length,
    bucketHours: Object.fromEntries(
      Object.entries(bucketMinutes).map(([k, v]) => [
        k,
        Number((v / 60).toFixed(2)),
      ]),
    ),
    doomscrollingHours: Number((doomscrollingMinutes / 60).toFixed(2)),
    totalTransitHours: Number((totalTransitMinutes / 60).toFixed(2)),
    totalTransitKm: Number(totalTransitKm.toFixed(1)),
    moodCounts: {
      energized: energizedCount,
      neutral: neutralCount,
      drained: drainedCount,
    },
  };
}

const TOOLS = [
  {
    name: 'liferoi_get_weekly_digest',
    description:
      'Get LifeROI time split across buckets (home, workClient, fitness, thirdPlaceSocial, errands), transit hours/km, mood counts, and tagged doomscrolling hours. Zero GPS coordinates are exposed.',
    inputSchema: {
      type: 'object',
      properties: {
        days: {
          type: 'number',
          description: 'Number of days to summarize (defaults to 7).',
        },
      },
    },
  },
  {
    name: 'liferoi_list_stays',
    description:
      'List recent coordinate-stripped LifeROI stays (place labels, buckets, activities, duration, mood). Raw GPS coordinates are never returned.',
    inputSchema: {
      type: 'object',
      properties: {
        limit: {
          type: 'number',
          description: 'Max number of stays to return (default 25).',
        },
        bucket: {
          type: 'string',
          description:
            'Optional filter: home, workClient, fitness, thirdPlaceSocial, errands, untagged.',
        },
      },
    },
  },
  {
    name: 'liferoi_ask_week',
    description:
      'Retrieve coordinate-stripped stays, transit legs, and weekly digest summary so Claude can answer natural-language questions about the user’s week without needing a Gemini API key.',
    inputSchema: {
      type: 'object',
      properties: {
        question: {
          type: 'string',
          description: 'The user’s question about their week or habits.',
        },
      },
      required: ['question'],
    },
  },
];

async function handleToolCall(
  name: string,
  args: Record<string, unknown>,
): Promise<unknown> {
  const { stays, legs } = await fetchStaysAndLegs();

  if (name === 'liferoi_get_weekly_digest') {
    const days = typeof args.days === 'number' && args.days > 0 ? args.days : 7;
    try {
      if (days === 7) {
        const res = await fetch(`${ANALYTICS_SERVICE_URL}/digest/weekly`, {
          signal: AbortSignal.timeout(2000),
        });
        if (res.ok) {
          return await res.json();
        }
      }
    } catch {
      // Fall back to local computation.
    }
    return computeDigestSummary(stays, legs, days);
  }

  if (name === 'liferoi_list_stays') {
    const limit =
      typeof args.limit === 'number' && args.limit > 0 ? args.limit : 25;
    const bucket = typeof args.bucket === 'string' ? args.bucket : undefined;
    const filtered = bucket
      ? stays.filter((s) => s.bucket === bucket)
      : stays;
    const stripped = stripCoordinates(
      filtered.slice(0, limit).map((s) => ({ ...s })),
      [],
    );
    return { count: stripped.stays.length, stays: stripped.stays };
  }

  if (name === 'liferoi_ask_week') {
    const question =
      typeof args.question === 'string' ? args.question : 'Summarize my week';
    const digest = computeDigestSummary(stays, legs, 7);
    const stripped = stripCoordinates(
      stays.slice(0, 50).map((s) => ({ ...s })),
      legs.slice(0, 50).map((l) => ({ ...l })),
    );
    return {
      question,
      privacy: 'All raw GPS coordinates and street addresses stripped.',
      weeklyDigest: digest,
      recentActivity: stripped,
    };
  }

  throw new Error(`Unknown tool: ${name}`);
}

function sendResponse(id: string | number | null | undefined, result: unknown) {
  if (id === undefined) return;
  process.stdout.write(
    `${JSON.stringify({ jsonrpc: '2.0', id, result })}\n`,
  );
}

function sendError(
  id: string | number | null | undefined,
  code: number,
  message: string,
) {
  if (id === undefined) return;
  process.stdout.write(
    `${JSON.stringify({ jsonrpc: '2.0', id, error: { code, message } })}\n`,
  );
}

const rl = readline.createInterface({
  input: process.stdin,
  crlfDelay: Infinity,
});

rl.on('line', async (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  let req: JsonRpcRequest;
  try {
    req = JSON.parse(trimmed) as JsonRpcRequest;
  } catch {
    sendError(null, -32700, 'Parse error');
    return;
  }

  try {
    if (req.method === 'initialize') {
      sendResponse(req.id, {
        protocolVersion: '2024-11-05',
        capabilities: { tools: {} },
        serverInfo: { name: 'liferoi', version: '1.0.0' },
      });
      return;
    }

    if (req.method === 'notifications/initialized') {
      return;
    }

    if (req.method === 'ping') {
      sendResponse(req.id, {});
      return;
    }

    if (req.method === 'tools/list') {
      sendResponse(req.id, { tools: TOOLS });
      return;
    }

    if (req.method === 'tools/call') {
      const params = req.params ?? {};
      const name = String(params.name ?? '');
      const args = (params.arguments as Record<string, unknown>) ?? {};
      const data = await handleToolCall(name, args);
      sendResponse(req.id, {
        content: [{ type: 'text', text: JSON.stringify(data, null, 2) }],
      });
      return;
    }

    sendError(req.id, -32601, `Method not found: ${req.method}`);
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    sendError(req.id, -32000, msg);
  }
});
