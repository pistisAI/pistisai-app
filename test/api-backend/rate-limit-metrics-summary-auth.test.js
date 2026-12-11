/**
 * #1515 (security audit pass 2): `GET /api/rate-limit-metrics/summary` was
 * gated by `authenticateJWT` alone, while its three siblings
 * (`/top-violators`, `/top-ips`, `/dashboard-data`) also require `adminAuth()`.
 * The summary returns the top violating user ids and IPs, so any logged-in
 * account could read operator telemetry.
 *
 * This test covers the wiring, which is what regressed: the route must consult
 * the admin gate and respect its answer. `authenticateJWT` and `adminAuth` are
 * mocked so the assertion does not depend on the auth tables; the admin gate's
 * own role/permission logic is covered by its own suite.
 *
 * Fail-proof: delete `adminAuth()` from the route and the "denied" case below
 * returns 200 instead of 403, which is the bug this file exists to catch.
 */
import { describe, it, expect, jest, beforeEach } from '@jest/globals';
import express from 'express';
import request from 'supertest';

const mockAdminGate = jest.fn();

jest.unstable_mockModule('../../services/api-backend/middleware/auth.js', () => ({
  authenticateJWT: (req, _res, next) => {
    req.userId = 'user-1';
    next();
  },
  optionalAuth: (req, _res, next) => next(),
  requireAuth: (req, _res, next) => next(),
}));

jest.unstable_mockModule(
  '../../services/api-backend/middleware/admin-auth.js',
  () => ({
    // The real middleware signature is adminAuth(requiredPermissions?) -> handler.
    adminAuth: () => (req, res, next) => mockAdminGate(req, res, next),
    checkPermissions: () => true,
  }),
);

jest.unstable_mockModule('../../services/api-backend/logger.js', () => ({
  default: { error: jest.fn(), info: jest.fn(), warn: jest.fn(), debug: jest.fn() },
}));

describe('GET /rate-limit-metrics/summary — admin gate (#1515)', () => {
  let app;

  beforeEach(async () => {
    jest.resetModules();
    mockAdminGate.mockReset();
    const { default: router } = await import(
      '../../services/api-backend/routes/rate-limit-metrics.js'
    );
    app = express();
    app.use(express.json());
    app.use('/api', router);
  });

  const get = (path = '/api/rate-limit-metrics/summary') => request(app).get(path);

  it('calls the admin gate', async () => {
    mockAdminGate.mockImplementation((_req, res) => res.status(403).json({ error: 'denied' }));
    await get();
    expect(mockAdminGate).toHaveBeenCalled();
  });

  it('turns a non-admin away with the gate status', async () => {
    mockAdminGate.mockImplementation((_req, res) => res.status(403).json({ error: 'denied' }));
    const res = await get();
    expect(res.status).toBe(403);
    expect(res.body).toEqual({ error: 'denied' });
  });

  it('serves the summary to an admin', async () => {
    mockAdminGate.mockImplementation((_req, _res, next) => next());
    const res = await get();
    expect(res.status).toBe(200);
    expect(res.body).toMatchObject({ success: true, data: expect.any(Object) });
  });
});
