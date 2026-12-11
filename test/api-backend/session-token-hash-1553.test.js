/**
 * #1553: user_sessions.session_token is stored as sha256 hex in
 * session_token_hash and looked up by it. Rows without plaintext must work.
 */
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { jest, describe, it, expect, beforeAll, beforeEach } from '@jest/globals';

const sha = (t) => createHash('sha256').update(t).digest('hex');
const TOKEN = 'a'.repeat(64);

// Fake table: row has ONLY the hash, no session_token column at all.
const rows = [
  {
    id: 's1',
    user_id: 'u1',
    session_token_hash: sha(TOKEN),
    expires_at: new Date(Date.now() + 60000).toISOString(),
    is_active: true,
    jwt_id: 'sub-1',
    email: 'a@example.com',
  },
];
const mockDb = { query: jest.fn() };

jest.unstable_mockModule('../../services/api-backend/database/db-pool.js', () => ({
  default: mockDb,
  getPool: jest.fn(() => mockDb),
  closePool: jest.fn(async () => {}),
}));
jest.unstable_mockModule('../../services/api-backend/middleware/auth.js', () => ({
  authenticateJWT: (req, _res, next) => {
    req.user = { sub: 'sub-1' };
    next();
  },
}));
jest.unstable_mockModule('../../services/api-backend/middleware/schema-validation.js', () => ({
  validateSchema: () => (_req, _res, next) => next(),
}));
jest.unstable_mockModule('../../services/api-backend/logger.js', () => ({
  default: { info: jest.fn(), warn: jest.fn(), error: jest.fn(), debug: jest.fn() },
}));

let app;
let request;
let hashToken;

beforeAll(async () => {
  const express = (await import('express')).default;
  const router = (await import('../../services/api-backend/routes/sessions.js')).default;
  ({ hashToken } = await import('../../services/api-backend/utils/token-hash.js'));
  request = (await import('supertest')).default;
  app = express();
  app.use(express.json());
  app.use('/auth/sessions', router);
});

beforeEach(() => {
  mockDb.query.mockReset();
  mockDb.query.mockImplementation(async (sql, params) => {
    if (sql.includes('FROM users u')) return { rows: [{ id: 'u1' }] };
    expect(sql).not.toMatch(/session_token\s*=/); // nothing filters on plaintext
    if (sql.includes('FROM user_sessions s')) {
      const r = rows.find((x) => x.session_token_hash === params[0] && x.user_id === params[1]);
      return { rows: r ? [r] : [] };
    }
    return { rows: [], rowCount: 0 };
  });
});

describe('session lookup by hash (#1553)', () => {
  it('authenticates a row that only has session_token_hash', async () => {
    const res = await request(app)
      .post('/auth/sessions/validate')
      .send({ sessionToken: TOKEN })
      .expect(200);
    // token echoes what the caller presented, not a stored column
    expect(res.body.session.token).toBe(TOKEN);
    expect(res.body.session.id).toBe('s1');
  });

  it('rejects a wrong token', async () => {
    await request(app)
      .post('/auth/sessions/validate')
      .send({ sessionToken: 'b'.repeat(64) })
      .expect(404);
  });

  it('rejects the stored hash presented as a token', async () => {
    await request(app)
      .post('/auth/sessions/validate')
      .send({ sessionToken: sha(TOKEN) })
      .expect(404);
  });

  it('logout and token update also go by hash', async () => {
    await request(app).put('/auth/sessions/tokens').send({ sessionToken: TOKEN }).expect(404);
    const upd = mockDb.query.mock.calls.find(([q]) => q.includes('SET jwt_access_token'));
    expect(upd[1]).toContain(sha(TOKEN));
    expect(upd[1]).not.toContain(TOKEN);
  });
});

