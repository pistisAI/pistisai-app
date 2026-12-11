/**
 * #1554: jwt_access_token, jwt_id_token and refresh_token in user_sessions are
 * stored as AES-256-GCM "v1:" envelopes bound to the owning user id.
 * Keys are generated at runtime; nothing here is a real secret.
 */
import { randomBytes } from "node:crypto";
import {
  jest,
  describe,
  it,
  expect,
  beforeAll,
  beforeEach,
  afterEach,
} from "@jest/globals";

const KEY_VAR = "SESSION_TOKEN_ENC_KEY";
const newKey = () => randomBytes(32).toString("base64");
const SESSION_TOKEN = "b".repeat(64);

// In-memory user_sessions with only the columns these paths touch.
const rows = [];
const mockDb = { query: jest.fn() };

jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({
    default: mockDb,
    getPool: jest.fn(() => mockDb),
    closePool: jest.fn(async () => {}),
  }),
);
jest.unstable_mockModule(
  "../../services/api-backend/middleware/auth.js",
  () => ({
    authenticateJWT: (req, _res, next) => {
      req.user = { sub: req.headers["x-test-sub"] || "sub-1" };
      next();
    },
  }),
);
jest.unstable_mockModule(
  "../../services/api-backend/middleware/schema-validation.js",
  () => ({
    validateSchema: () => (_req, _res, next) => next(),
  }),
);
const mockLogger = {
  info: jest.fn(),
  warn: jest.fn(),
  error: jest.fn(),
  debug: jest.fn(),
};
jest.unstable_mockModule("../../services/api-backend/logger.js", () => ({
  default: mockLogger,
}));

let app;
let request;
let crypto1554;
let backfill;
let hashToken;

beforeAll(async () => {
  const express = (await import("express")).default;
  const router = (await import("../../services/api-backend/routes/sessions.js"))
    .default;
  crypto1554 = await import("../../services/api-backend/utils/token-crypto.js");
  backfill =
    await import("../../services/api-backend/database/backfill-session-token-encryption.js");
  ({ hashToken } =
    await import("../../services/api-backend/utils/token-hash.js"));
  request = (await import("supertest")).default;
  app = express();
  app.use(express.json());
  app.use("/auth/sessions", router);
});

beforeEach(() => {
  process.env[KEY_VAR] = newKey();
  rows.length = 0;
  rows.push({
    id: "s1",
    user_id: "u1",
    session_token: SESSION_TOKEN,
    session_token_hash: hashToken(SESSION_TOKEN),
    jwt_access_token: null,
    jwt_id_token: null,
    refresh_token: null,
    expires_at: new Date(Date.now() + 60000).toISOString(),
    is_active: true,
    jwt_id: "sub-1",
    email: "a@example.com",
  });
  mockLogger.error.mockClear();
  mockDb.query.mockReset();
  mockDb.query.mockImplementation(async (sql, params) => {
    if (sql.includes("FROM users u")) return { rows: [{ id: "u1" }] };
    if (sql.startsWith("UPDATE user_sessions\n       SET jwt_access_token")) {
      const r = rows.find(
        (x) => x.session_token_hash === params[3] && x.user_id === params[4],
      );
      if (!r) return { rows: [], rowCount: 0 };
      [r.jwt_access_token, r.jwt_id_token, r.refresh_token] = params;
      return { rows: [{ id: r.id }], rowCount: 1 };
    }
    if (sql.includes("FROM user_sessions s")) {
      const r = rows.find(
        (x) =>
          (sql.includes("session_token_hash")
            ? x.session_token_hash === params[0]
            : true) &&
          (sql.includes("s.user_id = $2") ? x.user_id === params[1] : true),
      );
      return { rows: r ? [r] : [] };
    }
    return { rows: [], rowCount: 1 };
  });
});

afterEach(() => {
  delete process.env[KEY_VAR];
});

const put = (body) => request(app).put("/auth/sessions/tokens").send(body);
const validate = () =>
  request(app)
    .post("/auth/sessions/validate")
    .send({ sessionToken: SESSION_TOKEN });

