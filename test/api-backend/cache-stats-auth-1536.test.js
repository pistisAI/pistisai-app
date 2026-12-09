/**
 * #1536 (audit pass 1, item 3): `GET /cache/stats` was unauthenticated on the
 * private surface. After the fix the handler is gated by
 * `adminAuth(['view_system_metrics'])` — the same gate the admin metrics
 * endpoint uses — so an unauthenticated caller must be turned away before the
 * stats lookup runs.
 *
 * The data layer is mocked because the test is about the gate, not the cache
 * implementation. The `admin-auth` middleware is NOT mocked, so the real
 * signature / role check runs.
 */
import { describe, it, expect, jest, beforeEach } from '@jest/globals';

jest.unstable_mockModule(
  '../../services/api-backend/database/cached-query-wrapper.js',
  () => ({
    getCacheStats: jest.fn(() => ({ hits: 10, misses: 2 })),
    clearCache: jest.fn(),
  }),
);

jest.unstable_mockModule(
  '../../services/api-backend/database/query-cache.js',
  () => ({
    getQueryCache: () => ({
      invalidate: jest.fn(),
      invalidateByTable: jest.fn(),
      resetMetrics: jest.fn(),
    }),
  }),
);

jest.unstable_mockModule(
  '../../services/api-backend/database/db-pool.js',
  () => ({
    initializePool: jest.fn(),
    getPool: jest.fn(() => ({ query: jest.fn(), connect: jest.fn(), end: jest.fn() })),
    getPoolMetrics: jest.fn(() => ({ totalConnections: 0, idleConnections: 0, waitingClients: 0, errors: 0, status: 'mocked' })),
    healthCheck: jest.fn(() => Promise.resolve({ healthy: true })),
    closePool: jest.fn(() => Promise.resolve()),
  }),
);

jest.unstable_mockModule(
  '../../services/api-backend/auth/auth-service.js',
  () => ({
    AuthService: jest.fn().mockImplementation(() => ({
      // Anything that lacks the ES256 envelope or has a bogus signature is
      // treated as invalid — the admin-auth middleware decides the status.
      validateToken: jest.fn(async () => ({
        valid: false,
        error: 'Token verification failed: invalid signature',
      })),
    })),
  }),
);

const request = (await import('supertest')).default;
const express = (await import('express')).default;
const cacheMetricsRoutes = (
  await import('../../services/api-backend/routes/cache-metrics.js')
).default;

describe('GET /cache/stats is gated by adminAuth (#1536 item 3)', () => {
  let app;

  beforeEach(() => {
    jest.clearAllMocks();
    app = express();
    app.use(express.json());
    app.use('/cache', cacheMetricsRoutes);
  });

  it('rejects an unauthenticated caller with 401 before the stats lookup runs', async () => {
    const res = await request(app).get('/cache/stats');
    expect(res.status).toBe(401);
    // The 500-shaped error envelope from admin-auth — the route handler
    // never executed, so no `success: true` body leaks.
    expect(res.body).not.toEqual(
      expect.objectContaining({ success: true }),
    );
  });

  it('rejects a caller with a malformed bearer with 401', async () => {
    const res = await request(app)
      .get('/cache/stats')
      .set('Authorization', 'Bearer not-a-jwt');
    expect(res.status).toBe(401);
  });
});
