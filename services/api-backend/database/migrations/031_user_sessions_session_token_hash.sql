-- user_sessions.session_token was stored in plaintext and used as the lookup
-- key, so a database read exposed live session tokens (#1553). Add
-- session_token_hash = hex(sha256(session_token)) and look sessions up by it.
-- Same hash as utils/token-hash.js (hashToken). pgcrypto is already required
-- by migrations 001 and 003, so the backfill runs in SQL.
-- Dual shape: session_token stays populated and NOT NULL in this migration so
-- old and new app versions can run side by side; nothing filters on it any
-- more. Dropping it is a follow-up migration tracked in #1553.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

ALTER TABLE user_sessions
  ADD COLUMN IF NOT EXISTS session_token_hash TEXT;

UPDATE user_sessions
   SET session_token_hash = encode(digest(session_token, 'sha256'), 'hex')
 WHERE session_token_hash IS NULL
   AND session_token IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_user_sessions_session_token_hash
  ON user_sessions (session_token_hash);
