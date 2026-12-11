/**
 * #1536 (audit pass 1, item 3): `GET /cache/stats` was unauthenticated on the
 * private surface. After the fix the handler is gated by
 * `adminAuth(['view_system_metrics'])` — the same gate the admin metrics
 * endpoint uses — so an unauthenticated caller must be turned away before the
 * stats lookup runs.
 *
 * The data layer is mocked because the test is about the gate, not the cache
 * implementation. The `admin-auth` middleware is NOT mocked, so the real
 * signature / role check runs. The `validateToken` and DB mocks are
 * configurable per test so the success path (correct token + admin role) is
 * covered alongside the rejection paths.
 */
import { describe, it, expect, jest, beforeEach } from "@jest/globals";

// Tokens whose `sub` resolves to a user with a server-side admin role. The
// admin-auth middleware queries `users JOIN admin_roles` for this `sub`, so
// the mock below returns the row for `admin-1` and a no-roles row otherwise.
const ADMIN = "admin-1";

const mockValidateToken = jest.fn();
const mockQuery = jest.fn();

jest.unstable_mockModule(
  "../../services/api-backend/database/cached-query-wrapper.js",
  () => ({
    getCacheStats: jest.fn(() => ({ hits: 10, misses: 2 })),
    clearCache: jest.fn(),
  }),
);

jest.unstable_mockModule(
  "../../services/api-backend/database/query-cache.js",
  () => ({
    getQueryCache: () => ({
      invalidate: jest.fn(),
      invalidateByTable: jest.fn(),
      resetMetrics: jest.fn(),
    }),
  }),
);

jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({
    initializePool: jest.fn(),
    getPool: () => ({
      query: (...args) => mockQuery(...args),
      connect: jest.fn(),
      end: jest.fn(),
    }),
    getPoolMetrics: jest.fn(() => ({
      totalConnections: 0,
      idleConnections: 0,
      waitingClients: 0,
      errors: 0,
      status: "mocked",
    })),
    healthCheck: jest.fn(() => Promise.resolve({ healthy: true })),
    closePool: jest.fn(() => Promise.resolve()),
  }),
);

jest.unstable_mockModule(
  "../../services/api-backend/auth/auth-service.js",
  () => ({
    AuthService: jest.fn().mockImplementation(() => ({
      // Anything that lacks the ES256 envelope or has a bogus signature is
      // treated as invalid — the admin-auth middleware decides the status.
      validateToken: (...args) => mockValidateToken(...args),
    })),
  }),
);

const request = (await import("supertest")).default;
const express = (await import("express")).default;
const cacheMetricsRoutes = (
  await import("../../services/api-backend/routes/cache-metrics.js")
).default;

describe("GET /cache/stats is gated by adminAuth (#1536 item 3)", () => {
  let app;

  beforeEach(() => {
    jest.clearAllMocks();
    // Default to the rejection behaviour so the existing tests still answer
    // 401 without setting up a happy-path token. The success test below
    // overrides both mocks to simulate a signed-in admin.
    mockValidateToken.mockResolvedValue({
      valid: false,
      error: "Token verification failed: invalid signature",
    });
    mockQuery.mockResolvedValue({ rows: [], rowCount: 0 });
    app = express();
    app.use(express.json());
    app.use("/cache", cacheMetricsRoutes);
  });

  it("rejects an unauthenticated caller with 401 before the stats lookup runs", async () => {
    const res = await request(app).get("/cache/stats");
    expect(res.status).toBe(401);
    // The 500-shaped error envelope from admin-auth — the route handler
    // never executed, so no `success: true` body leaks.
    expect(res.body).not.toEqual(expect.objectContaining({ success: true }));
    // And the DB was never queried: the gate stopped the request before
    // the users/admin_roles lookup ran.
    expect(mockQuery).not.toHaveBeenCalled();
  });

  it("rejects a caller with a malformed bearer with 401", async () => {
    const res = await request(app)
      .get("/cache/stats")
      .set("Authorization", "Bearer not-a-jwt");
    expect(res.status).toBe(401);
    expect(mockQuery).not.toHaveBeenCalled();
  });

  it("rejects a caller whose verified token has no admin role with 403", async () => {
    // Signed in, but the user lookup finds no admin_roles row: the gate
    // refuses with 403 (ADMIN_ACCESS_REQUIRED) before the stats handler.
    mockValidateToken.mockResolvedValue({
      valid: true,
      payload: { sub: "plain-user" },
    });
    mockQuery.mockImplementation(async (_sql, params = []) => ({
      rows: [
        {
          id: "u-plain",
          email: "plain@example.com",
          jwt_id: params[0],
          roles: null,
        },
      ],
      rowCount: 1,
    }));
    const res = await request(app)
      .get("/cache/stats")
      .set("Authorization", "Bearer plain-user");
    expect(res.status).toBe(403);
    expect(res.body).not.toEqual(expect.objectContaining({ success: true }));
  });

  it("returns 200 with the cache stats when the caller has view_system_metrics", async () => {
    // The admin-auth middleware issues the users JOIN admin_roles query and
    // uses the returned roles to authorise `view_system_metrics`. The bearer
    // value itself is unused after JWT verification.
    mockValidateToken.mockResolvedValue({
      valid: true,
      payload: { sub: ADMIN },
    });
    mockQuery.mockImplementation(async (_sql, params = []) => {
      const sub = params[0];
      if (sub === ADMIN) {
        return {
          rows: [
            {
              id: "u-admin",
              email: "admin@example.com",
              jwt_id: sub,
              roles: ["super_admin"],
            },
          ],
          rowCount: 1,
        };
      }
      return { rows: [], rowCount: 0 };
    });
    const res = await request(app)
      .get("/cache/stats")
      .set("Authorization", `Bearer ${ADMIN}`);
    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toEqual({ hits: 10, misses: 2 });
  });
});
