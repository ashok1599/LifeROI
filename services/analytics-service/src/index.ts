import { createAnalyticsApp } from './app.js';

const PORT = Number(process.env.PORT ?? 3002);
const LOCATION_SERVICE_URL =
  process.env.LOCATION_SERVICE_URL ?? 'http://localhost:3001';

const app = createAnalyticsApp({ locationServiceUrl: LOCATION_SERVICE_URL });

app.listen(PORT, () => {
  console.log(`analytics-service listening on port ${PORT}`);
});
