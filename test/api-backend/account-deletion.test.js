/**
 * Self-service account deletion: authenticated, rate limited, needs the exact
 * confirmation phrase, hard-purges through purgeUserData, and writes an audit
 * record with no personal data.
 */
import { createRequire } from "node:module";
import path from "node:path";
import { describe, expect, it, beforeEach, jest } from "@jest/globals";

// Mock the express-rate-limit copy the route actually loads. A bare specifier
// resolves from this test's folder and can bind to a different copy (the repo
// root node_modules) than the one under services/api-backend.
// The package exports no package.json, so take the folder of its CJS entry
// and point at the ESM build the route's `import` loads.
const rateLimitPath = path.join(
  path.dirname(
    createRequire(
      new URL(
        "../../services/api-backend/routes/account-deletion.js",
        import.meta.url,
      ),
    ).resolve("express-rate-limit"),
  ),
  "index.mjs",
);

const limiterOptions = [];
jest.unstable_mockModule(rateLimitPath, () => ({
  default: (opts) => {
    limiterOptions.push(opts);
    return (_req, _res, next) => next();
  },
}));

let authed = true;
jest.unstable_mockModule(
  "../../services/api-backend/middleware/auth.js",
  () => ({
    authenticateJWT: (req, res, next) => {
      if (!authed) return res.status(401).json({ error: "no auth" });
      req.auth = { payload: { sub: "subject-1" } };
      next();
    },
    extractUserId: (req, _res, next) => {
      req.userId = req.auth.payload.sub;
      next();
    },
  }),
);

jest.unstable_mockModule(
  "../../services/api-backend/middleware/schema-validation.js",
  () => ({
    validateSchema:
      ({ body }) =>
      (req, res, next) => {
        const r = body.safeParse(req.body);
        if (!r.success) return res.status(400).json({ error: "invalid" });
        req.body = r.data;
        next();
      },
  }),
);

const mockPurge = jest.fn();
jest.unstable_mockModule(
  "../../services/api-backend/services/user-data-purge.js",
  () => ({ purgeUserData: (...a) => mockPurge(...a) }),
);

const clientQueries = [];
let userRow = [{ id: "user-uuid-1" }];
let failDelete = false;
let subscriptionRows = [];
const client = {
  release: jest.fn(),
  query: async (sql, params) => {
    clientQueries.push({ sql, params });
    if (sql.includes("FROM users u")) return { rows: userRow };
    if (sql.includes("FROM subscriptions")) return { rows: subscriptionRows };
    if (sql.startsWith("DELETE FROM users") && failDelete) {
      throw new Error("fk violation");
    }
    return { rows: [] };
  },
};
jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({
    getPool: () => ({ connect: async () => client }),
  }),
);

const request = (await import("supertest")).default;
const express = (await import("express")).default;
const accountModule =
  await import("../../services/api-backend/routes/account-deletion.js");
const router = accountModule.default;
const { ACCOUNT_DELETION_CONFIRMATION } = accountModule;

const app = express();
app.use(express.json());
app.use("/account", router);

describe("POST /account/delete", () => {
  beforeEach(() => {
    clientQueries.length = 0;
    mockPurge.mockReset().mockResolvedValue({});
    authed = true;
    userRow = [{ id: "user-uuid-1" }];
    failDelete = false;
    subscriptionRows = [];
  });

  it("is rate limited to a few attempts per hour", () => {
    expect(limiterOptions[0].max).toBeLessThanOrEqual(5);
    expect(limiterOptions[0].windowMs).toBeGreaterThanOrEqual(60 * 60 * 1000);
  });

  it("requires authentication", async () => {
    authed = false;
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(401);
    expect(mockPurge).not.toHaveBeenCalled();
  });

  it.each([
    {},
    { confirm: "yes" },
    { confirm: "delete my account" },
    { confirm: 1 },
  ])("refuses without the exact confirmation (%j)", async (body) => {
    const res = await request(app).post("/account/delete").send(body);
    expect(res.status).toBe(400);
    expect(mockPurge).not.toHaveBeenCalled();
    expect(clientQueries).toHaveLength(0);
  });

  it("hard-purges the user and commits with the confirmation", async () => {
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ success: true, deleted: true });
    expect(mockPurge).toHaveBeenCalledWith(client, "user-uuid-1");
    const statements = clientQueries.map((q) => q.sql.trim());
    expect(statements[0]).toBe("BEGIN");
    expect(statements.some((s) => s.startsWith("DELETE FROM users"))).toBe(
      true,
    );
    expect(statements.at(-1)).toBe("COMMIT");
    expect(statements.some((s) => /UPDATE users/i.test(s))).toBe(false);
    expect(client.release).toHaveBeenCalled();
  });

  it("writes an audit record without personal data", async () => {
    await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    const audit = clientQueries.find((q) =>
      q.sql.includes("INSERT INTO audit_logs"),
    );
    expect(audit).toBeDefined();
    expect(audit.sql).not.toMatch(/user_id|ip_address|user_agent|details/);
    expect(audit.params ?? []).toEqual([]);
  });

  it("returns 404 and deletes nothing for an unknown user", async () => {
    userRow = [];
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(404);
    expect(mockPurge).not.toHaveBeenCalled();
    expect(clientQueries.at(-1).sql).toBe("ROLLBACK");
  });

  it("rolls back and reports failure when the delete fails", async () => {
    failDelete = true;
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(500);
    expect(res.body.success).toBeUndefined();
    expect(clientQueries.at(-1).sql).toBe("ROLLBACK");
    expect(JSON.stringify(res.body)).not.toContain("fk violation");
  });

  it("refuses with 409 subscription_active and deletes nothing", async () => {
    subscriptionRows = [{ "?column?": 1 }];
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(409);
    expect(res.body.code).toBe("subscription_active");
    expect(res.body.message).toMatch(/cancel your paid plan/i);
    expect(mockPurge).not.toHaveBeenCalled();
    const statements = clientQueries.map((q) => q.sql.trim());
    expect(statements.some((s) => /^(DELETE|UPDATE|INSERT)/i.test(s))).toBe(
      false,
    );
    expect(statements.at(-1)).toBe("ROLLBACK");
    expect(client.release).toHaveBeenCalled();
  });

  it("only counts paid, still-billing subscriptions as active", async () => {
    await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    const q = clientQueries.find((c) => c.sql.includes("FROM subscriptions"));
    expect(q.params).toEqual(["user-uuid-1"]);
    expect(q.sql).toContain("status IN ('active', 'trialing', 'past_due')");
    expect(q.sql).toContain("tier <> 'free'");
    expect(q.sql).toContain("cancel_at_period_end");
  });

  it("proceeds when the subscription is cancelled or there is none", async () => {
    subscriptionRows = [];
    const res = await request(app)
      .post("/account/delete")
      .send({ confirm: ACCOUNT_DELETION_CONFIRMATION });
    expect(res.status).toBe(200);
    expect(mockPurge).toHaveBeenCalledWith(client, "user-uuid-1");
  });
});