describe('hash consistency', () => {
  it('helper equals sha256 hex', () => {
    expect(hashToken(TOKEN)).toBe(sha(TOKEN));
    expect(hashToken(TOKEN)).toMatch(/^[0-9a-f]{64}$/);
  });

  it('migration 031 backfills with the same sha256-hex expression', () => {
    const sql = readFileSync(
      new URL('../../services/api-backend/database/migrations/031_user_sessions_session_token_hash.sql', import.meta.url),
      'utf8',
    );
    // No Postgres in unit tests: assert the exact expression; encode(digest(x,'sha256'),'hex')
    // is lowercase hex sha256, identical to hashToken().
    expect(sql).toMatch(/SET session_token_hash = encode\(digest\(session_token, 'sha256'\), 'hex'\)/);
    expect(sql).toMatch(/CREATE UNIQUE INDEX IF NOT EXISTS idx_user_sessions_session_token_hash/);
  });

  it('migration 032 refuses to run with an incomplete backfill (#1553)', () => {
    const sql = readFileSync(
      new URL('../../services/api-backend/database/migrations/032_drop_user_sessions_session_token.sql', import.meta.url),
      'utf8',
    );
    // Guard: a row with session_token but no session_token_hash means data
    // with no replacement. The migration must raise and refuse to drop the
    // column until the operator hashes the missing rows.
    expect(sql).toMatch(/session_token IS NOT NULL/);
    expect(sql).toMatch(/session_token_hash IS NULL/);
    expect(sql).toMatch(/RAISE EXCEPTION/);
    // The migration drops the column itself; the legacy index and UNIQUE
    // constraint are dropped first so neither is left orphaned.
    expect(sql).toMatch(/DROP INDEX IF EXISTS/);
    expect(sql).toMatch(/DROP CONSTRAINT/);
    expect(sql).toMatch(/DROP COLUMN IF EXISTS session_token/);
    // Idempotent: every step checks state first, so re-running on an
    // already-migrated database changes nothing.
    expect(sql).toMatch(/to_regclass\('public\.user_sessions'\)/);
    expect(sql).toMatch(/column_name = 'session_token'/);
  });

  it('auth-service insert stores only session_token_hash, never the plaintext (#1553)', async () => {
    jest.unstable_mockModule('jwks-rsa', () => ({
      default: () => ({ getSigningKey: jest.fn() }),
    }));
    const { AuthService } = await import('../../services/api-backend/auth/auth-service.js');
    const auth = new AuthService({});
    auth.logger = { info: jest.fn(), warn: jest.fn(), error: jest.fn() };
    auth.resolveUserId = jest.fn(async () => 'user-1');
    auth.cleanupUserSessions = jest.fn();
    auth.runQuery = jest.fn(async () => undefined);

    await auth.createOrUpdateSession(
      { sub: 'sub-1', exp: Math.floor(Date.now() / 1000) + 600 },
      'jwt-1',
      {},
    );

    const [sql, params] = auth.runQuery.mock.calls.find(([q]) => /INSERT INTO user_sessions/.test(q));

    // The hash is the only token-shaped column the INSERT writes.
    expect(sql).toMatch(/session_token_hash/);
    // No plaintext session_token column makes it into the INSERT: the DB
    // only ever sees the hash, so a row read can never yield a usable token.
    expect(sql).not.toMatch(/session_token\s*(?=,|\s*\))/);
    // The hash parameter is a 64-char lowercase hex sha256 of the freshly
    // minted session_token. We don't know the plaintext here, but we can
    // assert the shape.
    const hashParam = params[params.length - 1];
    expect(hashParam).toMatch(/^[0-9a-f]{64}$/);
  });
});

describe('/current keeps the session-token handoff (#1553 regression)', () => {
  it('returns a fresh 64-char hex token, not the bearer JWT or a stored column', async () => {
    const bearer = 'the-callers-jwt-'.padEnd(64, 'x');
    mockDb.query.mockReset();
    const calls = [];
    mockDb.query.mockImplementation(async (sql) => {
      calls.push(sql);
      // The session lookup: the row no longer has a session_token column.
      // Selecting it would be a regression, so refuse to mock it.
      for (const c of calls) {
        expect(c).not.toMatch(/s\.session_token\b/);
      }
      if (sql.includes('u.jwt_id = $1')) {
        return {
          rows: [
            {
              id: 's2',
              expires_at: new Date(Date.now() + 60000).toISOString(),
              is_active: true,
              jwt_id: 'sub-1',
              email: 'a@example.com',
            },
          ],
        };
      }
      return { rows: [], rowCount: 0 };
    });

    const res = await request(app)
      .get('/auth/sessions/current')
      .set('Authorization', `Bearer ${bearer}`)
      .expect(200);

    // 64 lowercase hex chars, generated server-side and not the caller's JWT.
    const token = res.body.session.token;
    expect(token).toMatch(/^[0-9a-f]{64}$/);
    expect(token).not.toBe(bearer);

    // The handler rotated session_token_hash with the new token's hash so
    // later validate / invalidate / sync calls can find this row.
    const update = mockDb.query.mock.calls.find(
      ([q]) => /UPDATE user_sessions/i.test(q) && /session_token_hash/i.test(q),
    );
    expect(update).toBeDefined();
    expect(update[1][0]).toBe(sha(token));
    expect(update[1][1]).toBe('s2');
  });
});
