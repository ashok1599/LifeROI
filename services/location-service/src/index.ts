import { createLocationApp } from './app.js';
import { LocationStore } from './store.js';

const PORT = Number(process.env.PORT ?? 3001);
const DATA_DIR = process.env.DATA_DIR ?? './data';

const store = new LocationStore(DATA_DIR);
const app = createLocationApp(store);

app.listen(PORT, () => {
  console.log(`location-service listening on port ${PORT}`);
});
