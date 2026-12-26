\set ON_ERROR_STOP on
-- This database is a disposable CI fixture, never a Supabase project.
-- The prerequisites model only the objects touched by V16.49.
DO $$ BEGIN
 IF current_database() <> 'academy_ci' THEN RAISE EXCEPTION 'Use only the disposable academy_ci database'; END IF;
END $$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
GRANT USAGE ON SCHEMA auth TO authenticated, anon, service_role;
CREATE SCHEMA academy_arena_online;
CREATE TABLE academy_arena_online.challenges (id int PRIMARY KEY, map text NOT NULL);
CREATE TABLE academy_arena_online.rooms (id int PRIMARY KEY, map text NOT NULL);
CREATE SCHEMA academy_path_private;
CREATE TABLE academy_path_private.cr_bank (id int PRIMARY KEY, quest_id int NOT NULL);
CREATE TABLE academy_path_private.cr_item (id int PRIMARY KEY, bank_id int NOT NULL);
CREATE TABLE academy_path_private.quest_run (id int PRIMARY KEY, quest_id int NOT NULL);
CREATE TABLE public.academy_profiles (id uuid PRIMARY KEY, updated_by uuid);
CREATE TABLE public.asesores (id uuid PRIMARY KEY, email text NOT NULL, xp int NOT NULL, streak int NOT NULL, progress jsonb NOT NULL DEFAULT '{}');
CREATE TABLE public.advisor_progress (id uuid PRIMARY KEY, xp int NOT NULL, streak int NOT NULL);
ALTER TABLE public.asesores ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asesores TO authenticated;
CREATE POLICY academy_own_profile ON public.asesores FOR ALL TO authenticated USING (id = (SELECT auth.uid())) WITH CHECK(id=(SELECT auth.uid()) AND lower(trim(email))=lower(trim((SELECT auth.jwt()->>'email'))));
CREATE FUNCTION public.prevent_xp_decrease() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF NEW.xp IS NULL OR NEW.xp < OLD.xp THEN NEW.xp := OLD.xp; END IF; RETURN NEW; END; $$;
CREATE FUNCTION public.prevent_streak_decrease() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN IF NEW.streak IS NULL OR NEW.streak < OLD.streak THEN NEW.streak := OLD.streak; END IF; RETURN NEW; END; $$;
CREATE TRIGGER xp_guard BEFORE UPDATE ON public.advisor_progress FOR EACH ROW EXECUTE FUNCTION public.prevent_xp_decrease();
CREATE TRIGGER streak_guard BEFORE UPDATE ON public.advisor_progress FOR EACH ROW EXECUTE FUNCTION public.prevent_streak_decrease();
INSERT INTO public.asesores VALUES
 ('00000000-0000-0000-0000-000000000001','a@example.invalid',835,18,'{"ollie":"rana","medals":["uno"],"path":[1,2,3]}'),
 ('00000000-0000-0000-0000-000000000002','b@example.invalid',400,9,'{"ollie":"clasico","medals":["dos"]}');
INSERT INTO public.advisor_progress SELECT id,xp,streak FROM public.asesores;
INSERT INTO academy_arena_online.challenges VALUES(1,'demo');
INSERT INTO academy_arena_online.rooms VALUES(1,'demo');
INSERT INTO academy_path_private.cr_bank VALUES(1,2);
INSERT INTO academy_path_private.cr_item VALUES(1,1);
INSERT INTO academy_path_private.quest_run VALUES(1,2);
INSERT INTO public.academy_profiles SELECT id,id FROM public.asesores;
CREATE TEMP TABLE before_profiles AS TABLE public.asesores;
CREATE TEMP TABLE before_progress AS TABLE public.advisor_progress;
BEGIN;
\ir ../supabase/release/v1649.sql
COMMIT;
-- Idempotence of the migration itself.
BEGIN;
\ir ../supabase/release/v1649.sql
COMMIT;
DO $$ BEGIN
 ASSERT NOT EXISTS((SELECT * FROM public.asesores EXCEPT SELECT * FROM before_profiles) UNION ALL (SELECT * FROM before_profiles EXCEPT SELECT * FROM public.asesores)), 'profiles changed during migration';
 ASSERT NOT EXISTS((SELECT * FROM public.advisor_progress EXCEPT SELECT * FROM before_progress) UNION ALL (SELECT * FROM before_progress EXCEPT SELECT * FROM public.advisor_progress)), 'progress changed during migration';
 ASSERT (SELECT count(*) FROM pg_indexes WHERE indexname IN ('academy_challenges_map_idx','academy_rooms_map_idx','academy_cr_bank_quest_idx','academy_cr_item_bank_idx','academy_quest_run_quest_idx','academy_profiles_updated_by_idx'))=6,'index missing';
 ASSERT NOT has_function_privilege('anon','public.academy_ai_rate_limit(uuid)','EXECUTE');
 ASSERT NOT has_function_privilege('authenticated','public.academy_ai_rate_limit(uuid)','EXECUTE');
 ASSERT has_function_privilege('service_role','public.academy_ai_rate_limit(uuid)','EXECUTE');
 ASSERT NOT has_schema_privilege('authenticated','academy_security_private','USAGE');
 ASSERT (SELECT relrowsecurity FROM pg_class WHERE oid='academy_security_private.ai_rate'::regclass);
