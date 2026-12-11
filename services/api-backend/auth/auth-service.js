/**
 * @fileoverview Authentication Service for Pistisai Tunnel
 * Handles JWT validation, session management, and role-based access control
 * Identity is Cloudflare Access. Tokens are RS256 JWTs from the team certs.
 */

import jwt from 'jsonwebtoken';
import crypto from 'crypto';
import jwksClient from 'jwks-rsa';
import { TunnelLogger } from '../utils/logger.js';
import { DatabaseMigratorPG } from '../database/migrate-pg.js';
import { hashToken } from '../utils/token-hash.js';
import { maskEmail, redactSensitiveText } from '../utils/mask-email.js';
import { sanitizeSecurityEventDetails } from '../utils/security-event-details.js';
import { purgeExpiredRecords } from '../services/retention-purge.js';

// Signing keys rotate rarely; keep them long enough that normal traffic
// never waits on a refetch.
const JWKS_CACHE_MAX_AGE_MS = 10 * 60 * 60 * 1000; // 10 hours
// Negative cache for kids the JWKS endpoint did not contain.
const UNKNOWN_KID_TTL_MS = 10 * 60 * 1000; // 10 minutes
const UNKNOWN_KID_CACHE_MAX = 1000;
// A kid is a short opaque identifier (Cloudflare Access uses hex). Anything
// else is rejected before it can trigger a JWKS fetch.
const KID_PATTERN = /^[A-Za-z0-9._~+/=-]{1,128}$/;

/**
 * Cloudflare Access application tokens do not carry Auth0's `email_verified`
 * claim. Access documents `email` as the address the identity provider
 * already verified, and it only mints the token after that authentication.
 * Call this only after the token has been checked (signature, issuer,
 * audience) or for the synthetic development-bypass identity. A missing
 * claim is then treated as verified, so a second Access login for the same
 * address (one-time PIN, then Google) can link to the existing account.
 * An explicit `false` still refuses that link. Do not call this on a
 * payload that has not been validated: `resolveUserId` keeps requiring
 * `email_verified === true`.
 */
export function markAccessEmailVerified(payload) {
  if (!payload || typeof payload !== 'object') {
    return payload;
  }
  if (payload.email_verified !== true && payload.email_verified !== false) {
    payload.email_verified = true;
  }
  return payload;
}

