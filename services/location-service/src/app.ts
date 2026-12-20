import express, { Request, Response } from 'express';
import {
  correlationIdMiddleware,
  errorHandler,
  HttpError,
  KnownPlace,
  LifeBucket,
  MoodRating,
  requestLogger,
  StayPoint,
  TransitLeg,
} from '@life-roi/shared';
import { LocationStore } from './store.js';

export function createLocationApp(store: LocationStore): express.Express {
  const app = express();
  app.use(express.json({ limit: '5mb' }));
  app.use(correlationIdMiddleware);
  app.use(requestLogger('location-service'));

  app.get('/health', (_req: Request, res: Response) => {
    res.json({
      service: 'location-service',
      status: 'healthy',
      timestamp: new Date().toISOString(),
    });
  });

  app.get('/stays', (req: Request, res: Response) => {
    const from =
      typeof req.query.from === 'string' ? req.query.from : undefined;
    const to = typeof req.query.to === 'string' ? req.query.to : undefined;
    res.json({ stays: store.getStays(from, to) });
  });

  app.post('/stays', (req: Request, res: Response) => {
    const body = req.body as StayPoint | { stays?: StayPoint[] };
    const items = Array.isArray((body as { stays?: StayPoint[] }).stays)
      ? (body as { stays: StayPoint[] }).stays
      : [body as StayPoint];

    if (!items.length || !items[0]?.id) {
      throw new HttpError(400, 'Expected stay point or { stays: [...] }');
    }
    const saved = store.upsertStays(items);
    res.status(201).json({ stays: saved });
  });

  app.patch('/stays/:id/tag', (req: Request, res: Response) => {
    const { placeLabel, bucket, knownPlaceId } = req.body as {
      placeLabel?: string;
      bucket?: LifeBucket;
      knownPlaceId?: string;
    };
    if (!placeLabel || !bucket) {
      throw new HttpError(400, 'placeLabel and bucket are required');
    }
    const stayId = Array.isArray(req.params.id)
      ? req.params.id[0]
      : req.params.id;
    const updated = store.tagStay(
      stayId,
      placeLabel,
      bucket,
      knownPlaceId,
    );
    if (!updated) {
      throw new HttpError(404, `StayPoint ${stayId} not found`);
    }
    res.json({ stay: updated });
  });

  app.patch('/stays/:id/mood', (req: Request, res: Response) => {
    const { mood, moodNote } = req.body as {
      mood?: MoodRating;
      moodNote?: string | null;
    };
    if (!mood) {
      throw new HttpError(400, 'mood is required');
    }
    const stayId = Array.isArray(req.params.id)
      ? req.params.id[0]
      : req.params.id;
    const updated = store.updateStayMood(stayId, mood, moodNote);
    if (!updated) {
      throw new HttpError(404, `StayPoint ${stayId} not found`);
    }
    res.json({ stay: updated });
  });

  app.patch('/stays/:id/activity', (req: Request, res: Response) => {
    const { activityLabel, bucket } = req.body as {
      activityLabel?: string | null;
      bucket?: LifeBucket;
    };
    if (activityLabel === undefined) {
      throw new HttpError(400, 'activityLabel is required');
    }
    const stayId = Array.isArray(req.params.id)
      ? req.params.id[0]
      : req.params.id;
    const updated = store.updateStayActivity(stayId, activityLabel, bucket);
    if (!updated) {
      throw new HttpError(404, `StayPoint ${stayId} not found`);
    }
    res.json({ stay: updated });
  });

  app.get('/legs', (req: Request, res: Response) => {
    const from =
      typeof req.query.from === 'string' ? req.query.from : undefined;
    const to = typeof req.query.to === 'string' ? req.query.to : undefined;
    res.json({ legs: store.getLegs(from, to) });
  });

  app.post('/legs', (req: Request, res: Response) => {
    const body = req.body as TransitLeg | { legs?: TransitLeg[] };
    const items = Array.isArray((body as { legs?: TransitLeg[] }).legs)
      ? (body as { legs: TransitLeg[] }).legs
      : [body as TransitLeg];
    if (!items.length || !items[0]?.id) {
      throw new HttpError(400, 'Expected transit leg or { legs: [...] }');
    }
    const saved = store.upsertLegs(items);
    res.status(201).json({ legs: saved });
  });

  app.get('/places', (_req: Request, res: Response) => {
    res.json({ places: store.getPlaces() });
  });

  app.post('/places', (req: Request, res: Response) => {
    const body = req.body as KnownPlace | { places?: KnownPlace[] };
    const items = Array.isArray((body as { places?: KnownPlace[] }).places)
      ? (body as { places: KnownPlace[] }).places
      : [body as KnownPlace];
    if (!items.length || !items[0]?.id) {
      throw new HttpError(400, 'Expected known place or { places: [...] }');
    }
    const saved = store.upsertPlaces(items);
    res.status(201).json({ places: saved });
  });

  app.post('/sync', (req: Request, res: Response) => {
    const body = req.body as {
      stays?: StayPoint[];
      legs?: TransitLeg[];
      places?: KnownPlace[];
    };
    const counts = store.syncAll(body ?? {});
    res.json({ status: 'synced', ...counts });
  });

  app.delete('/demo', (_req: Request, res: Response) => {
    const removed = store.clearDemoData();
    res.json({ status: 'demo_cleared', ...removed });
  });

  app.delete('/data', (_req: Request, _res: Response) => {
    throw new HttpError(
      403,
      'Only demo data deletion is allowed. Use DELETE /demo.',
    );
  });

  app.use(errorHandler('location-service'));
  return app;
}
