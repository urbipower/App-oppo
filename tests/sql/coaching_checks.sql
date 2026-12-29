-- Synthetic accounts only; rollback the entire fixture even on success.
DO $$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); master_id uuid; x jsonb; y jsonb; z jsonb; refused boolean;
BEGIN
 BEGIN
  SELECT user_id INTO master_id FROM public.academy_staff WHERE role='master' AND active LIMIT 1;
  INSERT INTO auth.users(id,email) VALUES(a,a::text||'@example.invalid'),(b,b::text||'@example.invalid'),(c,c::text||'@example.invalid');
  INSERT INTO public.academy_profiles(user_id,name) VALUES(a,'Synthetic coaching A'),(b,'Synthetic coaching B'),(c,'Synthetic coaching C') ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO public.academy_diag_attempt(user_id,finished_at,score,categories,question_total) VALUES
   (a,now()-interval '5 days',3,'{"Venta":{"correct":1,"total":5},"Equipos":{"correct":1,"total":5},"ColorOS":{"correct":1,"total":5}}',15),
   (b,now()-interval '5 days',15,'{"Venta":{"correct":5,"total":5},"Equipos":{"correct":5,"total":5},"ColorOS":{"correct":5,"total":5}}',15);
  INSERT INTO public.academy_practice_attempt(id,user_id,recorded_at,mode,outcome,model,scenario,rival,conviction,turns,grade,rubric,payload)
  SELECT gen_random_uuid(),uid,now()-days*interval '1 day','cliente_dificil','lost','synthetic','synthetic','synthetic',grade,7,grade,'{}','{}'
  FROM (VALUES (a,3,30),(a,2,90),(a,1,95),(b,3,95),(b,2,25),(b,1,10)) v(uid,days,grade);
  PERFORM set_config('request.jwt.claim.sub',master_id::text,true);
  SELECT v INTO x FROM jsonb_array_elements(public.academy_staff_current_v1(array[a,b,c])) v WHERE v->>'uid'=a::text;
  SELECT v INTO y FROM jsonb_array_elements(public.academy_staff_current_v1(array[a,b,c])) v WHERE v->>'uid'=b::text;
  SELECT v INTO z FROM jsonb_array_elements(public.academy_staff_current_v1(array[a,b,c])) v WHERE v->>'uid'=c::text;
  ASSERT (x#>>'{metrics,cliente_dificil,score}')::int>=70,'recent improvement';
  ASSERT (y#>>'{metrics,cliente_dificil,score}')::int<50,'recent decline';
  ASSERT (x#>>'{topics,Venta,score}')::int>(x#>>'{topics,Venta,baseline}')::int,'category improves';
  ASSERT (y#>>'{topics,Venta,score}')::int<(y#>>'{topics,Venta,baseline}')::int,'category declines';
  ASSERT (x#>>'{general,score}')::int>20 AND (y#>>'{general,score}')::int<100,'general evolves both directions';
  ASSERT z->'general'='null'::jsonb,'no invented score';
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  refused:=false;BEGIN PERFORM public.academy_staff_current_v1(array[b]);EXCEPTION WHEN OTHERS THEN refused:=SQLSTATE='42501';END;ASSERT refused,'promoter cannot see staff data';
  RAISE EXCEPTION 'coaching_tests_rollback' USING ERRCODE='P0002';
 EXCEPTION WHEN SQLSTATE 'P0002' THEN
  IF SQLERRM<>'coaching_tests_rollback' THEN RAISE;END IF;
 END;
END $$;
