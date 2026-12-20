import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import rateLimit from 'express-rate-limit';
import { createProxyMiddleware } from 'http-proxy-middleware';
import {
  correlationIdMiddleware,
  errorHandler,
  requestLogger,
} from '@life-roi/shared';

export interface GatewayConfig {
  locationServiceUrl: string;
  analyticsServiceUrl: string;
  insightsServiceUrl: string;
  workflowsServiceUrl?: string;
  gatewayApiKey?: string;
}

async function checkServiceHealth(
  name: string,
  url: string,
): Promise<{ name: string; status: 'up' | 'down'; url: string }> {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2000);
    const resp = await fetch(`${url}/health`, { signal: controller.signal });
    clearTimeout(timer);
    return { name, status: resp.ok ? 'up' : 'down', url };
  } catch {
    return { name, status: 'down', url };
  }
}

export function createGatewayApp(config: GatewayConfig): express.Express {
  const app = express();

  app.use(cors());
  app.use(correlationIdMiddleware);
  app.use(requestLogger('api-gateway'));

  app.use(
    rateLimit({
      windowMs: 60 * 1000,
      max: 200,
      standardHeaders: true,
      legacyHeaders: false,
      message: { error: 'Too many requests, please try again later.' },
    }),
  );

  // Optional API key authentication when GATEWAY_API_KEY is configured
  app.use('/api', (req: Request, res: Response, next: NextFunction) => {
    if (!config.gatewayApiKey) {
      next();
      return;
    }
    const authHeader = req.header('authorization');
    const apiKeyHeader = req.header('x-api-key');
    const bearer = authHeader?.startsWith('Bearer ')
      ? authHeader.slice(7).trim()
      : undefined;
    const provided = apiKeyHeader ?? bearer;

    if (provided !== config.gatewayApiKey) {
      res.status(401).json({ error: 'Unauthorized: invalid gateway API key' });
      return;
    }
    next();
  });

  app.get('/health', async (_req: Request, res: Response) => {
    const checks = [
      checkServiceHealth('location-service', config.locationServiceUrl),
      checkServiceHealth('analytics-service', config.analyticsServiceUrl),
      checkServiceHealth('insights-service', config.insightsServiceUrl),
    ];
    if (config.workflowsServiceUrl) {
      checks.push(
        checkServiceHealth('workflows-service', config.workflowsServiceUrl),
      );
    }
    const downstream = await Promise.all(checks);
    const allUp = downstream.every((d) => d.status === 'up');
    res.status(allUp ? 200 : 207).json({
      service: 'api-gateway',
      status: allUp ? 'healthy' : 'degraded',
      timestamp: new Date().toISOString(),
      downstream,
    });
  });

  app.use(
    '/api/v1/location',
    createProxyMiddleware({
      target: config.locationServiceUrl,
      changeOrigin: true,
      pathRewrite: { '^/api/v1/location': '' },
    }),
  );

  app.use(
    '/api/v1/analytics',
    createProxyMiddleware({
      target: config.analyticsServiceUrl,
      changeOrigin: true,
      pathRewrite: { '^/api/v1/analytics': '' },
    }),
  );

  app.use(
    '/api/v1/insights',
    createProxyMiddleware({
      target: config.insightsServiceUrl,
      changeOrigin: true,
      pathRewrite: { '^/api/v1/insights': '' },
    }),
  );

  if (config.workflowsServiceUrl) {
    app.use(
      '/api/v1/workflows',
      createProxyMiddleware({
        target: config.workflowsServiceUrl,
        changeOrigin: true,
        pathRewrite: { '^/api/v1/workflows': '' },
      }),
    );
  }

  app.use(errorHandler('api-gateway'));
  return app;
}