function accessTeamDomain() {
  return (process.env.CF_ACCESS_TEAM_DOMAIN || '')
    .replace(/^https?:\/\//, '')
    .replace(/\/$/, '');
}

/**
 * Authentication service with JWT integration.
 * Uses Cloudflare Access certs for JWT validation (RS256).
 */
export class AuthService {
  constructor(config) {
    const teamDomain = accessTeamDomain();
    this.config = {
      ...config,
      CF_ACCESS_TEAM_DOMAIN: teamDomain,
      CF_ACCESS_AUD: process.env.CF_ACCESS_AUD || '',
      JWKS_URI: teamDomain ? `https://${teamDomain}/cdn-cgi/access/certs` : '',
      SESSION_TIMEOUT: parseInt(process.env.SESSION_TIMEOUT) || 3600000, // 1 hour
      MAX_SESSIONS_PER_USER: parseInt(process.env.MAX_SESSIONS_PER_USER) || 5,
    };

    this.logger = new TunnelLogger('auth-service');
    this.authDbMigrator = config.authDbMigrator || null;
    this.mainDbMigrator = config.dbMigrator || null;

    // Dev bypass token: only active when NODE_ENV is exactly 'development'
    // AND DEV_BYPASS_TOKEN is explicitly set. An unset, 'test', 'staging' or
    // misspelled NODE_ENV keeps it off (#895). No hardcoded fallback — a
    // known literal in source would be a trivial auth bypass.
    if (process.env.NODE_ENV === 'development') {
      const configured = process.env.DEV_BYPASS_TOKEN;
      this.devBypassToken =
        typeof configured === 'string' && configured.length > 0
          ? configured
          : null;
    } else {
      this.devBypassToken = null;
    }

    if (this.authDbMigrator) {
      this.db = this.authDbMigrator;
    } else if (this.mainDbMigrator) {
      this.db = this.mainDbMigrator;
    } else {
      this.db = new DatabaseMigratorPG();
    }

    this.initialized = false;

    // Known signing keys are served from the cache, which sits in front of
    // the rate limiter, so only cache misses count against the fetch budget.
    this.jwksClient = this.config.JWKS_URI
      ? jwksClient({
          jwksUri: this.config.JWKS_URI,
          cache: true,
          cacheMaxEntries: 5,
          cacheMaxAge: JWKS_CACHE_MAX_AGE_MS,
          rateLimit: true,
          jwksRequestsPerMinute: 10,
        })
      : null;

    // kids the JWKS endpoint did not contain, so repeated tokens carrying an
    // unknown kid do not trigger a fetch each time.
    this.unknownKids = new Map();
  }

  /**
   * True when kid was recently looked up and not found in the JWKS.
   */
  isKnownUnknownKid(kid) {
    const expiresAt = this.unknownKids.get(kid);
    if (expiresAt === undefined) {
      return false;
    }
    if (expiresAt <= Date.now()) {
      this.unknownKids.delete(kid);
      return false;
    }
    return true;
  }

  rememberUnknownKid(kid) {
    this.unknownKids.delete(kid);
    while (this.unknownKids.size >= UNKNOWN_KID_CACHE_MAX) {
      // Map keeps insertion order: drop the oldest entry.
      this.unknownKids.delete(this.unknownKids.keys().next().value);
    }
    this.unknownKids.set(kid, Date.now() + UNKNOWN_KID_TTL_MS);
  }

  /**
   * Returns true when the provided token matches the configured dev bypass token.
   * The bypass is only active when NODE_ENV === 'development'.
   */
  isDevBypassToken(token) {
    if (!this.devBypassToken || !token) {
      return false;
    }
    return token === this.devBypassToken;
  }

  /**
   * Initialize authentication service
   */
  async initialize() {
    if (this.initialized) {
      return;
    }

    try {
      if (!this.authDbMigrator && !this.mainDbMigrator) {
        await this.db.initialize();
      }
      this.initialized = true;

      this.logger.info(
        'Authentication service initialized (Cloudflare Access RS256)',
      );

      this.startSessionCleanup();
    } catch (error) {
      this.logger.error('Failed to initialize authentication service', {
        error: redactSensitiveText(error.message),
      });
      throw error;
    }
  }

  /**
   * Helper to execute queries on Postgres
   */
  async runQuery(sql, params = [], type = 'all') {
    const pgSql = sql.replace(/\?/g, (_, offset) => {
      const beforeSql = sql.substring(0, offset);
      const singleQuoteCount = (beforeSql.match(/'/g) || []).filter((_, i) => {
        if (i > 0 && beforeSql[i - 1] === '\\') {
          return false;
        }
        return true;
      }).length;
      if (singleQuoteCount % 2 === 1) {
        return '?';
      }
      const beforeReplaced = sql.substring(0, offset).replace(/\?/g, (_, o) => {
        const b = sql.substring(0, o);
        const sqc = (b.match(/'/g) || []).filter((_, i) => {
          if (i > 0 && b[i - 1] === '\\') {
            return false;
          }
          return true;
        }).length;
        return sqc % 2 === 0 ? 1 : 0;
      }).length;
      return `$${beforeReplaced + 1}`;
    });

    let finalSql = pgSql;
    if (
      type === 'run' &&
      sql.trim().toUpperCase().startsWith('INSERT') &&
      !sql.trim().toUpperCase().includes('RETURNING')
    ) {
      finalSql += ' RETURNING id';
    }

    try {
      const result = await this.db.pool.query(finalSql, params);

      if (type === 'run') {
        return {
          lastID: result.rows.length > 0 ? result.rows[0].id : null,
          changes: result.rowCount,
          rows: result.rows,
        };
      } else if (type === 'get') {
        return result.rows[0];
      } else {
        return result.rows;
      }
    } catch (err) {
      if (err.code === '23505') {
        const wrapper = new Error('UNIQUE constraint failed: ' + err.detail);
        wrapper.code = 'UNIQUE_VIOLATION';
        throw wrapper;
      }
      throw err;
    }
  }

  assertAccessAudience(payload) {
    const expected = this.config.CF_ACCESS_AUD;
    if (!expected) {
      // Fail closed: without an expected audience, any application in the
      // same Cloudflare Access team would be accepted (#806).
      throw new Error('Cloudflare Access audience is not configured');
    }
    const aud = payload?.aud;
    const matches = Array.isArray(aud)
      ? aud.includes(expected)
      : aud === expected;
    if (!matches) {
      throw new Error('Cloudflare Access audience mismatch');
    }
  }

  /**
   * Get signing key from JWKS
   */
  getKey(header, callback) {
    if (!this.jwksClient) {
      callback(new Error('Cloudflare Access is not configured'));
      return;
    }
    const kid = header?.kid;
    if (typeof kid !== 'string' || !KID_PATTERN.test(kid)) {
      callback(new Error('Token key id (kid) is missing or malformed'));
      return;
    }
    if (this.isKnownUnknownKid(kid)) {
      callback(new Error('Unknown token signing key'));
      return;
    }
    this.jwksClient.getSigningKey(kid, (err, key) => {
      if (err) {
        if (err.name === 'SigningKeyNotFoundError') {
          this.rememberUnknownKid(kid);
        }
        callback(err);
        return;
      }
      const signingKey = key.getPublicKey();
      callback(null, signingKey);
    });
  }

  /**
   * Check if a token is valid and active in the database
   */
  async isTokenActive(userId, token) {
    const tokenHash = this.hashToken(token);
    try {
      const session = await this.runQuery(
        'SELECT is_active FROM user_sessions WHERE user_id = $1 AND jwt_token_hash = $2',
        [userId, tokenHash],
        'get',
      );

      if (session) {
        return session.is_active === true;
      }

      return false;
    } catch (error) {
      this.logger.error('Failed to check token status', {
        userId,
        error: redactSensitiveText(error.message),
      });
      return false;
    }
  }

  /**
   * Synchronize session state from a validated JWT
   */
  async syncSession(tokenPayload, token, req) {
    return this.createOrUpdateSession(tokenPayload, token, req);
  }

  /**
   * Validate a Cloudflare Access JWT.
   * Access JWTs: iss is the team host, aud is the application audience.
   */
  async validateToken(token, req = {}, preValidatedPayload = null) {
    let resolvedUserId = null;
    try {
      let payload;

      if (preValidatedPayload) {
        this.logger.info('Using pre-validated token payload');
        payload = preValidatedPayload;
      } else if (this.isDevBypassToken(token)) {
        this.logger.info('Using dev bypass token');
        payload = {
          iss: this.config.CF_ACCESS_TEAM_DOMAIN
            ? `https://${this.config.CF_ACCESS_TEAM_DOMAIN}`
            : 'cloudflare-access',
          sub: '00000000-0000-0000-0000-000000000000',
          aud: this.config.CF_ACCESS_AUD,
          email: '<EMAIL>',
          name: 'Dev User',
          nickname: 'dev-user',
          exp: Math.floor(Date.now() / 1000) + 3600 * 24 * 365,
          iat: Math.floor(Date.now() / 1000),
          role: 'authenticated',
          app_metadata: { role: 'admin' },
          user_metadata: { name: 'Dev User', nickname: 'dev-user' },
          scope: 'openid profile email admin',
        };
      } else {
        const decoded = jwt.decode(token, { complete: true });
        if (!decoded || !decoded.header) {
          throw new Error('Invalid token structure');
        }

        const alg = decoded.header.alg;
        this.logger.info(`Starting token validation (Alg: ${alg})`);

        payload = await new Promise((resolve, reject) => {
          jwt.verify(
            token,
            this.getKey.bind(this),
            {
              algorithms: ['RS256'],
              issuer: this.config.CF_ACCESS_TEAM_DOMAIN
                ? `https://${this.config.CF_ACCESS_TEAM_DOMAIN}`
                : undefined,
              audience: this.config.CF_ACCESS_AUD || undefined,
            },
            (err, decodedToken) => {
              if (err) {
                reject(err);
              } else {
                resolve(decodedToken);
              }
            },
          );
        });

        this.assertAccessAudience(payload);
        this.logger.info('Token verification successful');
      }

      // The payload is trusted at this point: pre-validated, development
      // bypass, or a signature-checked Access JWT. Access omits
      // email_verified; set it before account linking (#895).
      markAccessEmailVerified(payload);

      // Reject suspended accounts before creating/updating a session (#847)
      const userId = await this.resolveUserId(payload.sub, payload);
      resolvedUserId = userId;
      const userStatus = await this.runQuery(
        'SELECT is_suspended FROM users WHERE id = $1',
        [userId],
        'get',
      );
      if (userStatus?.is_suspended) {
        this.logger.warn('Suspended account rejected during token validation', {
          userId,
          ip: req.ip,
        });
        await this.logSecurityEvent('account_suspended_access_attempt', {
          userId,
          ip: req.ip,
          userAgent: req.headers?.['user-agent'],
        });
        return {
          valid: false,
          error: 'Account is suspended',
          code: 'ACCOUNT_SUSPENDED',
        };
      }

      const session = await this.createOrUpdateSession(payload, token, req);

      // A revoked session stays revoked: the same token must not be accepted
      // again (#892). createOrUpdateSession returns the existing row as is.
      if (session && session.is_active === false) {
        this.logger.warn('Revoked session rejected during token validation', {
          userId,
          sessionId: session.id,
        });
        return {
          valid: false,
          error: 'Session has been revoked',
          code: 'SESSION_REVOKED',
        };
      }

      this.logger.info('Token validated successfully', {
        userId: payload.sub,
        sessionId: session.id,
      });

      return {
        valid: true,
        payload: payload,
        session: session,
      };
    } catch (error) {
      this.logger.warn(
        `Token validation failed: ${redactSensitiveText(error.message)}`,
        {
          error: redactSensitiveText(error.message),
          ip: req.ip,
        },
      );

      await this.logSecurityEvent('token_validation_failure', {
        error: error.message,
        ip: req.ip,
        userAgent: req.headers?.['user-agent'],
        // Only set once the account is known, so hard delete can find the row.
        ...(resolvedUserId ? { userId: resolvedUserId } : {}),
      });

      return {
        valid: false,
        error: error.message,
        code: error.code,
      };
    }
  }

  /**
   * Validate JWT token for WebSocket connections
   */
  async validateTokenForWebSocket(token) {
    try {
      if (this.isDevBypassToken(token)) {
        this.logger.info(
          'Bypassing WebSocket token verification for dev token',
        );
        return markAccessEmailVerified({
          iss: this.config.CF_ACCESS_TEAM_DOMAIN
            ? `https://${this.config.CF_ACCESS_TEAM_DOMAIN}`
            : 'cloudflare-access',
          sub: '00000000-0000-0000-0000-000000000000',
          aud: this.config.CF_ACCESS_AUD,
          email: '<EMAIL>',
          name: 'Dev User',
          nickname: 'dev-user',
          exp: Math.floor(Date.now() / 1000) + 3600 * 24 * 365,
          iat: Math.floor(Date.now() / 1000),
          role: 'authenticated',
          app_metadata: { role: 'admin' },
          user_metadata: { name: 'Dev User', nickname: 'dev-user' },
          scope: 'openid profile email admin',
        });
      }

      const decoded = jwt.decode(token, { complete: true });
      if (!decoded || !decoded.header) {
        throw new Error('Invalid token structure');
      }

      const verified = await new Promise((resolve, reject) => {
        jwt.verify(
          token,
          this.getKey.bind(this),
          {
            algorithms: ['RS256'],
            issuer: this.config.CF_ACCESS_TEAM_DOMAIN
              ? `https://${this.config.CF_ACCESS_TEAM_DOMAIN}`
              : undefined,
            audience: this.config.CF_ACCESS_AUD || undefined,
          },
          (err, decodedToken) => {
            if (err) {
              reject(err);
            } else {
              resolve(decodedToken);
            }
          },
        );
      });

      this.assertAccessAudience(verified);
      markAccessEmailVerified(verified);
      await this.assertAccountUsable(verified, token);
      this.logger.info('WebSocket token verification successful', {
        userId: verified.sub,
        exp: verified.exp,
      });

      return verified;
    } catch (error) {
      this.logger.warn('WebSocket token validation failed', {
        error: redactSensitiveText(error.message),
      });

      throw error;
    }
  }

  /**
   * Refuse a verified token when its account is suspended or its session was
   * revoked. Used where no session row is created, such as WebSocket upgrades,
   * so these paths apply the same rules as validateToken (#893).
   */
  async assertAccountUsable(payload, token) {
    const userId = await this.resolveUserId(payload.sub, payload);
    const status = await this.runQuery(
      'SELECT is_suspended FROM users WHERE id = $1',
      [userId],
      'get',
    );
    if (status?.is_suspended) {
      await this.logSecurityEvent('account_suspended_access_attempt', {
        userId,
        channel: 'websocket',
      });
      throw new Error('Account is suspended');
    }
    const session = await this.runQuery(
      'SELECT is_active FROM user_sessions WHERE user_id = $1 AND jwt_token_hash = $2',
      [userId, this.hashToken(token)],
      'get',
    );
    if (session && session.is_active === false) {
      throw new Error('Session has been revoked');
    }
  }

  /**
   * Link an Access subject to an internal user without clobbering the primary id.
   */
  async linkAuthSubject(userId, accessSub) {
    await this.runQuery(
      `INSERT INTO user_auth_subjects (subject, user_id)
       VALUES ($1, $2)
       ON CONFLICT (subject) DO UPDATE SET user_id = EXCLUDED.user_id`,
      [accessSub, userId],
      'run',
    );
  }

  /**
   * Resolve internal user ID from a Cloudflare Access subject (`sub`).
   * Same email with a new Access sub (OTP then Google) maps to one user.
   * Never overwrites users.access_subject once set — that would orphan rows keyed
   * by the previous subject. Additional subjects are stored in user_auth_subjects.
   */
  async resolveUserId(accessSub, userInfo = {}) {
    try {
      // 1. Primary subject column
      const existingUser = await this.runQuery(
        'SELECT id FROM users WHERE access_subject = $1',
        [accessSub],
        'get',
      );
      if (existingUser) {
        await this.linkAuthSubject(existingUser.id, accessSub);
        return existingUser.id;
      }

      // 2. Previously linked alternate Access subject
      const bySubject = await this.runQuery(
        'SELECT user_id AS id FROM user_auth_subjects WHERE subject = $1',
        [accessSub],
        'get',
      );
      if (bySubject) {
        return bySubject.id;
      }

      // 3. Same email, different Access sub (OTP / Google / GitHub)
      if (!userInfo.email) {
        this.logger.error('Access userInfo missing email claim', { accessSub });
        throw new Error('Invalid token: missing email claim in userInfo');
      }
      const userEmail = userInfo.email;
      const existingByEmail = await this.runQuery(
        'SELECT id, access_subject FROM users WHERE email = $1',
        [userEmail],
        'get',
      );

      if (existingByEmail) {
        // Require a verified email before linking — otherwise an attacker
        // could claim an unverified address and take over an account.
        if (userInfo.email_verified !== true) {
          this.logger.warn(
            'Refusing email-based account link: email not verified',
            { accessSub, email: maskEmail(userEmail) },
          );
          throw new Error('Cannot link account: email not verified');
        }

        this.logger.info(
          'Found existing user by email; linking Access subject',
          {
            userId: existingByEmail.id,
            email: maskEmail(userEmail),
          },
        );

        // Keep the original access_subject. Only refresh profile fields.
        await this.runQuery(
          `UPDATE users SET
             name = COALESCE($1, name),
             nickname = COALESCE($2, nickname),
             picture = COALESCE($3, picture),
             email_verified = $4,
             locale = COALESCE($5, locale),
             updated_at = NOW()
           WHERE id = $6`,
          [
            userInfo.name,
            userInfo.nickname,
            userInfo.picture,
            userInfo.email_verified || false,
            userInfo.locale,
            existingByEmail.id,
          ],
          'run',
        );
        await this.linkAuthSubject(existingByEmail.id, accessSub);
        return existingByEmail.id;
      }

      // 4. Create new user; first subject becomes access_subject
      this.logger.info('Creating new user record for Access subject', {
        accessSub,
      });

      const newUser = await this.runQuery(
        `INSERT INTO users (access_subject, email, name, nickname, picture, email_verified, locale, created_at, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, NOW(), NOW()) RETURNING id`,
        [
          accessSub,
          userEmail,
          userInfo.name,
          userInfo.nickname,
          userInfo.picture,
          userInfo.email_verified || false,
          userInfo.locale,
        ],
        'run',
      );

      if (newUser && newUser.rows && newUser.rows.length > 0) {
        const userId = newUser.rows[0].id;
        await this.linkAuthSubject(userId, accessSub);
        return userId;
      }

      throw new Error('Failed to create user record');
    } catch (error) {
      this.logger.error('Failed to resolve user ID', {
        accessSub,
        error: redactSensitiveText(error.message),
      });
      throw error;
    }
  }

  /**
   * Create or update user session
   */
  /**
   * Deactivate one of the caller's sessions. The caller is identified by the
   * Access subject and resolved to the internal user id the same way sessions
   * are created, so the lookup matches the rows createOrUpdateSession writes.
   * Returns true when a matching active session was deactivated.
   */
  async revokeSession(accessSub, sessionId, userInfo = {}) {
    const userId = await this.resolveUserId(accessSub, userInfo);
    const result = await this.runQuery(
      'UPDATE user_sessions SET is_active = false WHERE id = $1 AND user_id = $2 AND is_active = true',
      [sessionId, userId],
      'run',
    );
    return (result?.changes ?? 0) > 0;
  }

  /**
   * Deactivate the session that belongs to this exact token (logout).
   * Returns true when an active session was deactivated.
   */
  async revokeSessionByToken(accessSub, token, userInfo = {}) {
    const userId = await this.resolveUserId(accessSub, userInfo);
    const result = await this.runQuery(
      'UPDATE user_sessions SET is_active = false WHERE user_id = $1 AND jwt_token_hash = $2 AND is_active = true',
      [userId, this.hashToken(token)],
      'run',
    );
    return (result?.changes ?? 0) > 0;
  }

  async createOrUpdateSession(tokenPayload, token, req) {
    this.logger.info('Creating/updating session', { tokenType: typeof token });
    const supabaseId = tokenPayload.sub;
    const tokenHash = this.hashToken(token);
    const expiresAt = new Date(tokenPayload.exp * 1000).toISOString();
    const ip = req.ip || req.socket?.remoteAddress;
    const userAgent = req.headers?.['user-agent'];

    try {
      const userId = await this.resolveUserId(supabaseId, tokenPayload);

      const existingSession = await this.runQuery(
        'SELECT * FROM user_sessions WHERE user_id = $1 AND jwt_token_hash = $2',
        [userId, tokenHash],
        'get',
      );

      if (existingSession) {
        await this.runQuery(
          'UPDATE user_sessions SET last_activity = NOW(), expires_at = $1 WHERE id = $2',
          [expiresAt, existingSession.id],
          'run',
        );
        return existingSession;
      }

      await this.cleanupUserSessions(userId);

      // Issue #1553: the API no longer stores the plaintext session_token.
      // We still mint one so /auth/sessions/current can hand a fresh token to
      // the desktop client (see routes/sessions.js), but only its hash is
      // persisted — lookups are by session_token_hash.
      const sessionToken = this.generateSessionId();
      await this.runQuery(
        'INSERT INTO user_sessions (user_id, jwt_token_hash, expires_at, ip_address, user_agent, session_token_hash) ' +
          'VALUES ($1, $2, $3, $4, $5, $6)',
        [userId, tokenHash, expiresAt, ip, userAgent, this.hashToken(sessionToken)],
        'run',
      );

      const newSession = await this.runQuery(
        'SELECT * FROM user_sessions WHERE user_id = $1 AND jwt_token_hash = $2',
        [userId, tokenHash],
        'get',
      );

      return newSession;
    } catch (error) {
      this.logger.error('Failed to create/update session', {
        error: redactSensitiveText(error.message),
        supabaseId,
      });
      throw error;
    }
  }

  /**
   * Clean up expired sessions for a user
   */
  async cleanupUserSessions(userId) {
    try {
      // Keep only the most recent active sessions up to
      // MAX_SESSIONS_PER_USER. Revoked rows (is_active = false) are
      // tombstones: deleting one before it expires would let the same token
      // create a fresh active session again, so they are never trimmed here
      // and only go once expires_at has passed (below).
      await this.runQuery(
        `DELETE FROM user_sessions
         WHERE user_id = $1
         AND is_active = true
         AND id NOT IN (
           SELECT id FROM user_sessions
           WHERE user_id = $1
           AND is_active = true
           ORDER BY last_activity DESC
           LIMIT $2
         )`,
        [userId, this.config.MAX_SESSIONS_PER_USER],
        'run',
      );

      // Also clean up expired sessions
      await this.runQuery(
        'DELETE FROM user_sessions WHERE expires_at < NOW()',
        [],
        'run',
      );
    } catch (error) {
      this.logger.error('Failed to clean up user sessions', {
        userId,
        error: redactSensitiveText(error.message),
      });
    }
  }

  /**
   * Start periodic session cleanup
   */
  startSessionCleanup() {
    setInterval(
      async () => {
        try {
          await this.runQuery(
            'DELETE FROM user_sessions WHERE expires_at < NOW()',
            [],
            'run',
          );
        } catch (error) {
          this.logger.error('Session cleanup failed', {
            error: redactSensitiveText(error.message),
          });
        }
        await this.purgeExpiredAuditRecords();
      },
      15 * 60 * 1000,
    ); // Every 15 minutes
  }

  /**
   * Delete audit-log and security-event rows past the retention period
   * (AUDIT_RETENTION_DAYS, default 90). Runs on the session cleanup timer
   * against the auth database and, when it is a separate database, the main
   * one. Only counts are logged.
   */
  async purgeExpiredAuditRecords() {
    const pools = new Set(
      [this.db?.pool, this.mainDbMigrator?.pool].filter(Boolean),
    );
    for (const pool of pools) {
      try {
        await purgeExpiredRecords(pool, { logger: this.logger });
      } catch (error) {
        this.logger.error('Retention purge failed', {
          error: redactSensitiveText(error.message),
        });
      }
    }
  }

  /**
   * Hash a token for secure storage
   */
  hashToken(token) {
    return hashToken(token);
  }

  /**
   * Generate a unique session ID
   */
  generateSessionId() {
    return crypto.randomBytes(32).toString('hex');
  }

  /**
   * Log a security event
   */
  async logSecurityEvent(eventType, details) {
    const safeDetails = sanitizeSecurityEventDetails(details);
    const ip =
      typeof details?.ip === 'string' && details.ip.length > 0
        ? details.ip
        : null;
    try {
      await this.runQuery(
        `INSERT INTO security_events (event_type, details, ip_address, created_at)
         VALUES ($1, $2::jsonb, $3, NOW())`,
        [eventType, JSON.stringify(safeDetails), ip],
        'run',
      );
    } catch (error) {
      this.logger.error('Failed to log security event', {
        eventType,
        error: redactSensitiveText(error.message),
      });
    }
  }

  /**
   * Verify JWT token (alias for validateToken) - returns promise
   */
  verifyToken(token, req = {}) {
    return this.validateToken(token, req);
  }
}
