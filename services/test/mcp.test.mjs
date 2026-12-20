import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import test from 'node:test';

test('LifeROI MCP server lists tools and strips coordinates', async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liferoi-mcp-'));
  const dataFile = path.join(tmpDir, 'store.json');
  const now = new Date();
  const start = new Date(now.getTime() - 60 * 60 * 1000).toISOString();
  const end = now.toISOString();

  fs.writeFileSync(
    dataFile,
    JSON.stringify({
      stays: [
        {
          id: 's1',
          placeLabel: 'Third Wave Coffee',
          calendarTitle: 'Reading / Analog',
          bucket: 'thirdPlaceSocial',
          latitude: 12.9716,
          longitude: 77.5946,
          address: '123 Secret St',
          startTime: start,
          endTime: end,
          mood: 'energized',
        },
      ],
      legs: [],
    }),
  );

  const serverPath = path.resolve(
    path.dirname(new URL(import.meta.url).pathname),
    '../mcp-server/dist/index.js',
  );

  const child = spawn(process.execPath, [serverPath], {
    env: {
      ...process.env,
      LIFEROI_DATA_FILE: dataFile,
      LOCATION_SERVICE_URL: 'http://127.0.0.1:59999',
      ANALYTICS_SERVICE_URL: 'http://127.0.0.1:59998',
    },
    stdio: ['pipe', 'pipe', 'inherit'],
  });

  const rl = readline.createInterface({ input: child.stdout });
  const pending = new Map();
  rl.on('line', (line) => {
    const msg = JSON.parse(line);
    if (pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
    }
  });

  const rpc = (id, method, params = {}) =>
    new Promise((resolve) => {
      pending.set(id, resolve);
      child.stdin.write(
        `${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`,
      );
    });

  try {
    const init = await rpc(1, 'initialize', {});
    assert.equal(init.result.serverInfo.name, 'liferoi');

    const tools = await rpc(2, 'tools/list', {});
    const names = tools.result.tools.map((t) => t.name);
    assert.deepEqual(names, [
      'liferoi_get_weekly_digest',
      'liferoi_list_stays',
      'liferoi_ask_week',
    ]);

    const ask = await rpc(3, 'tools/call', {
      name: 'liferoi_ask_week',
      arguments: { question: 'Where did I go?' },
    });
    const text = ask.result.content[0].text;
    assert.ok(text.includes('Third Wave Coffee'));
    assert.ok(!text.includes('12.9716'));
    assert.ok(!text.includes('77.5946'));
    assert.ok(!text.includes('123 Secret St'));
  } finally {
    child.kill();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
