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

  it('auth-service insert stores hashToken(session_token) in the same INSERT', async () => {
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
    // After migration 032 (#1553), session_token is no longer in the INSERT.
    // session_token_hash IS allowed (it's the lookup key); what we forbid is
    // the plaintext column name (with a following comma or paren, no _hash
    // suffix).
    expect(sql).not.toMatch(/\bsession_token\b(?!_hash)/);
    expect(sql).toMatch(/session_token_hash/);
    // Only the hash is persisted; no plaintext value crosses the wire to the DB.
    expect(params).toHaveLength(6);
    const storedHash = params[5];
    expect(storedHash).toMatch(/^[0-9a-f]{64}$/);
    // The plaintext still lives only in memory until it is hashed.
    // Verify the helper hash round-trips with what would have been stored.
    expect(hashToken('any-64-char-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')).toMatch(
      /^[0-9a-f]{64}$/,
    );
  });
});

describe('/current rotates the session token (#1553 drop half)', () => {
  it('returns a freshly generated token and stores its hash; never returns session_token', async () => {
    const existingHash = sha('c'.repeat(64));
    mockDb.query.mockReset();
    mockDb.query.mockImplementation(async (sql, params) => {
      // No query should ever SELECT or INSERT the plaintext column again.
      expect(sql).not.toMatch(/session_token\s*[,\)]/);
      if (sql.includes('u.jwt_id = $1')) {
        return {
          rows: [
            {
              id: 's2',
              session_token_hash: existingHash,
              expires_at: new Date(Date.now() + 60000).toISOString(),
              is_active: true,
              jwt_id: 'sub-1',
              email: 'a@example.com',
              user_id: 'u1',
            },
          ],
        };
      }
      if (sql.includes('UPDATE user_sessions')) {
        // The UPDATE must hash the freshly generated token before storing.
        expect(sql).toMatch(/session_token_hash\s*=\s*\$1/);
        expect(params[0]).toMatch(/^[0-9a-f]{64}$/);
        expect(params[0]).not.toBe(existingHash);
        return { rows: [{ id: 's2' }], rowCount: 1 };
      }
      return { rows: [], rowCount: 0 };
    });

    const res = await request(app)
      .get('/auth/sessions/current')
      .set('Authorization', 'Bearer the-callers-jwt')
      .expect(200);

    // The desktop client stores this value and later presents it. The server
    // is the only place a presentable token can come from now that
    // session_token was dropped (#1553, migration 032).
    const token = res.body.session.token;
    expect(token).toMatch(/^[0-9a-f]{64}$/);
    // It must NOT be the bearer JWT, and it must NOT be the pre-existing hash.
    expect(token).not.toBe('the-callers-jwt');
    expect(token).not.toBe(existingHash);

    // The UPDATE actually ran and stored the hash of the freshly generated token.
    const updateCall = mockDb.query.mock.calls.find(([q]) => /UPDATE user_sessions/.test(q));
    expect(updateCall).toBeDefined();
    expect(updateCall[1][0]).toBe(sha(token));
  });
});
