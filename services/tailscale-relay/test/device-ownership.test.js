import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { once } from 'node:events';
import jwt from 'jsonwebtoken';
import WebSocket from 'ws';
import { createRelayServer } from '../src/server.js';
import { createOwnershipChecker } from '../src/ownership.js';

const SECRET = 'test-only-relay-secret-0123456789abcdef';
const INTERNAL_SECRET = 'test-only-internal-secret';
const quiet = { log() {}, error() {} };

// Device registry stand-in: user-a owns 100.64.0.10, user-b owns 100.64.0.20.
const registry = { 'user-a': ['100.64.0.10'], 'user-b': ['100.64.0.20'] };
let backend;
let backendUrl;
let backendCalls = 0;

before(async () => {
  backend = http.createServer((req, res) => {
    backendCalls += 1;
    let raw = '';
    req.on('data', (c) => (raw += c));
    req.on('end', () => {
      res.setHeader('Content-Type', 'application/json');
      if (req.headers['x-relay-internal-secret'] !== INTERNAL_SECRET) {
        res.statusCode = 403;
        return res.end('{"allowed":false}');
      }
      const { subject, targetIp } = JSON.parse(raw);
      res.end(JSON.stringify({ allowed: (registry[subject] || []).includes(targetIp) }));
    });
  });
  backend.listen(0, '127.0.0.1');
  await once(backend, 'listening');
  backendUrl = `http://127.0.0.1:${backend.address().port}`;
});

after(() => backend.close());

async function startRelay(checker) {
  const forwarded = [];
  const relay = createRelayServer({
    jwtSecret: SECRET,
    isDeviceOwner: checker,
    logger: quiet,
    // These tests exercise ownership only: pretend the peer is the claimed
    // tailnet address so the peer verification passes (see relay-server.test.js).
    peerAddressOf: (req) => new URL(req.url, 'http://relay.invalid').searchParams.get('targetIp'),
    fetchImpl: async (url) => {
      forwarded.push(url);
      return new Response('device-reply');
    },
  });
  relay.listen(0, '127.0.0.1');
  await once(relay, 'listening');
  return { relay, forwarded };
}

function open(relay, user, targetIp) {
  const token = jwt.sign({ sub: user }, SECRET, { algorithm: 'HS256', expiresIn: 60 });
  const qs = new URLSearchParams({ token, targetIp }).toString();
  const ws = new WebSocket(`ws://127.0.0.1:${relay.address().port}/tailscale/ws?${qs}`);
  ws.on('error', () => {});
  ws.on('open', () => ws.send('{}'));
  return ws;
}

async function outcome(ws) {
  const message = once(ws, 'message').then(([d]) => ({ reply: d.toString() }));
  const closed = once(ws, 'close').then(([code, reason]) => ({
    code,
    reason: reason.toString(),
  }));
  return Promise.race([message, closed]);
}

const realChecker = () =>
  createOwnershipChecker({ baseUrl: backendUrl, secret: INTERNAL_SECRET });

test('own device is allowed and forwarded', async () => {
  const { relay, forwarded } = await startRelay(realChecker());
  try {
    const ws = open(relay, 'user-a', '100.64.0.10');
    assert.deepEqual(await outcome(ws), { reply: 'device-reply' });
    assert.deepEqual(forwarded, ['http://100.64.0.10:11434/api/generate']);
    ws.close();
  } finally {
    relay.close();
  }
});

test("another user's device is rejected with 1008 and nothing is forwarded", async () => {
  const { relay, forwarded } = await startRelay(realChecker());
  try {
    const result = await outcome(open(relay, 'user-a', '100.64.0.20'));
    assert.equal(result.code, 1008);
    assert.equal(result.reason, 'Target not permitted');
    assert.deepEqual(forwarded, []);
  } finally {
    relay.close();
  }
});

test('an unknown device is rejected', async () => {
  const { relay, forwarded } = await startRelay(realChecker());
  try {
    const result = await outcome(open(relay, 'user-a', '100.99.99.99'));
    assert.equal(result.code, 1008);
    assert.deepEqual(forwarded, []);
  } finally {
    relay.close();
  }
});

test('backend unavailable fails closed', async () => {
  const dead = http.createServer();
  dead.listen(0, '127.0.0.1');
  await once(dead, 'listening');
  const deadUrl = `http://127.0.0.1:${dead.address().port}`;
  dead.close();
  await once(dead, 'close');
  const { relay, forwarded } = await startRelay(
    createOwnershipChecker({ baseUrl: deadUrl, secret: INTERNAL_SECRET, timeoutMs: 500 }),
  );
  try {
    const result = await outcome(open(relay, 'user-a', '100.64.0.10'));
    assert.equal(result.code, 1008);
    assert.deepEqual(forwarded, []);
  } finally {
    relay.close();
  }
});

test('a lookup that times out fails closed', async () => {
  const hang = http.createServer(() => {});
  hang.listen(0, '127.0.0.1');
  await once(hang, 'listening');
  const isOwner = createOwnershipChecker({
    baseUrl: `http://127.0.0.1:${hang.address().port}`,
    secret: INTERNAL_SECRET,
    timeoutMs: 100,
  });
  try {
    assert.equal(await isOwner('user-a', '100.64.0.10'), false);
  } finally {
    hang.closeAllConnections();
    hang.close();
  }
});

test('a wrong shared secret is denied by the backend', async () => {
  const isOwner = createOwnershipChecker({ baseUrl: backendUrl, secret: 'wrong' });
  assert.equal(await isOwner('user-a', '100.64.0.10'), false);
});

test('only allowed answers are cached, and they expire', async () => {
  let clock = 1000;
  const start = backendCalls;
  const isOwner = createOwnershipChecker({
    baseUrl: backendUrl,
    secret: INTERNAL_SECRET,
    cacheTtlMs: 100,
    now: () => clock,
  });
  assert.equal(await isOwner('user-a', '100.64.0.10'), true);
  assert.equal(await isOwner('user-a', '100.64.0.10'), true);
  assert.equal(backendCalls - start, 1);
  clock += 101;
  assert.equal(await isOwner('user-a', '100.64.0.10'), true);
  assert.equal(backendCalls - start, 2);
  assert.equal(await isOwner('user-a', '100.64.0.20'), false);
  assert.equal(await isOwner('user-a', '100.64.0.20'), false);
  assert.equal(backendCalls - start, 4);
});

test('without an ownership check the relay starts, reports not configured and rejects every connection', async () => {
  const { relay, forwarded } = await startRelay(null);
  try {
    const health = await (await fetch(`http://127.0.0.1:${relay.address().port}/health`)).json();
    assert.equal(health.configured, false);
    assert.equal(health.status, 'not_configured');
    const result = await outcome(open(relay, 'user-a', '100.64.0.10'));
    assert.equal(result.code, 1008);
    assert.equal(result.reply, undefined);
    assert.deepEqual(forwarded, []);
  } finally {
    relay.close();
    relay.closeAllConnections?.();
  }
});
