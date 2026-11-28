/**
 * Relay device-ownership check (#1155): internal route used by the Tailscale
 * relay, and Tailscale-address validation on device registration. The DB pool
 * is a fake that answers the ownership query from a small in-memory registry.
 */

import { jest } from '@jest/globals';

// user-a owns 100.64.0.10 and user-b owns 100.64.0.20.
const registry = [
  { sub: 'user-a', ip: '100.64.0.10' },
  { sub: 'user-b', ip: '100.64.0.20' },
];
let failQueries = false;
const mockPool = {
  query: jest.fn(async (sql, params) => {
    if (failQueries) {
      throw new Error('db down');
    }
    if (/FROM cloud_devices d\s+JOIN users u/.test(sql)) {
      const hit = registry.some((r) => r.sub === params[0] && r.ip === params[1]);
      return { rows: hit ? [{ '?column?': 1 }] : [], rowCount: hit ? 1 : 0 };
    }
    return { rows: [{ id: 'user-uuid' }], rowCount: 1 };
  }),
};

jest.unstable_mockModule('../../services/api-backend/database/db-pool.js', () => ({
  initializePool: jest.fn(async () => mockPool),
  getPool: jest.fn(() => mockPool),
  query: jest.fn((...args) => mockPool.query(...args)),
  closePool: jest.fn(async () => {}),
}));

jest.unstable_mockModule('../../services/api-backend/middleware/auth.js', () => ({
  authenticateJWT: (req, res, next) => {
    req.user = { sub: 'auth0|test-user' };
    next();
  },
  extractUserId: (req) => req.user?.sub ?? 'auth0|test-user',
  checkJwt: (_req, _res, next) => next(),
  syncSession: (_req, _res, next) => next(),
  requireScope: () => (_req, _res, next) => next(),
}));

process.env.NODE_ENV = 'test';

const request = (await import('supertest')).default;
const express = (await import('express')).default;
const routes = await import('../../services/api-backend/routes/cloud-connector.js');

const SECRET = 'test-only-internal-secret';

describe('relay device-owner route', () => {
  let app;

  beforeAll(async () => {
    app = express();
    app.use(express.json());
    app.use('/internal/relay', routes.relayInternalRouter);
    app.use('/api/cloud', routes.default);
  });

  beforeEach(() => {
    failQueries = false;
    process.env.RELAY_INTERNAL_SECRET = SECRET;
  });

  const ask = (body, secret = SECRET) =>
    request(app)
      .post('/internal/relay/device-owner')
      .set('x-relay-internal-secret', secret)
      .send(body);

  it('refuses everything when the service is not initialized', async () => {
    const res = await ask({ subject: 'user-a', targetIp: '100.64.0.10' });
    expect(res.status).toBe(503);
    expect(res.body).toEqual({ allowed: false });
  });

  describe('after initialization', () => {
    beforeAll(async () => {
      await routes.initializeCloudConnectorService();
    });

    it('allows the owner of the address', async () => {
      const res = await ask({ subject: 'user-a', targetIp: '100.64.0.10' });
      expect(res.status).toBe(200);
      expect(res.body).toEqual({ allowed: true });
    });

    it("denies another user's address", async () => {
      const res = await ask({ subject: 'user-a', targetIp: '100.64.0.20' });
      expect(res.status).toBe(200);
      expect(res.body).toEqual({ allowed: false });
    });

    it('denies an unknown address', async () => {
      const res = await ask({ subject: 'user-a', targetIp: '100.99.1.1' });
      expect(res.body).toEqual({ allowed: false });
    });

    it('denies without hitting the database for a non-Tailscale address', async () => {
      mockPool.query.mockClear();
      const res = await ask({ subject: 'user-a', targetIp: '127.0.0.1' });
      expect(res.body).toEqual({ allowed: false });
      expect(mockPool.query).not.toHaveBeenCalled();
    });

    it('rejects a wrong or missing shared secret', async () => {
      const wrong = await ask({ subject: 'user-a', targetIp: '100.64.0.10' }, 'nope');
      expect(wrong.status).toBe(403);
      const missing = await request(app)
        .post('/internal/relay/device-owner')
        .send({ subject: 'user-a', targetIp: '100.64.0.10' });
      expect(missing.status).toBe(403);
    });

    it('refuses every call when no secret is configured', async () => {
      delete process.env.RELAY_INTERNAL_SECRET;
      const res = await request(app)
        .post('/internal/relay/device-owner')
        .set('x-relay-internal-secret', '')
        .send({ subject: 'user-a', targetIp: '100.64.0.10' });
      expect(res.status).toBe(503);
      expect(res.body).toEqual({ allowed: false });
    });

    it('fails closed when the database errors', async () => {
      failQueries = true;
      const res = await ask({ subject: 'user-a', targetIp: '100.64.0.10' });
      expect(res.status).toBe(500);
      expect(res.body).toEqual({ allowed: false });
    });

    it('registration rejects a tailscale_ip outside 100.64.0.0/10', async () => {
      const res = await request(app)
        .post('/api/cloud/devices')
        .send({
          device_id: 'abcdef1234567890',
          runtime_location: 'tailscale_device',
          capabilities: { tailscale_ip: '10.0.0.5' },
        });
      expect(res.status).toBe(400);
    });

    it('registration accepts a Tailscale address', async () => {
      const res = await request(app)
        .post('/api/cloud/devices')
        .send({
          device_id: 'abcdef1234567890',
          runtime_location: 'tailscale_device',
          capabilities: { tailscale_ip: '100.64.0.30' },
        });
      expect(res.status).toBe(201);
    });
  });

  it('isTailscaleAddress accepts only 100.64.0.0/10 IPv4', () => {
    expect(routes.isTailscaleAddress('100.64.0.1')).toBe(true);
    expect(routes.isTailscaleAddress('100.127.255.255')).toBe(true);
    expect(routes.isTailscaleAddress('100.128.0.1')).toBe(false);
    expect(routes.isTailscaleAddress('100.63.0.1')).toBe(false);
    expect(routes.isTailscaleAddress('localhost')).toBe(false);
    expect(routes.isTailscaleAddress(undefined)).toBe(false);
  });
});
