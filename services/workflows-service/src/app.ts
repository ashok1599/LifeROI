import express, { Request, Response } from 'express';
import {
  correlationIdMiddleware,
  errorHandler,
  HttpError,
  requestLogger,
} from '@life-roi/shared';
import { DuoPartner, IfThenRule, ReclaimEntry, WorkflowsStore } from './store.js';

export function createWorkflowsApp(store: WorkflowsStore): express.Express {
  const app = express();
  app.use(express.json({ limit: '1mb' }));
  app.use(correlationIdMiddleware);
  app.use(requestLogger('workflows-service'));

  app.get('/health', (_req: Request, res: Response) => {
    res.json({
      service: 'workflows-service',
      status: 'healthy',
      timestamp: new Date().toISOString(),
    });
  });

  app.get('/reclaims', (_req: Request, res: Response) => {
    res.json({
      entries: store.getReclaims(),
      weeklyStats: store.getWeeklyReclaimStats(),
    });
  });

  app.post('/reclaims', (req: Request, res: Response) => {
    const body = req.body as Partial<ReclaimEntry>;
    if (!body.title || typeof body.durationMinutes !== 'number') {
      throw new HttpError(400, 'title and durationMinutes are required');
    }
    const entry: ReclaimEntry = {
      id: body.id,
      title: body.title.trim(),
      durationMinutes: body.durationMinutes,
      bucketName: body.bucketName ?? 'untagged',
      timestamp: body.timestamp ?? new Date().toISOString(),
    };
    const entries = store.addReclaim(entry);
    res.status(201).json({
      entry,
      entries,
      weeklyStats: store.getWeeklyReclaimStats(),
    });
  });

  app.get('/rules/if-then', (_req: Request, res: Response) => {
    res.json({ rule: store.getIfThenRule() });
  });

  app.put('/rules/if-then', (req: Request, res: Response) => {
    const body = req.body as Partial<IfThenRule>;
    if (
      typeof body.enabled !== 'boolean' ||
      !body.bucket ||
      typeof body.minMinutes !== 'number' ||
      typeof body.afterHour !== 'number' ||
      !body.suggestion
    ) {
      throw new HttpError(
        400,
        'enabled, bucket, minMinutes, afterHour, and suggestion are required',
      );
    }
    const rule = store.setIfThenRule({
      enabled: body.enabled,
      bucket: body.bucket,
      minMinutes: body.minMinutes,
      afterHour: body.afterHour,
      suggestion: body.suggestion,
    });
    res.json({ rule });
  });

  app.get('/duo', (_req: Request, res: Response) => {
    res.json({ partner: store.getDuoPartner() });
  });

  app.put('/duo', (req: Request, res: Response) => {
    const body = req.body as Partial<DuoPartner>;
    if (!body.n || typeof body.l !== 'number') {
      throw new HttpError(400, 'Valid DuoPartner payload required');
    }
    const partner = store.setDuoPartner({
      n: body.n,
      l: body.l,
      lt: body.lt ?? 'Observer',
      s: body.s ?? 0,
      r: body.r ?? 0,
      u: body.u ?? new Date().toISOString(),
    });
    res.json({ partner });
  });

  app.delete('/duo', (_req: Request, res: Response) => {
    store.clearDuoPartner();
    res.json({ status: 'cleared' });
  });

  app.use(errorHandler('workflows-service'));
  return app;
}
