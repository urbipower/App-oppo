-- Validate the real master permission model without inserting any real training records.
DO $$
DECLARE owner_id uuid; rank_data jsonb; result jsonb; c int; before_saves int; before_attempts int; before_rewards int; fake uuid:=gen_random_uuid(); refused boolean; action text;
BEGIN
 SELECT user_id INTO owner_id FROM public.academy_staff WHERE active AND role='master' LIMIT 1;
 ASSERT owner_id IS NOT NULL,'master account available';
 PERFORM set_config('request.jwt.claim.sub',owner_id::text,true);
 rank_data:=public.academy_op_rank();
 ASSERT NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rank_data->'rows') r WHERE r->>'id'=owner_id::text),'master excluded from OP';
 FOR action IN SELECT unnest(array['all','month']) LOOP
  rank_data:=public.academy_arena_rank(action);
  ASSERT NOT EXISTS(SELECT 1 FROM jsonb_array_elements(rank_data->'rows') r WHERE r->>'id'=owner_id::text),'master excluded from performance';
 END LOOP;
 FOR action IN SELECT unnest(array['matchmake','create','join','answer','target','quit']) LOOP
  refused:=false;
  BEGIN PERFORM academy_arena_online.api(action,'{}'::jsonb);EXCEPTION WHEN OTHERS THEN refused:=SQLSTATE='42501';END;
  ASSERT refused,'master real gameplay refused';
 END LOOP;
 FOR action IN SELECT unnest(array['send','accept','enter','start_async']) LOOP
  refused:=false;
  BEGIN PERFORM academy_arena_online.challenge_api(action,'{}'::jsonb);EXCEPTION WHEN OTHERS THEN refused:=SQLSTATE='42501';END;
  ASSERT refused,'master challenges refused';
 END LOOP;
 SELECT count(*) INTO before_saves FROM academy_arena_private.match WHERE uid=owner_id;
 SELECT count(*) INTO before_attempts FROM public.academy_practice_attempt WHERE user_id=owner_id;
 SELECT count(*) INTO before_rewards FROM academy_engine_private.reward_ledger WHERE uid=owner_id;
 ASSERT academy_arena_private.save(fake,'{}'::jsonb)=true,'preview save acknowledges without persisting';
 result:=academy_arena_private.practice_sync_v1(owner_id,array['gen:practice:1:single:synthetic'],true);
 ASSERT (result->>'saved')::int=0,'preview history isolated';
 PERFORM public.academy_practice_submit(fake,'{}'::jsonb);
 ASSERT (SELECT count(*) FROM academy_arena_private.match WHERE uid=owner_id)=before_saves,'no real match';
 ASSERT (SELECT count(*) FROM public.academy_practice_attempt WHERE user_id=owner_id)=before_attempts,'no real simulation';
 ASSERT (SELECT count(*) FROM academy_engine_private.reward_ledger WHERE uid=owner_id)=before_rewards,'no real reward';
 ASSERT NOT EXISTS(SELECT 1 FROM academy_engine_private.evidence(NULL,now()-interval '90 days',now()) WHERE uid=owner_id),'master ignored by adaptive evidence';
 ASSERT NOT EXISTS(SELECT 1 FROM academy_arena_online.rooms WHERE (p1=owner_id OR p2=owner_id) AND NOT test_only),'historical master rooms marked';
 result:=academy_arena_online.team_results(NULL);
 ASSERT NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result->'rows') r WHERE r->>'id'=owner_id::text),'team analytics exclude master';
 ASSERT (academy_arena_online.api('master_history','{"status":"finished"}')->>'total')::int>=0,'master can observe real results';
END $$;