END $$;
UPDATE public.advisor_progress SET xp=1,streak=1 WHERE id='00000000-0000-0000-0000-000000000001';
DO $$ BEGIN ASSERT (SELECT xp=835 AND streak=18 FROM public.advisor_progress WHERE id='00000000-0000-0000-0000-000000000001'); END $$;
SET ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000000001","email":"a@example.invalid"}',false);
DO $$
DECLARE affected int;
BEGIN
 ASSERT (SELECT count(*) FROM public.asesores)=1,'RLS exposed another profile';
 UPDATE public.asesores SET xp=9999 WHERE id='00000000-0000-0000-0000-000000000002';
 GET DIAGNOSTICS affected=ROW_COUNT; ASSERT affected=0;
 BEGIN
  UPDATE public.asesores SET email='other@example.invalid' WHERE id='00000000-0000-0000-0000-000000000001';
  RAISE EXCEPTION 'unauthorized email change accepted';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.academy_ai_rate_limit('00000000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'rate limiter accessible to authenticated';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
SET ROLE service_role;
DO $$
DECLARE u uuid := '00000000-0000-0000-0000-000000000001'; i integer;
BEGIN
 ASSERT NOT public.academy_ai_rate_limit(NULL);
 FOR i IN 1..24 LOOP ASSERT public.academy_ai_rate_limit(u),'legitimate call denied early'; END LOOP;
 ASSERT NOT public.academy_ai_rate_limit(u),'25th call accepted';
 ASSERT NOT public.academy_ai_rate_limit(u),'26th call accepted';
 ASSERT public.academy_ai_rate_limit('00000000-0000-0000-0000-000000000002'),'accounts share rate quota';
 UPDATE academy_security_private.ai_rate SET window_start=clock_timestamp()-interval '61 seconds' WHERE uid=u;
 ASSERT public.academy_ai_rate_limit(u),'rate did not reset';
END $$;
-- Synthetic identity cardinality: creates 3,000 temporary identities; not a concurrent-load benchmark.
DO $$ DECLARE n int; BEGIN
 SELECT count(*) FILTER (WHERE allowed) INTO n
 FROM (SELECT public.academy_ai_rate_limit(md5('academy-ci-'||i::text)::uuid) AS allowed FROM generate_series(1,3000) i) q;
 ASSERT n=3000,'independent synthetic identities denied';
END $$;
RESET ROLE;
DO $$ BEGIN
 ASSERT NOT EXISTS((SELECT * FROM public.asesores EXCEPT SELECT * FROM before_profiles) UNION ALL (SELECT * FROM before_profiles EXCEPT SELECT * FROM public.asesores));
 ASSERT NOT EXISTS((SELECT * FROM public.advisor_progress EXCEPT SELECT * FROM before_progress) UNION ALL (SELECT * FROM before_progress EXCEPT SELECT * FROM public.advisor_progress));
END $$;
\echo 'OK: real PostgreSQL 17 fixture; idempotence, unchanged profiles/progress, trigger, RLS, role grants, 24-request limit, separation and reset.'
