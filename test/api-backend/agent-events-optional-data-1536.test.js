/**
 * #1536 (audit pass 1, item 4): the agent-events handler dereferences the
 * optional `event_data` field. The schema marks it `.optional()`, so a
 * well-formed request with the field absent used to throw inside the handler
 * and end up as a 500. After the fix the handler accepts both shapes.
 *
 * The webhook signature, schema validation and DB calls are all real — only
 * the pool and dashboard WS are mocked, exactly the way
 * `agent-events-raw-hmac-895.test.js` does it.
 */
import {
  describe,
  it,
  expect,
  beforeAll,
  beforeEach,
  afterAll,
  jest,
} from '@jest/globals';
import crypto from 'crypto';

const SECRET = 'test-openclaw-webhook-secret';

const mockQuery = jest.fn();

jest.unstable_mockModule(
  '../../services/api-backend/database/db-pool.js',
  () => ({
    getPool: () => ({ query: mockQuery }),
    default: { getPool: () => ({ query: mockQuery }) },
  }),
);

jest.unstable_mockModule(
  '../../services/api-backend/websocket/dashboard-ws.js',
  () => ({
    default: { broadcast: jest.fn() },
  }),
);

const { default: express } = await import('express');
const { default: request } = await import('supertest');
const { setupMiddlewarePipeline } = await import(
  '../../services/api-backend/middleware/pipeline.js'
);
const { default: agentEventsRoutes } = await import(
  '../../services/api-backend/routes/agent-events.js'
);

function sign(raw, secret = SECRET) {
  return crypto.createHmac('sha256', secret).update(raw).digest('hex');
}

function buildApp() {
  const app = express();
  setupMiddlewarePipeline(app);
  app.use('/api/agent/events', agentEventsRoutes);
  return app;
}

function restoreEnv(name, saved) {
  if (saved === undefined) {
    delete process.env[name];
  } else {
    process.env[name] = saved;
  }
}

describe('agent-events handler tolerates optional event_data (#1536 item 4)', () => {
  let app;
  let savedOpenClawSecret;
  let savedAgentSecret;

  beforeAll(() => {
    savedOpenClawSecret = process.env.OPENCLAW_WEBHOOK_SECRET;
    savedAgentSecret = process.env.AGENT_WEBHOOK_SECRET;
    app = buildApp();
  });

  afterAll(() => {
    restoreEnv('OPENCLAW_WEBHOOK_SECRET', savedOpenClawSecret);
    restoreEnv('AGENT_WEBHOOK_SECRET', savedAgentSecret);
  });

  beforeEach(() => {
    delete process.env.AGENT_WEBHOOK_SECRET;
    process.env.OPENCLAW_WEBHOOK_SECRET = SECRET;
    mockQuery.mockReset();
    mockQuery.mockImplementation(async (sql, params) => {
      if (/SELECT \* FROM agents/.test(sql)) {
        // Force the create-agent branch so the deref actually fires.
        return { rows: [] };
      }
      if (/INSERT INTO agents/.test(sql)) {
        // Echo back the inserted row with the values the handler passed.
        const p = params || [];
        return {
          rows: [
            {
              id: 42,
              agent_id: p[1],
              name: p[0],
              type: p[2],
              user_id: null,
            },
          ],
        };
      }
      return { rows: [] };
    });
  });

  it('accepts an event whose body omits event_data (the new-agent branch)', async () => {
    const raw = JSON.stringify({
      agent_id: 'agent-fresh',
      event_type: 'tool:start',
    });

    const res = await request(app)
      .post('/api/agent/events')
      .set('Content-Type', 'application/json')
      .set('x-openclaw-signature', sign(raw))
      .send(raw);

    expect(res.status).toBe(200);
    expect(res.body).toEqual({ success: true, agent_id: 42 });
    // The INSERT into agents must have used the agent_id as a name fallback
    // and the literal 'custom' as the type — the values that used to throw
    // on `event_data.agent_name`.
    const insertCall = mockQuery.mock.calls.find(
      ([sql]) => typeof sql === 'string' && /INSERT INTO agents/.test(sql),
    );
    expect(insertCall).toBeDefined();
    expect(insertCall[1]).toEqual([
      'agent-fresh',
      'agent-fresh',
      'custom',
      'idle',
      expect.stringContaining('dicebear'),
    ]);
    // The agent_events INSERT must have stored an empty JSON object for the
    // missing event_data — the column is NOT NULL and an absent field now
    // means '{}', not the string "undefined" the old handler produced when
    // it crashed before the insert ran.
    const eventInsert = mockQuery.mock.calls.find(
      ([sql]) =>
        typeof sql === 'string' && /INSERT INTO agent_events/.test(sql),
    );
    expect(eventInsert).toBeDefined();
    expect(eventInsert[1][2]).toBe('{}');
  });

  it('still accepts events with event_data populated', async () => {
    const raw = JSON.stringify({
      agent_id: 'agent-with-data',
      event_type: 'tool:start',
      event_data: { agent_name: 'named-agent', agent_type: 'router' },
    });

    const res = await request(app)
      .post('/api/agent/events')
      .set('Content-Type', 'application/json')
      .set('x-openclaw-signature', sign(raw))
      .send(raw);

    expect(res.status).toBe(200);
    const eventInsert = mockQuery.mock.calls.find(
      ([sql]) =>
        typeof sql === 'string' && /INSERT INTO agent_events/.test(sql),
    );
    expect(eventInsert[1][2]).toBe(
      JSON.stringify({ agent_name: 'named-agent', agent_type: 'router' }),
    );
  });
});
