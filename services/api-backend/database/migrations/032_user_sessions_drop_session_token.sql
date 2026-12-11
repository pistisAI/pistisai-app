-- #1553 drop half: session_token is no longer read, written, or needed once
-- every code path uses session_token_hash (#1555). Remove the plaintext column
-- and its index so a row read (SQL injection, pg_dump, replica theft, log
-- line carrying the row) yields no value that can be presented as a session
-- token.
--
-- Prerequisites before running this migration:
--   * 031_user_sessions_session_token_hash.sql has been applied on every
--     node, and the application has been running on a build that does not
--     SELECT or INSERT session_token (#1555).
--   * Every active session row has a non-NULL session_token_hash. Migration
--     031 backfilled it; this migration asserts that as a safety net.
--
-- ROLLBACK: a rollback that restores the column cannot recover the plaintext
-- values (this migration drops them). The only recovery is "every logged-in
-- user logs in again", which is the intended outcome.
--
-- Side effects:
--   * /auth/sessions/current no longer reads session_token; it generates a
--     fresh session token, stores its hash, returns plaintext to the caller.
--     Each call rotates the session token (a security improvement: a token
--     captured from a prior response is invalidated on the next /current).
--   * auth-service no longer inserts session_token.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM user_sessions WHERE session_token_hash IS NULL
  ) THEN
    RAISE EXCEPTION
      '032: cannot drop session_token; some rows have NULL session_token_hash. '
      'Re-run 031 first or backfill manually.';
  END IF;
END $$;

DROP INDEX IF EXISTS idx_user_sessions_session_token;

ALTER TABLE user_sessions DROP COLUMN IF EXISTS session_token;

ALTER TABLE user_sessions
  ALTER COLUMN session_token_hash SET NOT NULL;
