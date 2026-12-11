-- Migration: 032_drop_user_sessions_session_token.sql
-- Issue #1553 (drop half): migration 031 added session_token_hash and made
-- it the lookup key. After the hash has been the only lookup for a release
-- and every row has both columns populated, drop the plaintext column and
-- its supporting index/constraint. After this migration user_sessions stores
-- only the hash; a database read can no longer yield a usable session token.
--
-- Safety guards:
-- 1. Refuse to run if any row still has a non-null session_token without a
--    matching hash. That state would mean data we are about to lose with no
--    replacement, so we stop and let an operator decide.
-- 2. Drop the legacy UNIQUE constraint and any index on session_token before
--    dropping the column itself, so neither leaves an unusable leftover.
-- 3. Idempotent: every step checks the current state first, so running it on
--    a database that has already been migrated (or on one that never had the
--    column) changes nothing.
DO $migration$
DECLARE
  has_column BOOLEAN;
  missing_backfill INTEGER;
  rec RECORD;
BEGIN
  IF to_regclass('public.user_sessions') IS NULL THEN
    RETURN;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'user_sessions'
      AND column_name = 'session_token'
  ) INTO has_column;

  IF NOT has_column THEN
    RETURN;
  END IF;

  -- 1. Backfill safety: every row with a plaintext token must already have
  -- a hash. If any row does not, abort before we destroy the data.
  SELECT COUNT(*) INTO missing_backfill
    FROM public.user_sessions
   WHERE session_token IS NOT NULL
     AND session_token_hash IS NULL;

  IF missing_backfill > 0 THEN
    RAISE EXCEPTION
      'user_sessions has % row(s) with session_token but no session_token_hash; resolve by hand before migration 032 (re-run 031 to backfill, or hash the missing rows directly)',
      missing_backfill;
  END IF;

  -- 2. Drop any index whose definition references the session_token column.
  -- The legacy schemas created either idx_user_sessions_session_token
  -- (schema-auth.pg.sql) or idx_user_sessions_token (schema.pg.sql); an
  -- operator may also have named it differently.
  FOR rec IN
    SELECT indexname FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'user_sessions'
      AND indexdef LIKE '%session_token%'
      AND indexdef NOT LIKE '%session_token_hash%'
  LOOP
    EXECUTE format('DROP INDEX IF EXISTS public.%I', rec.indexname);
  END LOOP;

  -- 3. Drop the UNIQUE constraint attached to the column. The query is
  -- name-agnostic: it matches any UNIQUE constraint whose definition starts
  -- with `UNIQUE (session_token)` and drops the constraint by name.
  FOR rec IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'public.user_sessions'::regclass
      AND contype = 'u'
      AND pg_get_constraintdef(oid) LIKE 'UNIQUE (session_token)%'
  LOOP
    EXECUTE format(
      'ALTER TABLE public.user_sessions DROP CONSTRAINT %I',
      rec.conname
    );
  END LOOP;

  -- 4. Drop the column. IF EXISTS makes the whole block safe to re-run.
  ALTER TABLE public.user_sessions DROP COLUMN IF EXISTS session_token;
END
$migration$;
