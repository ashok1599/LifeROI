import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';

import { createGatewayApp } from '../api-gateway/dist/app.js';
import { createAnalyticsApp } from '../analytics-service/dist/app.js';
import { createInsightsApp } from '../insights-service/dist/app.js';
import { createLocationApp } from '../location-service/dist/app.js';
import { LocationStore } from '../location-service/dist/store.js';
import { createWorkflowsApp } from '../workflows-service/dist/app.js';
import { WorkflowsStore } from '../workflows-service/dist/store.js';

function startServer(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, url: `http://127.0.0.1:${addr.port}` });
    });
  });
}

describe('LifeROI Microservices Integration', () => {
  let tmpDir;
  let locationSrv;
  let analyticsSrv;
  let insightsSrv;
  let workflowsSrv;
  let gatewaySrv;
  let capturedGeminiPayload = null;

  before(async () => {
    tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liferoi-test-'));
    const store = new LocationStore(tmpDir);
    const workflowsStore = new WorkflowsStore(tmpDir);

    locationSrv = await startServer(createLocationApp(store));
    analyticsSrv = await startServer(
      createAnalyticsApp({ locationServiceUrl: locationSrv.url }),
    );
    insightsSrv = await startServer(
      createInsightsApp({
        locationServiceUrl: locationSrv.url,
        geminiClient: {
          async ask({ question, payload }) {
            capturedGeminiPayload = payload;
            return `Mocked answer for "${question}" (${payload.stays.length} stays, ${payload.transit_legs.length} legs)`;
          },
        },
      }),
    );
    workflowsSrv = await startServer(createWorkflowsApp(workflowsStore));
    gatewaySrv = await startServer(
      createGatewayApp({
        locationServiceUrl: locationSrv.url,
        analyticsServiceUrl: analyticsSrv.url,
        insightsServiceUrl: insightsSrv.url,
        workflowsServiceUrl: workflowsSrv.url,
        gatewayApiKey: 'test-secret',
      }),
    );
  });

  after(async () => {
    await Promise.all([
      new Promise((r) => gatewaySrv.server.close(r)),
      new Promise((r) => workflowsSrv.server.close(r)),
      new Promise((r) => insightsSrv.server.close(r)),
      new Promise((r) => analyticsSrv.server.close(r)),
      new Promise((r) => locationSrv.server.close(r)),
    ]);
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it('reports aggregated healthy status on /health', async () => {
    const resp = await fetch(`${gatewaySrv.url}/health`);
    assert.equal(resp.status, 200);
    const body = await resp.json();
    assert.equal(body.status, 'healthy');
    assert.equal(body.downstream.length, 4);
    assert.ok(body.downstream.every((d) => d.status === 'up'));
  });

  it('enforces gateway API key on /api/* routes', async () => {
    const unauth = await fetch(`${gatewaySrv.url}/api/v1/location/stays`);
    assert.equal(unauth.status, 401);

    const auth = await fetch(`${gatewaySrv.url}/api/v1/location/stays`, {
      headers: { 'X-API-Key': 'test-secret' },
    });
    assert.equal(auth.status, 200);
  });

  it('syncs data, auto-tags untagged stays, and computes weekly digest', async () => {
    const now = new Date();
    const t1 = new Date(now.getTime() - 4 * 3600 * 1000).toISOString();
    const t2 = new Date(now.getTime() - 2 * 3600 * 1000).toISOString();
    const t3 = new Date(now.getTime() - 1 * 3600 * 1000).toISOString();
    const t4 = now.toISOString();

    const syncResp = await fetch(`${gatewaySrv.url}/api/v1/location/sync`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-API-Key': 'test-secret',
      },
      body: JSON.stringify({
        places: [
          {
            id: 'place-gym',
            name: 'Equinox Gym',
            bucket: 'fitness',
            latitude: 37.7749,
            longitude: -122.4194,
            radiusMeters: 60,
            visitCount: 3,
            createdAt: t1,
          },
        ],
        stays: [
          {
            id: 'stay-1',
            placeLabel: 'Unknown Spot',
            bucket: 'untagged',
            latitude: 37.77495,
            longitude: -122.41942,
            address: '123 Secret St',
            startTime: t1,
            endTime: t2,
            mood: 'energized',
          },
          {
            id: 'stay-2',
            placeLabel: 'Client Office',
            bucket: 'workClient',
            latitude: 37.789,
            longitude: -122.401,
            startTime: t3,
            endTime: t4,
            mood: 'drained',
          },
        ],
        legs: [
          {
            id: 'leg-1',
            fromLabel: 'Equinox Gym',
            toLabel: 'Client Office',
            startTime: t2,
            endTime: t3,
            distanceMeters: 2500,
            avgSpeedMps: 4.5,
            mode: 'cycling',
          },
        ],
      }),
    });
    assert.equal(syncResp.status, 200);

    // Verify stay-1 was auto-tagged to Equinox Gym (fitness)
    const staysResp = await fetch(`${gatewaySrv.url}/api/v1/location/stays`, {
      headers: { 'X-API-Key': 'test-secret' },
    });
    const staysJson = await staysResp.json();
    const stay1 = staysJson.stays.find((s) => s.id === 'stay-1');
    assert.equal(stay1.placeLabel, 'Equinox Gym');
    assert.equal(stay1.bucket, 'fitness');

    // Verify Analytics Weekly Digest
    const digestResp = await fetch(
      `${gatewaySrv.url}/api/v1/analytics/digest/weekly`,
      { headers: { 'X-API-Key': 'test-secret' } },
    );
    assert.equal(digestResp.status, 200);
    const { digest } = await digestResp.json();
    assert.equal(digest.bucketDurationsMinutes.fitness, 120);
    assert.equal(digest.bucketDurationsMinutes.workClient, 60);
    assert.equal(digest.totalTransitKm, 2.5);
    assert.equal(digest.energizedCount, 1);
    assert.equal(digest.drainedCount, 1);
    assert.equal(digest.topEnergizingPlaces[0].placeLabel, 'Equinox Gym');
    assert.equal(digest.topDrainingPlaces[0].placeLabel, 'Client Office');
  });

  it('strips all coordinates before sending activity to AI Insights', async () => {
    const askResp = await fetch(`${gatewaySrv.url}/api/v1/insights/ask`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-API-Key': 'test-secret',
        'X-Gemini-Api-Key': 'dummy-gemini-key',
      },
      body: JSON.stringify({
        question: 'What energized me most?',
      }),
    });
    assert.equal(askResp.status, 200);
    const body = await askResp.json();
    assert.equal(body.coordinateStripped, true);
    assert.ok(body.answer.includes('What energized me most?'));

    // Ensure no latitude/longitude/address leaked into Gemini payload
    const serialized = JSON.stringify(capturedGeminiPayload);
    assert.ok(!serialized.includes('latitude'));
    assert.ok(!serialized.includes('longitude'));
    assert.ok(!serialized.includes('37.7749'));
    assert.ok(!serialized.includes('123 Secret St'));
  });

  it('allows only demo data deletion and preserves real stays', async () => {
    const nowIso = new Date().toISOString();
    await fetch(`${gatewaySrv.url}/api/v1/location/stays`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-API-Key': 'test-secret',
      },
      body: JSON.stringify({
        id: 'demo-stay-1',
        placeLabel: 'Demo Spot',
        bucket: 'errands',
        latitude: 12.97,
        longitude: 77.59,
        startTime: nowIso,
        endTime: nowIso,
      }),
    });

    const forbidden = await fetch(`${gatewaySrv.url}/api/v1/location/data`, {
      method: 'DELETE',
      headers: { 'X-API-Key': 'test-secret' },
    });
    assert.equal(forbidden.status, 403);

    const demoDel = await fetch(`${gatewaySrv.url}/api/v1/location/demo`, {
      method: 'DELETE',
      headers: { 'X-API-Key': 'test-secret' },
    });
    assert.equal(demoDel.status, 200);
    const delBody = await demoDel.json();
    assert.equal(delBody.removedStays, 1);

    const staysResp = await fetch(`${gatewaySrv.url}/api/v1/location/stays`, {
      headers: { 'X-API-Key': 'test-secret' },
    });
    const staysJson = await staysResp.json();
    assert.ok(!staysJson.stays.some((s) => s.id === 'demo-stay-1'));
    assert.ok(staysJson.stays.some((s) => s.id === 'stay-1'));
  });

  it('supports time workflows (reclaims, if-then rules, duo partner)', async () => {
    const reclaimResp = await fetch(
      `${gatewaySrv.url}/api/v1/workflows/reclaims`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': 'test-secret',
        },
        body: JSON.stringify({
          title: '15-Min Walk',
          durationMinutes: 15,
          bucketName: 'fitness',
        }),
      },
    );
    assert.equal(reclaimResp.status, 201);
    const reclaimJson = await reclaimResp.json();
    assert.equal(reclaimJson.weeklyStats.totalMinutes, 15);
    assert.equal(reclaimJson.weeklyStats.swapCount, 1);

    const ruleResp = await fetch(
      `${gatewaySrv.url}/api/v1/workflows/rules/if-then`,
      {
        method: 'PUT',
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': 'test-secret',
        },
        body: JSON.stringify({
          enabled: true,
          bucket: 'home',
          minMinutes: 60,
          afterHour: 20,
          suggestion: 'Read 10 pages',
        }),
      },
    );
    assert.equal(ruleResp.status, 200);
    const ruleJson = await ruleResp.json();
    assert.equal(ruleJson.rule.enabled, true);
    assert.equal(ruleJson.rule.suggestion, 'Read 10 pages');

    const duoResp = await fetch(`${gatewaySrv.url}/api/v1/workflows/duo`, {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json',
        'X-API-Key': 'test-secret',
      },
      body: JSON.stringify({
        n: 'Maya',
        l: 3,
        lt: 'Focused',
        s: 5,
        r: 90,
        u: new Date().toISOString(),
      }),
    });
    assert.equal(duoResp.status, 200);
    const duoJson = await duoResp.json();
    assert.equal(duoJson.partner.n, 'Maya');
  });
});
