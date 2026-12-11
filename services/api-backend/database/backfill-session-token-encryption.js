import {
  IDP_TOKEN_COLUMNS,
  encryptToken,
  getEncryptionKey,
  isEncrypted,
} from '../utils/token-crypto.js';

/**
 * Encrypt existing plaintext jwt_access_token, jwt_id_token and refresh_token
 * values in user_sessions in place (#1554).
 *
 * Why this is not a numbered .sql migration: AES-GCM is not available in
 * pgcrypto and the key must never reach the database, so the work happens in
 * the app. The server runs this after the SQL migrations and before it serves
 * traffic.
 *
 * - Idempotent: values already starting with "v1:" are skipped, so running it
 *   twice never double-encrypts. (A legacy plaintext token that itself begins
 *   with "v1:" would be skipped too; IdP tokens are JWTs or opaque strings.)
 * - Each column is updated with a compare-and-set on the old value, so a
 *   concurrent write of a fresh (already encrypted) value is not overwritten.
 * - NOT reversible without SESSION_TOKEN_ENC_KEY: losing or changing the key
 *   makes the stored tokens unreadable. Users then sign in again, which
 *   writes new tokens.
 * - Fails closed: with a missing or invalid key it throws before touching
 *   any row.
 *
 * @param {{query: Function}} db pg pool or client
 * @returns {Promise<{scanned: number, encrypted: number}>}
 */
export async function backfillSessionTokenEncryption(
  db,
  { env = process.env, batchSize = 500, logger = null } = {},
) {
  getEncryptionKey(env); // throws KEY_MISSING / KEY_INVALID before any write

  const select = `SELECT id, user_id, ${IDP_TOKEN_COLUMNS.join(', ')}
    FROM user_sessions
    WHERE id > $1
      AND (${IDP_TOKEN_COLUMNS.map(
        (c) => `(${c} IS NOT NULL AND ${c} NOT LIKE 'v1:%')`,
      ).join(' OR ')})
    ORDER BY id
    LIMIT $2`;

  let lastId = '00000000-0000-0000-0000-000000000000';
  let scanned = 0;
  let encrypted = 0;

  for (;;) {
    const { rows } = await db.query(select, [lastId, batchSize]);
    if (rows.length === 0) {
      break;
    }
    for (const row of rows) {
      scanned += 1;
      lastId = row.id;
      for (const column of IDP_TOKEN_COLUMNS) {
        const value = row[column];
        if (value === null || value === undefined || isEncrypted(value)) {
          continue;
        }
        const result = await db.query(
          `UPDATE user_sessions SET ${column} = $1 WHERE id = $2 AND ${column} = $3`,
          [encryptToken(value, row.user_id, env), row.id, value],
        );
        encrypted += result?.rowCount ?? 0;
      }
    }
    if (rows.length < batchSize) {
      break;
    }
  }

  if (logger) {
    logger.info('Session IdP token backfill finished', { scanned, encrypted });
  }
  return { scanned, encrypted };
}
