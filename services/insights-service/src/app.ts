import express, { NextFunction, Request, Response } from 'express';
import {
  correlationIdMiddleware,
  errorHandler,
  HttpError,
  requestLogger,
  stripCoordinates,
} from '@life-roi/shared';
import { GeminiClient, RestGeminiClient } from './gemini.js';

export interface InsightsConfig {
  locationServiceUrl: string;
  defaultGeminiApiKey?: string;
  geminiClient?: GeminiClient;
}

export function createInsightsApp(config: InsightsConfig): express.Express {
  const app = express();
  const gemini = config.geminiClient ?? new RestGeminiClient();

  app.use(express.json({ limit: '5mb' }));
  app.use(correlationIdMiddleware);
  app.use(requestLogger('insights-service'));

  app.get('/health', (_req: Request, res: Response) => {
    res.json({
      service: 'insights-service',
      status: 'healthy',
      timestamp: new Date().toISOString(),
    });
  });

  app.post('/ask', async (req: Request, res: Response, next: NextFunction) => {
    try {
      const { question, stays, legs, from, to } = req.body as {
        question?: string;
        stays?: Array<Record<string, unknown>>;
        legs?: Array<Record<string, unknown>>;
        from?: string;
        to?: string;
      };

      if (!question || !question.trim()) {
        throw new HttpError(400, 'question is required');
      }

      const apiKey =
        req.header('x-gemini-api-key')?.trim() || config.defaultGeminiApiKey;
      if (!apiKey) {
        throw new HttpError(
          400,
          'Gemini API key not provided (set X-Gemini-Api-Key header or GEMINI_API_KEY env)',
        );
      }

      let rawStays = stays;
      let rawLegs = legs;

      if (!rawStays || !rawLegs) {
        const qs = new URLSearchParams();
        if (from) qs.set('from', from);
        if (to) qs.set('to', to);
        const query = qs.toString() ? `?${qs.toString()}` : '';
        const headers: Record<string, string> = {};
        const cid = req.header('x-correlation-id');
        if (cid) headers['x-correlation-id'] = cid;

        const [staysResp, legsResp] = await Promise.all([
          fetch(`${config.locationServiceUrl}/stays${query}`, { headers }),
          fetch(`${config.locationServiceUrl}/legs${query}`, { headers }),
        ]);

        if (!staysResp.ok || !legsResp.ok) {
          throw new HttpError(
            502,
            'Failed to fetch activity data from location-service',
          );
        }
        const sJson = (await staysResp.json()) as {
          stays: Array<Record<string, unknown>>;
        };
        const lJson = (await legsResp.json()) as {
          legs: Array<Record<string, unknown>>;
        };
        rawStays = sJson.stays ?? [];
        rawLegs = lJson.legs ?? [];
      }

      // Defense-in-depth: strip any lat/lng/address fields before calling Gemini
      const payload = stripCoordinates(rawStays, rawLegs);
      const answer = await gemini.ask({
        question: question.trim(),
        payload,
        apiKey,
      });

      res.json({
        answer,
        coordinateStripped: true,
        staysCount: payload.stays.length,
        legsCount: payload.transit_legs.length,
      });
    } catch (err) {
      next(err);
    }
  });

  app.use(errorHandler('insights-service'));
  return app;
}
