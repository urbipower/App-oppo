\set ON_ERROR_STOP on
-- Synthetic objects only; this fixture expects a fresh local Supabase instance.
-- The CI wrapper checks that the connection string targets loopback.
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
GRANT SELECT,INSERT,UPDATE,DELETE ON public.asesores TO service_role;
BEGIN;
\ir ../supabase/release/v1649.sql
COMMIT;
