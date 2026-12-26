-- V16.49: additive only; preserves all users, roles, results and progress.
-- Run in a migration transaction. Abort if waiting for a concurrent schema lock.
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';
CREATE INDEX IF NOT EXISTS academy_challenges_map_idx ON academy_arena_online.challenges(map);
CREATE INDEX IF NOT EXISTS academy_rooms_map_idx ON academy_arena_online.rooms(map);
CREATE INDEX IF NOT EXISTS academy_cr_bank_quest_idx ON academy_path_private.cr_bank(quest_id);
CREATE INDEX IF NOT EXISTS academy_cr_item_bank_idx ON academy_path_private.cr_item(bank_id);
CREATE INDEX IF NOT EXISTS academy_quest_run_quest_idx ON academy_path_private.quest_run(quest_id);
CREATE INDEX IF NOT EXISTS academy_profiles_updated_by_idx ON public.academy_profiles(updated_by);
ALTER FUNCTION public.prevent_xp_decrease() SET search_path TO pg_catalog;
ALTER FUNCTION public.prevent_streak_decrease() SET search_path TO pg_catalog;
-- Preserve the exact identity/role authorization predicate; no RLS relaxation.
ALTER POLICY academy_own_profile ON public.asesores
  USING (id = (SELECT auth.uid()))
  WITH CHECK (id = (SELECT auth.uid()) AND lower(trim(email)) = (SELECT lower(trim(auth.jwt()->>'email'))));
-- One bounded record per verified user; does not store the question, token or response.
CREATE SCHEMA IF NOT EXISTS academy_security_private;
REVOKE ALL ON SCHEMA academy_security_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA academy_security_private TO service_role;
CREATE TABLE IF NOT EXISTS academy_security_private.ai_rate (
  uid uuid PRIMARY KEY,
  window_start timestamptz NOT NULL,
  requests integer NOT NULL CHECK(requests BETWEEN 1 AND 25)
);
ALTER TABLE academy_security_private.ai_rate ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON academy_security_private.ai_rate FROM PUBLIC, anon, authenticated;
GRANT SELECT,INSERT,UPDATE ON academy_security_private.ai_rate TO service_role;
CREATE OR REPLACE FUNCTION public.academy_ai_rate_limit(p_uid uuid)
RETURNS boolean
LANGUAGE plpgsql SECURITY INVOKER SET search_path TO pg_catalog
AS $rate$
DECLARE
  now_v timestamptz := clock_timestamp();
  used integer;
BEGIN
  IF p_uid IS NULL THEN RETURN false; END IF;
  INSERT INTO academy_security_private.ai_rate AS r(uid,window_start,requests)
  VALUES (p_uid, now_v, 1)
  ON CONFLICT(uid) DO UPDATE SET
   window_start = CASE WHEN r.window_start <= now_v - interval '60 seconds' THEN now_v ELSE r.window_start END,
   requests = CASE WHEN r.window_start <= now_v - interval '60 seconds' THEN 1 ELSE least(r.requests+1,25) END
  RETURNING requests INTO used;
  RETURN used <= 24;
END
$rate$;
REVOKE ALL ON FUNCTION public.academy_ai_rate_limit(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.academy_ai_rate_limit(uuid) TO service_role;
