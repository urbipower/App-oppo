-- Synthetic data only. Run against a migrated database; all changes rolled back.
BEGIN;

DO $$
DECLARE
 a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); s2 uuid:=gen_random_uuid(); mid uuid;
 result jsonb; plan jsonb; pid uuid; refused boolean;
BEGIN
 SELECT user_id INTO mid FROM public.academy_staff WHERE role='master' AND active LIMIT 1;
 ASSERT mid IS NOT NULL,'master available';
 INSERT INTO auth.users(id,email) SELECT u,u::text||'@example.invalid' FROM unnest(ARRAY[a,b,s,s2]) u;
 INSERT INTO public.academy_profiles(user_id,name) VALUES(a,'Synthetic plan A'),(b,'Synthetic plan B'),(s,'Synthetic supervisor'),(s2,'Synthetic supervisor no scope') ON CONFLICT(user_id) DO NOTHING;
 INSERT INTO public.academy_staff(user_id,role,active,can_progress,can_activity) VALUES(s,'supervisor',true,true,true),(s2,'supervisor',true,true,true) ON CONFLICT(user_id) DO UPDATE SET role='supervisor',active=true,can_progress=true;
 INSERT INTO public.academy_team(supervisor_id,advisor_id) VALUES(s,a),(s2,b);
 INSERT INTO public.academy_diag_attempt(user_id,finished_at,score,categories,question_total) VALUES(a,now()-interval '5 days',3,'{"Venta":{"correct":1,"total":5},"Equipos":{"correct":1,"total":5},"ColorOS":{"correct":1,"total":5}}',15);
 INSERT INTO public.academy_practice_attempt(id,user_id,recorded_at,mode,outcome,model,scenario,rival,conviction,turns,grade,rubric,payload)
 VALUES(gen_random_uuid(),a,now()-interval '3 days','cliente_dificil','lost','synthetic','synthetic','synthetic',30,7,30,'{}','{}');
 PERFORM set_config('request.jwt.claim.sub',mid::text,true);
 plan:=public.academy_coaching_plan_action_v1(a,'cliente_dificil','create');
 ASSERT plan->>'status'='pending' AND (plan->>'baseline')::int=30,'server computes baseline';
 pid:=(plan->>'id')::uuid;
 ASSERT (public.academy_coaching_plan_action_v1(a,'cliente_dificil','create')->>'id')::uuid=pid,'idempotent creation';
 PERFORM set_config('request.jwt.claim.sub',s::text,true);
 result:=public.academy_coaching_plan_list_v1(ARRAY[a,b]); ASSERT jsonb_array_length(result)=1 AND result->0->>'uid'=a::text,'scoped supervisor';
 plan:=public.academy_coaching_plan_action_v1(a,'cliente_dificil','start',pid); ASSERT plan->>'status'='in_progress';
 plan:=public.academy_coaching_plan_action_v1(a,'cliente_dificil','complete',pid); ASSERT plan->>'status'='done';
 result:=public.academy_coaching_plan_list_v1(ARRAY[a]); ASSERT result->0->>'status'='done','completion alone not improvement';
 PERFORM set_config('request.jwt.claim.sub',s2::text,true);
 ASSERT public.academy_coaching_plan_list_v1(ARRAY[a])='[]'::jsonb,'out-of-team read denied';
 refused:=false; BEGIN PERFORM public.academy_coaching_plan_action_v1(a,'cliente_dificil','start',pid); EXCEPTION WHEN SQLSTATE '42501' THEN refused:=true; END; ASSERT refused,'out-of-team write denied';
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 refused:=false; BEGIN PERFORM public.academy_coaching_plan_list_v1(ARRAY[a]); EXCEPTION WHEN SQLSTATE '42501' THEN refused:=true; END; ASSERT refused,'promoter read denied';
 refused:=false; BEGIN PERFORM public.academy_coaching_plan_action_v1(a,'Venta','create'); EXCEPTION WHEN SQLSTATE '42501' THEN refused:=true; END; ASSERT refused,'promoter write denied';
 UPDATE academy_engine_private.coaching_plan SET completed_at=now()-interval '2 days' WHERE id=pid;
 INSERT INTO public.academy_practice_attempt(id,user_id,recorded_at,mode,outcome,model,scenario,rival,conviction,turns,grade,rubric,payload)
 SELECT gen_random_uuid(),a,now()-days*interval '1 day','cliente_dificil','won','synthetic','synthetic','synthetic',95,7,95,'{}','{}' FROM (VALUES(1),(0)) t(days);
 PERFORM set_config('request.jwt.claim.sub',mid::text,true);
 result:=public.academy_coaching_plan_list_v1(ARRAY[a]); ASSERT result->0->>'status'='verified' AND (result->0->>'verified_score')::int>=70,'new verified learning evidence';
 ASSERT NOT has_table_privilege('authenticated','academy_engine_private.coaching_plan','SELECT'),'no direct access';
 ASSERT NOT has_function_privilege('anon','public.academy_coaching_plan_list_v1(uuid[])','EXECUTE'),'no anonymous access';
END $$;
ROLLBACK;
