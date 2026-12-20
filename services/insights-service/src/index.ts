import { createInsightsApp } from './app.js';

const PORT = Number(process.env.PORT ?? 3003);
const LOCATION_SERVICE_URL =
  process.env.LOCATION_SERVICE_URL ?? 'http://localhost:3001';

const app = createInsightsApp({
  locationServiceUrl: LOCATION_SERVICE_URL,
  defaultGeminiApiKey: process.env.GEMINI_API_KEY?.trim() || undefined,
});

app.listen(PORT, () => {
  console.log(`insights-service listening on port ${PORT}`);
});
