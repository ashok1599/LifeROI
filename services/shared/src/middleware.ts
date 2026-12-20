import crypto from 'node:crypto';
import type { NextFunction, Request, Response } from 'express';

export class HttpError extends Error {
  constructor(
    public readonly statusCode: number,
    message: string,
  ) {
    super(message);
    this.name = 'HttpError';
  }
}

export function correlationIdMiddleware(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  const existing = req.header('x-correlation-id');
  const id = existing && existing.trim() ? existing.trim() : crypto.randomUUID();
  req.headers['x-correlation-id'] = id;
  res.setHeader('x-correlation-id', id);
  next();
}

export function requestLogger(serviceName: string) {
  return (req: Request, res: Response, next: NextFunction): void => {
    const start = Date.now();
    res.on('finish', () => {
      const durationMs = Date.now() - start;
      const cid = req.header('x-correlation-id') ?? '-';
      console.log(
        JSON.stringify({
          service: serviceName,
          method: req.method,
          path: req.originalUrl,
          status: res.statusCode,
          durationMs,
          correlationId: cid,
          timestamp: new Date().toISOString(),
        }),
      );
    });
    next();
  };
}

export function errorHandler(serviceName: string) {
  return (
    err: unknown,
    req: Request,
    res: Response,
    _next: NextFunction,
  ): void => {
    const status = err instanceof HttpError ? err.statusCode : 500;
    const message = err instanceof Error ? err.message : 'Internal server error';
    const cid = req.header('x-correlation-id') ?? '-';
    console.error(
      JSON.stringify({
        service: serviceName,
        error: message,
        status,
        path: req.originalUrl,
        correlationId: cid,
      }),
    );
    res.status(status).json({
      error: message,
      service: serviceName,
      correlationId: cid,
    });
  };
}