describe("token-crypto module (#1554)", () => {
  it("round-trips and uses a fresh nonce per value", () => {
    const { encryptToken, decryptToken } = crypto1554;
    const a = encryptToken("idp-token-value", "u1");
    const b = encryptToken("idp-token-value", "u1");
    expect(a).toMatch(/^v1:[A-Za-z0-9+/]+=*$/);
    expect(a).not.toContain("idp-token-value");
    expect(a).not.toBe(b);
    expect(decryptToken(a, "u1")).toBe("idp-token-value");
  });

  it("keeps null as null without needing a key", () => {
    delete process.env[KEY_VAR];
    expect(crypto1554.encryptToken(null, "u1")).toBeNull();
    expect(crypto1554.decryptToken(undefined, "u1")).toBeNull();
  });

  it("fails when a ciphertext byte is flipped", () => {
    const env = crypto1554.encryptToken("idp-token-value", "u1");
    const raw = Buffer.from(env.slice(3), "base64");
    raw[14] ^= 0x01; // inside the ciphertext
    expect(() =>
      crypto1554.decryptToken(`v1:${raw.toString("base64")}`, "u1"),
    ).toThrow(expect.objectContaining({ code: "DECRYPT_FAILED" }));
  });

  it("fails when a tag byte is flipped", () => {
    const env = crypto1554.encryptToken("idp-token-value", "u1");
    const raw = Buffer.from(env.slice(3), "base64");
    raw[raw.length - 1] ^= 0x01; // inside the tag
    expect(() =>
      crypto1554.decryptToken(`v1:${raw.toString("base64")}`, "u1"),
    ).toThrow(expect.objectContaining({ code: "DECRYPT_FAILED" }));
  });

  it("fails when the value is moved to another user id", () => {
    const env = crypto1554.encryptToken("idp-token-value", "u1");
    expect(() => crypto1554.decryptToken(env, "u2")).toThrow(
      expect.objectContaining({ code: "DECRYPT_FAILED" }),
    );
  });

  it("fails under a different key", () => {
    const env = crypto1554.encryptToken("idp-token-value", "u1");
    process.env[KEY_VAR] = newKey();
    expect(() => crypto1554.decryptToken(env, "u1")).toThrow(
      expect.objectContaining({ code: "DECRYPT_FAILED" }),
    );
  });

  it("refuses to encrypt or decrypt when the key is missing", () => {
    const env = crypto1554.encryptToken("idp-token-value", "u1");
    delete process.env[KEY_VAR];
    expect(() => crypto1554.encryptToken("x", "u1")).toThrow(
      expect.objectContaining({ code: "KEY_MISSING" }),
    );
    expect(() => crypto1554.decryptToken(env, "u1")).toThrow(
      expect.objectContaining({ code: "KEY_MISSING" }),
    );
  });

  it.each([
    ["16 bytes", randomBytes(16).toString("base64")],
    ["33 bytes", randomBytes(33).toString("base64")],
    ["not base64", "!!!not-base64!!!"],
  ])("refuses a key that is %s", (_label, bad) => {
    process.env[KEY_VAR] = bad;
    expect(() => crypto1554.encryptToken("x", "u1")).toThrow(
      expect.objectContaining({ code: "KEY_INVALID" }),
    );
  });

  it("never returns legacy plaintext as a decrypted value", () => {
    expect(() => crypto1554.decryptToken("eyJhbGciOi.plain.jwt", "u1")).toThrow(
      expect.objectContaining({ code: "NOT_ENVELOPE" }),
    );
  });
});

describe("session routes (#1554)", () => {
  it("stores only envelopes and returns plaintext to the owner", async () => {
    await put({
      sessionToken: SESSION_TOKEN,
      accessToken: "at-1",
      idToken: "it-1",
      refreshToken: "rt-1",
    }).expect(200);
    for (const col of ["jwt_access_token", "jwt_id_token", "refresh_token"]) {
      expect(rows[0][col]).toMatch(/^v1:/);
    }
    expect(JSON.stringify(rows[0])).not.toMatch(/at-1|it-1|rt-1/);

    const res = await validate().expect(200);
    expect(res.body.session).toMatchObject({
      jwtAccessToken: "at-1",
      jwtIdToken: "it-1",
      refreshToken: "rt-1",
    });
    const cur = await request(app)
      .get("/auth/sessions/current")
      .set("Authorization", "Bearer x")
      .expect(200);
    expect(cur.body.session.refreshToken).toBe("rt-1");
  });

  it("refuses to write (503) and stores nothing when the key is missing", async () => {
    delete process.env[KEY_VAR];
    const res = await put({
      sessionToken: SESSION_TOKEN,
      accessToken: "at-1",
      refreshToken: "rt-1",
    });
    expect(res.status).toBe(503);
    expect(res.body.code).toBe("KEY_MISSING");
    expect(rows[0].jwt_access_token).toBeNull();
    expect(rows[0].refresh_token).toBeNull();
  });

  it("refuses to write (503) when the key has the wrong length", async () => {
    process.env[KEY_VAR] = randomBytes(16).toString("base64");
    const res = await put({ sessionToken: SESSION_TOKEN, accessToken: "at-1" });
    expect(res.status).toBe(503);
    expect(res.body.code).toBe("KEY_INVALID");
    expect(rows[0].jwt_access_token).toBeNull();
  });

  it("refuses to read (503) when the key is missing", async () => {
    await put({ sessionToken: SESSION_TOKEN, accessToken: "at-1" }).expect(200);
    delete process.env[KEY_VAR];
    const res = await validate();
    expect(res.status).toBe(503);
    expect(res.body.session).toBeUndefined();
  });

  it("returns an error, not a partial session, for a tampered value, and logs no token", async () => {
    await put({
      sessionToken: SESSION_TOKEN,
      accessToken: "at-1",
      idToken: "it-1",
      refreshToken: "rt-1",
    }).expect(200);
    const raw = Buffer.from(rows[0].refresh_token.slice(3), "base64");
    raw[raw.length - 1] ^= 0x01;
    rows[0].refresh_token = `v1:${raw.toString("base64")}`;
    const res = await validate();
    expect(res.status).toBe(500);
    expect(res.body.session).toBeUndefined();
    expect(JSON.stringify(res.body)).not.toMatch(/at-1|it-1|rt-1/);
    expect(JSON.stringify(mockLogger.error.mock.calls)).not.toMatch(
      /at-1|it-1|rt-1|v1:/,
    );
  });

  it("does not decrypt a value copied from another user", async () => {
    rows[0].refresh_token = crypto1554.encryptToken("rt-of-user-2", "u2");
    const res = await validate();
    expect(res.status).toBe(500);
    expect(res.body.session).toBeUndefined();
  });

  it("rejects a legacy plaintext row until the backfill has run", async () => {
    rows[0].refresh_token = "legacy-plaintext-refresh";
    const res = await validate();
    expect(res.status).toBe(500);
    expect(res.body.code).toBe("NOT_ENVELOPE");
    expect(JSON.stringify(res.body)).not.toContain("legacy-plaintext-refresh");
  });
});

