\set ON_ERROR_STOP on
-- Only a fresh disposable database. Never execute against Supabase production.
DO $$ BEGIN IF current_database()<>'academy_ci' THEN RAISE EXCEPTION 'Use only disposable academy_ci'; END IF; END $$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
CREATE TABLE auth.users(id uuid PRIMARY KEY,email text);
CREATE TABLE public.academy_profiles(user_id uuid PRIMARY KEY);
CREATE TABLE public.asesores(id uuid PRIMARY KEY);
CREATE TABLE public.academy_staff(user_id uuid PRIMARY KEY, role text, active boolean, can_activity boolean, can_progress boolean);
CREATE SCHEMA academy_arena_online;
CREATE SCHEMA academy_arena_private;
CREATE FUNCTION academy_arena_private.allowed() RETURNS boolean LANGUAGE sql AS $$ SELECT false $$;
CREATE TABLE academy_arena_online.maps(id text PRIMARY KEY,regions jsonb NOT NULL);
CREATE TABLE academy_arena_online.rooms(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),code text UNIQUE NOT NULL,map text NOT NULL,p1 uuid NOT NULL,p2 uuid,status text DEFAULT 'waiting',state jsonb NOT NULL,created_at timestamptz DEFAULT now(),updated_at timestamptz DEFAULT now());
CREATE TABLE academy_arena_online.challenges(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),sender uuid NOT NULL,recipient uuid NOT NULL,map text NOT NULL,status text DEFAULT 'pending',created_at timestamptz DEFAULT now(),expires_at timestamptz DEFAULT now()+interval '30 minutes',room_id uuid,seen_sender bool DEFAULT false,mode text);
CREATE TABLE academy_arena_online.testers(uid uuid PRIMARY KEY);
CREATE FUNCTION academy_arena_online.member(u uuid) RETURNS boolean LANGUAGE sql AS $$ SELECT EXISTS(SELECT 1 FROM public.academy_profiles WHERE user_id=u) $$;
CREATE FUNCTION academy_arena_online.display_name(u uuid) RETURNS text LANGUAGE sql AS $$ SELECT left(u::text,8) $$;
CREATE FUNCTION academy_arena_online.next_question(s jsonb,p_tier integer,p_previous text DEFAULT '') RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('client_async',true,'id',gen_random_uuid(),'category','ColorOS','q','Pregunta de prueba','opts',jsonb_build_array('Correcta','B','C','D'),'answer',0,'token',gen_random_uuid())
$$;
\ir current/allowed.sql
\ir current/adj.sql
\ir current/area.sql
\ir current/event.sql
\ir current/finish_mode.sql
\ir current/check_mode.sql
\ir current/capture.sql
\ir current/record_answer.sql
\ir current/record_error.sql
\ir current/remember_question.sql
\ir current/duel.sql
\ir current/mode.sql
\ir current/map_mode_allowed.sql
\ir current/question_context.sql
-- Actual live tick; references existing helpers.
\ir current/tick.sql
\ir ../../supabase/migrations/20261226130000_arena_async_v1652.sql
\ir ../../supabase/migrations/20261226140000_arena_rival_directory_v1653.sql
INSERT INTO academy_profiles VALUES ('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002'),('00000000-0000-0000-0000-000000000003');
INSERT INTO academy_arena_online.maps VALUES
 ('cordillera','[{"name":"A","base":"player","neighbors":[1],"area":25,"questions":1},{"name":"B","neighbors":[0,2],"area":25,"questions":1},{"name":"C","neighbors":[1,3],"area":25,"questions":1},{"name":"D","base":"ai","neighbors":[2],"area":25,"questions":1}]'),
 ('estepa','[{"name":"A","base":"player","neighbors":[1],"area":25,"questions":1},{"name":"B","neighbors":[0,2],"area":25,"questions":1},{"name":"C","neighbors":[1,3],"area":25,"questions":1},{"name":"D","base":"ai","neighbors":[2],"area":25,"questions":1}]');
