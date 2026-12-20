import express, { NextFunction, Request, Response } from 'express';
import {
  correlationIdMiddleware,
  errorHandler,
  HttpError,
  requestLogger,
  StayPoint,
  TransitLeg,
} from '@life-roi/shared';
import { computeWeeklyDigest } from './digest.js';

export interface AnalyticsConfig {
  locationServiceUrl: string;
}

async function fetchLocationRange(
  locationServiceUrl: string,
  fromIso: string,
  toIso: string,
  correlationId?: string,
): Promise<{ stays: StayPoint[]; legs: TransitLeg[] }> {
  const qs = new URLSearchParams({ from: fromIso, to: toIso }).toString();
  const headers: Record<string, string> = {};
  if (correlationId) headers['x-correlation-id'] = correlationId;

  const [staysResp, legsResp] = await Promise.all([
    fetch(`${locationServiceUrl}/stays?${qs}`, { headers }),
    fetch(`${locationServiceUrl}/legs?${qs}`, { headers }),
  ]);

  if (!staysResp.ok || !legsResp.ok) {
    throw new HttpError(
      502,
      'Failed to fetch activity data from location-service',
    );
  }

  const staysJson = (await staysResp.json()) as { stays: StayPoint[] };
  const legsJson = (await legsResp.json()) as { legs: TransitLeg[] };
  return {
    stays: staysJson.stays ?? [],
    legs: legsJson.legs ?? [],
  };
}

export function createAnalyticsApp(config: AnalyticsConfig): express.Express {
  const app = express();
  app.use(express.json({ limit: '5mb' }));
  app.use(correlationIdMiddleware);
  app.use(requestLogger('analytics-service'));

  app.get('/health', (_req: Request, res: Response) => {
    res.json({
      service: 'analytics-service',
      status: 'healthy',
      timestamp: new Date().toISOString(),
    });
  });

  app.get(
    '/digest/weekly',
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const now = new Date();
        const defaultStart = new Date(
          now.getTime() - 7 * 24 * 60 * 60 * 1000,
        ).toISOString();
        const weekStart =
          typeof req.query.from === 'string' ? req.query.from : defaultStart;
        const weekEnd =
          typeof req.query.to === 'string' ? req.query.to : now.toISOString();

        const { stays, legs } = await fetchLocationRange(
          config.locationServiceUrl,
          weekStart,
          weekEnd,
          req.header('x-correlation-id'),
        );

        const digest = computeWeeklyDigest({
          weekStart,
          weekEnd,
          stays,
          legs,
        });
        res.json({ digest });
      } catch (err) {
        next(err);
      }
    },
  );

  app.post('/digest/weekly', (req: Request, res: Response) => {
    const { weekStart, weekEnd, stays, legs } = req.body as {
      weekStart?: string;
      weekEnd?: string;
      stays?: StayPoint[];
      legs?: TransitLeg[];
    };
    const now = new Date();
    const resolvedEnd = weekEnd ?? now.toISOString();
    const resolvedStart =
      weekStart ??
      new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000).toISOString();

    const digest = computeWeeklyDigest({
      weekStart: resolvedStart,
      weekEnd: resolvedEnd,
      stays: stays ?? [],
      legs: legs ?? [],
    });
    res.json({ digest });
  });

  app.get(
    '/summary/buckets',
    async (req: Request, res: Response, next: NextFunction) => {
      try {
        const now = new Date();
        const defaultStart = new Date(
          now.getTime() - 7 * 24 * 60 * 60 * 1000,
        ).toISOString();
        const from =
          typeof req.query.from === 'string' ? req.query.from : defaultStart;
        const to =
          typeof req.query.to === 'string' ? req.query.to : now.toISOString();

        const { stays, legs } = await fetchLocationRange(
          config.locationServiceUrl,
          from,
          to,
          req.header('x-correlation-id'),
        );

        const digest = computeWeeklyDigest({
          weekStart: from,
          weekEnd: to,
          stays,
          legs,
        });
        res.json({
          weekStart: digest.weekStart,
          weekEnd: digest.weekEnd,
          bucketDurationsMinutes: digest.bucketDurationsMinutes,
          totalTrackedStayMinutes: digest.totalTrackedStayMinutes,
        });
      } catch (err) {
        next(err);
      }
    },
  );

  app.use(errorHandler('analytics-service'));
  return app;
}
