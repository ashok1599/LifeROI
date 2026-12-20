import { createWorkflowsApp } from './app.js';
import { WorkflowsStore } from './store.js';

const PORT = Number(process.env.PORT ?? 3004);
const DATA_DIR = process.env.DATA_DIR ?? './data';

const store = new WorkflowsStore(DATA_DIR);
const app = createWorkflowsApp(store);

app.listen(PORT, () => {
  console.log(`workflows-service listening on port ${PORT}`);
});
