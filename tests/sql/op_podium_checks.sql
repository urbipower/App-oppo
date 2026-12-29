-- Synthetic accounts only. Entire fixture rolls back, including the generated reward rows.
DO $$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); source uuid:=gen_random_uuid(); x jsonb; y jsonb; z jsonb; reward jsonb; refused boolean;
BEGIN
 BEGIN
  INSERT INTO auth.users(id,email) VALUES(a,a::text||'@example.invalid'),(b,b::text||'@example.invalid'),(c,c::text||'@example.invalid');
  INSERT INTO public.academy_profiles(user_id,name) VALUES(a,'Synthetic podium A'),(b,'Synthetic podium B'),(c,'Synthetic podium C') ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO academy_arena_online.op_opening(uid,amount) VALUES(a,383),(b,900),(c,1500);
  -- The old progress mirror and opening hold the same legacy points: never add both.
  INSERT INTO public.advisor_progress(advisor_key,advisor_name,store_name,xp)
  VALUES(replace(a::text,'-','_')||'_example_invalid','Synthetic podium A','Test',383);
  INSERT INTO academy_engine_private.reward_ledger(uid,kind,source_id,xp) VALUES(a,'journey',source,500),(a,'arena_human',gen_random_uuid(),100),(a,'arena_bot',gen_random_uuid(),30);
  INSERT INTO academy_engine_private.reward_ledger(uid,kind,source_id,xp) VALUES(a,'journey',source,500) ON CONFLICT DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  SELECT v INTO x FROM jsonb_array_elements(public.academy_op_rank()->'rows') v WHERE v->>'id'=a::text;
  SELECT v INTO y FROM jsonb_array_elements(public.academy_op_rank()->'rows') v WHERE v->>'id'=b::text;
  SELECT v INTO z FROM jsonb_array_elements(public.academy_op_rank()->'rows') v WHERE v->>'id'=c::text;
  ASSERT (x->>'points')::int=1013 AND (x#>>'{op,base}')::int=383,'base plus all rewards exactly once';
  ASSERT (x#>>'{op,journey}')::int=500 AND (x#>>'{op,arena_human}')::int=100 AND (x#>>'{op,arena_bot}')::int=30,'all three reward sources';
  ASSERT (z->>'position')::int<(x->>'position')::int AND (x->>'position')::int<(y->>'position')::int,'unbounded order by accumulated OP';
  ASSERT y->'op'='null'::jsonb AND y->>'detail_allowed'='false' AND y->'region'='null'::jsonb,'private breakdowns hidden';
  reward:=public.academy_reward_summary(null,null);
  ASSERT (reward->>'historical')::int=(x->>'points')::int,'profile matches podium';
  ASSERT NOT has_function_privilege('anon','public.academy_op_rank()','EXECUTE'),'anonymous cannot execute';
  ASSERT NOT has_function_privilege('authenticated','academy_engine_private.op_historical_bases()','EXECUTE'),'base helper private';
  PERFORM set_config('request.jwt.claim.sub','',true);refused:=false;
  BEGIN PERFORM public.academy_op_rank();EXCEPTION WHEN OTHERS THEN refused:=SQLSTATE='42501';END;
  ASSERT refused,'missing account rejected';
  RAISE EXCEPTION 'podium_test_rollback' USING ERRCODE='P0002';
 EXCEPTION WHEN SQLSTATE 'P0002' THEN IF SQLERRM<>'podium_test_rollback' THEN RAISE;END IF;
 END;
END $$;
