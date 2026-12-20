import { createGatewayApp } from './app.js';

const PORT = Number(process.env.PORT ?? 8080);

const app = createGatewayApp({
  locationServiceUrl:
    process.env.LOCATION_SERVICE_URL ?? 'http://localhost:3001',
  analyticsServiceUrl:
    process.env.ANALYTICS_SERVICE_URL ?? 'http://localhost:3002',
  insightsServiceUrl:
    process.env.INSIGHTS_SERVICE_URL ?? 'http://localhost:3003',
  workflowsServiceUrl:
    process.env.WORKFLOWS_SERVICE_URL ?? 'http://localhost:3004',
  gatewayApiKey: process.env.GATEWAY_API_KEY?.trim() || undefined,
});

app.listen(PORT, () => {
  console.log(`api-gateway listening on port ${PORT}`);
});
