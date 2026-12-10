import crypto from 'node:crypto';

/**
 * Hex SHA-256 of a token. Used for user_sessions.jwt_token_hash and
 * user_sessions.session_token_hash (#1553). No salt: session tokens are 64-char
 * CSPRNG values, so a fast unsalted hash is sufficient and keeps the column
 * usable as an equality lookup key. Migration 031 backfills with the SQL
 * equivalent encode(digest(session_token, 'sha256'), 'hex').
 */
export function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}