// Minimal fake of the three statements the backfill issues.
function fakeBackfillDb(table) {
  return {
    query: jest.fn(async (sql, params) => {
      if (sql.startsWith("SELECT id, user_id")) {
        const [lastId, limit] = params;
        const hit = table
          .filter(
            (r) =>
              r.id > lastId &&
              ["jwt_access_token", "jwt_id_token", "refresh_token"].some(
                (c) => r[c] !== null && !r[c].startsWith("v1:"),
              ),
          )
          .sort((a, b) => (a.id < b.id ? -1 : 1))
          .slice(0, limit);
        return { rows: hit.map((r) => ({ ...r })) };
      }
      const col = /SET (\w+) = \$1/.exec(sql)[1];
      const [next, id, old] = params;
      const r = table.find((x) => x.id === id && x[col] === old);
      if (!r) return { rowCount: 0 };
      r[col] = next;
      return { rowCount: 1 };
    }),
  };
}

describe("backfill (#1554)", () => {
  const mk = () => [
    {
      id: "a",
      user_id: "u1",
      jwt_access_token: "at-a",
      jwt_id_token: "it-a",
      refresh_token: "rt-a",
    },
    {
      id: "b",
      user_id: "u2",
      jwt_access_token: null,
      jwt_id_token: null,
      refresh_token: "rt-b",
    },
    {
      id: "c",
      user_id: "u3",
      jwt_access_token: null,
      jwt_id_token: null,
      refresh_token: null,
    },
  ];

  it("encrypts plaintext in place and a second run changes nothing", async () => {
    const table = mk();
    const db = fakeBackfillDb(table);
    const first = await backfill.backfillSessionTokenEncryption(db, {
      batchSize: 1,
    });
    expect(first.encrypted).toBe(4);
    for (const r of table) {
      for (const c of ["jwt_access_token", "jwt_id_token", "refresh_token"]) {
        if (r[c] !== null) expect(r[c]).toMatch(/^v1:/);
      }
    }
    expect(crypto1554.decryptToken(table[0].refresh_token, "u1")).toBe("rt-a");
    expect(crypto1554.decryptToken(table[1].refresh_token, "u2")).toBe("rt-b");

    const snapshot = JSON.stringify(table);
    const second = await backfill.backfillSessionTokenEncryption(db, {
      batchSize: 1,
    });
    expect(second).toEqual({ scanned: 0, encrypted: 0 });
    expect(JSON.stringify(table)).toBe(snapshot);
  });

  it("skips values that already carry the envelope prefix", async () => {
    const table = mk();
    table[0].refresh_token = crypto1554.encryptToken("rt-a", "u1");
    const before = table[0].refresh_token;
    await backfill.backfillSessionTokenEncryption(fakeBackfillDb(table));
    expect(table[0].refresh_token).toBe(before);
  });

  it("refuses before touching any row when the key is missing", async () => {
    delete process.env[KEY_VAR];
    const db = fakeBackfillDb(mk());
    await expect(
      backfill.backfillSessionTokenEncryption(db),
    ).rejects.toMatchObject({
      code: "KEY_MISSING",
    });
    expect(db.query).not.toHaveBeenCalled();
  });
});
