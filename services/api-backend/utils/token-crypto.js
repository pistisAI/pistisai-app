import crypto from 'node:crypto';

/**
 * AES-256-GCM envelope for the identity provider tokens stored in
 * user_sessions (jwt_access_token, jwt_id_token, refresh_token) (#1554).
 *
 * Envelope: "v1:" + base64(nonce[12] || ciphertext || tag[16]).
 * - A fresh random 96-bit nonce is drawn for every value.
 * - The owning user id is the GCM associated data, so a value copied to
 *   another user's row fails authentication.
 * - The key comes from SESSION_TOKEN_ENC_KEY (32 bytes, base64) and is never
 *   stored in the database. Missing or malformed key fails closed.
 * - The "v1:" prefix leaves room for key rotation or another algorithm.
 *
 * Errors carry a code and never the value being processed.
 */
export const ENVELOPE_PREFIX = 'v1:';
export const KEY_ENV_VAR = 'SESSION_TOKEN_ENC_KEY';

const KEY_BYTES = 32;
const NONCE_BYTES = 12;
const TAG_BYTES = 16;
const BASE64_RE = /^[A-Za-z0-9+/]+={0,2}$/;

export class TokenCryptoError extends Error {
  /** @param {'KEY_MISSING'|'KEY_INVALID'|'NOT_ENVELOPE'|'DECRYPT_FAILED'|'USER_ID_MISSING'} code */
  constructor(code, message) {
    super(message);
    this.name = 'TokenCryptoError';
    this.code = code;
  }

  /** True when the key is the problem (503), not the stored value (500). */
  get isKeyProblem() {
    return this.code === 'KEY_MISSING' || this.code === 'KEY_INVALID';
  }
}

/** Returns the 32-byte key or throws KEY_MISSING / KEY_INVALID. */
export function getEncryptionKey(env = process.env) {
  const raw = env[KEY_ENV_VAR];
  if (typeof raw !== 'string' || raw.trim() === '') {
    throw new TokenCryptoError(
      'KEY_MISSING',
      `${KEY_ENV_VAR} is not set; generate one with: openssl rand -base64 32`,
    );
  }
  const text = raw.trim();
  const key = BASE64_RE.test(text) ? Buffer.from(text, 'base64') : null;
  if (!key || key.length !== KEY_BYTES) {
    throw new TokenCryptoError(
      'KEY_INVALID',
      `${KEY_ENV_VAR} must be ${KEY_BYTES} bytes, base64 encoded; generate one with: openssl rand -base64 32`,
    );
  }
  return key;
}

/** True if the value is a v1 envelope string (says nothing about validity). */
export function isEncrypted(value) {
  return typeof value === 'string' && value.startsWith(ENVELOPE_PREFIX);
}

function aadFor(userId) {
  if (userId === null || userId === undefined || String(userId) === '') {
    throw new TokenCryptoError(
      'USER_ID_MISSING',
      'A user id is required as associated data',
    );
  }
  return Buffer.from(String(userId), 'utf8');
}

/**
 * Encrypt a token for the given user. null/undefined stay null (no value, no
 * key needed). Anything else needs a valid key; there is no plaintext path.
 */
export function encryptToken(plaintext, userId, env = process.env) {
  if (plaintext === null || plaintext === undefined) {
    return null;
  }
  const key = getEncryptionKey(env);
  const aad = aadFor(userId);
  const nonce = crypto.randomBytes(NONCE_BYTES);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, nonce, {
    authTagLength: TAG_BYTES,
  });
  cipher.setAAD(aad);
  const ciphertext = Buffer.concat([
    cipher.update(String(plaintext), 'utf8'),
    cipher.final(),
  ]);
  const tag = cipher.getAuthTag();
  return (
    ENVELOPE_PREFIX + Buffer.concat([nonce, ciphertext, tag]).toString('base64')
  );
}

/**
 * Decrypt an envelope for the given user. null/undefined stay null. A value
 * that is not a valid envelope for this user and key throws; ciphertext and
 * legacy plaintext are never returned as if they were the token.
 */
export function decryptToken(envelope, userId, env = process.env) {
  if (envelope === null || envelope === undefined) {
    return null;
  }
  if (!isEncrypted(envelope)) {
    throw new TokenCryptoError(
      'NOT_ENVELOPE',
      'Stored token is not an encrypted v1 envelope (backfill has not run?)',
    );
  }
  const key = getEncryptionKey(env);
  const aad = aadFor(userId);
  const body = envelope.slice(ENVELOPE_PREFIX.length);
  const raw = BASE64_RE.test(body) ? Buffer.from(body, 'base64') : null;
  if (!raw || raw.length < NONCE_BYTES + TAG_BYTES) {
    throw new TokenCryptoError('DECRYPT_FAILED', 'Malformed token envelope');
  }
  const nonce = raw.subarray(0, NONCE_BYTES);
  const tag = raw.subarray(raw.length - TAG_BYTES);
  const ciphertext = raw.subarray(NONCE_BYTES, raw.length - TAG_BYTES);
  try {
    const decipher = crypto.createDecipheriv('aes-256-gcm', key, nonce, {
      authTagLength: TAG_BYTES,
    });
    decipher.setAAD(aad);
    decipher.setAuthTag(tag);
    return Buffer.concat([
      decipher.update(ciphertext),
      decipher.final(),
    ]).toString('utf8');
  } catch {
    throw new TokenCryptoError(
      'DECRYPT_FAILED',
      'Token could not be decrypted (wrong key, wrong user or tampered value)',
    );
  }
}

export const IDP_TOKEN_COLUMNS = Object.freeze([
  'jwt_access_token',
  'jwt_id_token',
  'refresh_token',
]);