DO $test$
DECLARE a uuid:='00000000-0000-0000-0000-000000000001'; b uuid:='00000000-0000-0000-0000-000000000002'; outsider uuid:='00000000-0000-0000-0000-000000000003';
 x jsonb; y jsonb; rid uuid; ch uuid; q text; due bigint; raw jsonb; before jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',a::text,false);
 x:=academy_arena_online.challenge_api('send',jsonb_build_object('client_async',true,'recipient',b,'map','cordillera','mode','flag'));
 ASSERT x->>'async'='true','offline invite must start playable room';
 rid:=(x->'room'->>'id')::uuid; ch:=(x->>'id')::uuid;
 ASSERT x->'room'->>'turn'='0';
 BEGIN
  PERFORM academy_arena_online.api('state',jsonb_build_object('id',rid));
  RAISE EXCEPTION 'legacy client could enter async room';
 EXCEPTION WHEN raise_exception THEN
  ASSERT SQLERRM='Actualiza Academy para jugar partidas por turnos','legacy compatibility guard missing';
 END;

 x:=academy_arena_online.api('target',jsonb_build_object('client_async',true,'id',rid,'target',1));
 ASSERT x->'attempt'->'q'->>'answer' IS NULL,'answer leaked';
 q:=x->'attempt'->'q'->>'token';
 x:=academy_arena_online.api('answer',jsonb_build_object('client_async',true,'id',rid,'token',q,'choice',0));
 ASSERT x->>'turn'='1' AND x->'owners'->>1='0','capture did not pass turn';
 ASSERT x->'stats'->>'total'='1';
 due:=(x->>'turn_deadline')::bigint;
 x:=academy_arena_online.api('answer',jsonb_build_object('client_async',true,'id',rid,'token',q,'choice',0));
 ASSERT x->'stats'->>'total'='1' AND (x->>'turn_deadline')::bigint=due,'duplicate answer or deadline reset';
 PERFORM set_config('request.jwt.claim.sub',b::text,false);
 y:=academy_arena_online.challenge_api('inbox');
 ASSERT y->0->>'awaiting_you'='true','missing pending turn';
 x:=academy_arena_online.api('target',jsonb_build_object('client_async',true,'id',rid,'target',2));
 x:=academy_arena_online.api('answer',jsonb_build_object('client_async',true,'id',rid,'token',x->'attempt'->'q'->>'token','choice',0));
 ASSERT x->>'turn'='0';
 PERFORM set_config('request.jwt.claim.sub',a::text,false);
 x:=academy_arena_online.api('target',jsonb_build_object('client_async',true,'id',rid,'target',2));
 ASSERT x->'duel'->>'phase'='await_open' AND x->'duel'->'q' IS NULL,'question leaked before timer';
 x:=academy_arena_online.api('open_question',jsonb_build_object('client_async',true,'id',rid));
 ASSERT x->'duel'->'q'->>'answer' IS NULL;
 q:=x->'duel'->'q'->>'token';
 x:=academy_arena_online.api('answer',jsonb_build_object('client_async',true,'id',rid,'token',q,'choice',0));
 ASSERT x->>'turn'='1' AND x->'duel'->'q' IS NULL AND x->'duel'->'answers' IS NULL;
 PERFORM set_config('request.jwt.claim.sub',outsider::text,false);
 BEGIN PERFORM academy_arena_online.api('state',jsonb_build_object('client_async',true,'id',rid)); RAISE EXCEPTION 'unauthorized access'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',b::text,false);
 x:=academy_arena_online.api('open_question',jsonb_build_object('client_async',true,'id',rid));
 ASSERT x->'duel'->'q'->>'token'=q;
 x:=academy_arena_online.api('answer',jsonb_build_object('client_async',true,'id',rid,'token',q,'choice',1));
 ASSERT x->>'turn'='1' AND x->'duel'='null'::jsonb;
 SELECT state INTO before FROM academy_arena_online.rooms WHERE id=rid;
 UPDATE academy_arena_online.rooms SET state=jsonb_set(state,'{turn_deadline}','0') WHERE id=rid;
 x:=academy_arena_online.api('state',jsonb_build_object('client_async',true,'id',rid));
 ASSERT x->>'status'='finished' AND x->>'winner'='0' AND x->>'reason'='inactivity','expired turn failed';
 SELECT state INTO raw FROM academy_arena_online.rooms WHERE id=rid;
 ASSERT raw->'stats'=before->'stats' AND raw->'errors'=before->'errors','inactivity altered knowledge';
 -- Both online -> old path and old timers.
 PERFORM academy_arena_online.presence_touch(a); PERFORM academy_arena_online.presence_touch(b);
 PERFORM set_config('request.jwt.claim.sub',a::text,false);
 x:=academy_arena_online.challenge_api('send',jsonb_build_object('client_async',true,'recipient',b,'map','estepa','mode','territory'));
 ASSERT x->>'status'='pending' AND x->'room' IS NULL;
 ch:=(x->>'id')::uuid;
 PERFORM set_config('request.jwt.claim.sub',b::text,false);
 x:=academy_arena_online.challenge_api('accept',jsonb_build_object('client_async',true,'id',ch));
 ASSERT x->>'async'='false' AND x->>'ends_at' IS NOT NULL;
 ASSERT NOT has_function_privilege('authenticated','academy_arena_online.async_action(jsonb,jsonb,integer,text,jsonb,bigint)','EXECUTE');
 ASSERT NOT has_table_privilege('authenticated','academy_arena_online.presence','SELECT');
 -- The active master may use Arena but must never be offered or accepted as a direct rival.
 INSERT INTO public.academy_staff(user_id,role,active,can_activity,can_progress) VALUES(outsider,'master',true,true,true);
 PERFORM set_config('request.jwt.claim.sub',a::text,false);
 y:=academy_arena_online.challenge_api('directory');
 ASSERT NOT EXISTS(SELECT 1 FROM jsonb_array_elements(y) z WHERE z->>'id'=outsider::text),'master leaked into directory';
 ASSERT EXISTS(SELECT 1 FROM jsonb_array_elements(y) z WHERE z->>'id'=b::text),'normal rival removed';
 BEGIN
  PERFORM academy_arena_online.challenge_api('send',jsonb_build_object('client_async',true,'recipient',outsider,'map','cordillera','mode','flag'));
  RAISE EXCEPTION 'master challenge accepted';
 EXCEPTION WHEN raise_exception THEN
  ASSERT SQLERRM='Participante no disponible','master challenge guard failed';
 END;
 PERFORM set_config('request.jwt.claim.sub',outsider::text,false);
 y:=academy_arena_online.challenge_api('directory');
 ASSERT EXISTS(SELECT 1 FROM jsonb_array_elements(y) z WHERE z->>'id'=a::text),'master initiator lost access';
 RAISE NOTICE 'PASS: master excluded by DB, direct send rejected, normal roles still selectable';
 RAISE NOTICE 'PASS: offline start, capture, duplicate rejection, privacy, duel, timeout, stats, online path, ACL';
END $test$;
