-- End-to-end with synthetic accounts; deliberate subtransaction rollback.
DO $$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); mid text; m jsonb; ch uuid; r uuid; x jsonb; s jsonb; q jsonb; i int; choice int; base numeric; refused boolean; tok text;
BEGIN
 BEGIN
  INSERT INTO auth.users(id,email) VALUES(a,a::text||'@example.invalid'),(b,b::text||'@example.invalid'),(c,c::text||'@example.invalid');
  INSERT INTO public.academy_profiles(user_id,name) VALUES(a,'Synthetic strategy A'),(b,'Synthetic strategy B'),(c,'Synthetic strategy C') ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO academy_arena_online.op_opening(uid,amount) VALUES(a,1000),(b,1000),(c,1000);
  SELECT id,regions INTO mid,m FROM academy_arena_online.maps WHERE academy_arena_online.map_mode_allowed(id,'territory') LIMIT 1;
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',b,'map',mid,'mode','territory','async',true,'client_async',true,'client_op',true,'client_tactic',true,'stake_op',200));ch:=(x->>'id')::uuid;
  PERFORM set_config('request.jwt.claim.sub',b::text,true);
  x:=academy_arena_online.challenge_api('accept',jsonb_build_object('id',ch,'client_async',true,'client_op',true,'client_tactic',true,'accept_stake',200));r:=(x->>'id')::uuid;
  ASSERT x->>'tactics'='true' AND (x->>'stake_op')::int=200,'initial stake and strategy coexist';
  -- Recipient starts the accepted async match.
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  SELECT j INTO i FROM generate_series(0,jsonb_array_length(m)-1) j WHERE (s->'owners'->>j)::int=-1 AND academy_arena_online.adj(s,m,j,1) LIMIT 1;
  x:=academy_arena_online.api('target',jsonb_build_object('id',r,'target',i,'client_async',true,'client_tactic',true));
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;q:=s->'attempts'->1->'q';tok:=q->>'token';choice:=(q->>'answer')::int;base:=academy_arena_online.tactic_score(s,m,1);
  refused:=false;BEGIN PERFORM academy_arena_online.api('answer',jsonb_build_object('id',r,'token',tok,'choice',choice,'question_op',801,'client_async',true,'client_tactic',true));EXCEPTION WHEN OTHERS THEN refused:=SQLERRM LIKE '%suficientes%';END;ASSERT refused,'reserved initial 200 not spendable';
  x:=academy_arena_online.api('answer',jsonb_build_object('id',r,'token',tok,'choice',choice,'question_op',600,'client_async',true,'client_tactic',true));
  ASSERT (x->'tactic_bonus'->>1)::int=600 AND (x->'tactic_scores'->>1)::numeric>=base+600,'correct earns match bonus';
  ASSERT (academy_arena_online.op_wallet(b)->>'available')::int=800 AND (academy_arena_online.op_wallet(b)->>'reserved')::int=200,'correct retains OP and original pot';
  refused:=false;BEGIN PERFORM academy_arena_online.api('answer',jsonb_build_object('id',r,'token',tok,'choice',choice,'question_op',600,'client_async',true,'client_tactic',true));EXCEPTION WHEN OTHERS THEN refused:=true;END;ASSERT refused,'replay denied';
  ASSERT (SELECT count(*) FROM academy_arena_online.op_question_risk WHERE room_id=r AND uid=b)=1,'recorded once';
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  IF s->'attempts'->1='null'::jsonb THEN
   SELECT j INTO i FROM generate_series(0,jsonb_array_length(m)-1) j WHERE (s->'owners'->>j)::int=-1 AND academy_arena_online.adj(s,m,j,1) LIMIT 1;
   x:=academy_arena_online.api('target',jsonb_build_object('id',r,'target',i,'client_async',true,'client_tactic',true));
   SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  END IF;
  q:=s->'attempts'->1->'q';tok:=q->>'token';choice:=((q->>'answer')::int+1)%jsonb_array_length(q->'opts');
  x:=academy_arena_online.api('answer',jsonb_build_object('id',r,'token',tok,'choice',choice,'question_op',600,'client_async',true,'client_tactic',true));
  ASSERT (x->'tactic_bonus'->>1)::int=600 AND (x->>'turn')::int=0,'wrong no bonus, changes turn';
  ASSERT (academy_arena_online.op_wallet(b)->>'available')::int=200 AND (academy_arena_online.op_wallet(b)->>'reserved')::int=200,'wrong loses exactly 600, stake unchanged';
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',c,'map',mid,'mode','territory','async',true,'client_async',true,'client_op',true,'client_tactic',true,'stake_op',0));
  r:=(x->'room'->>'id')::uuid;ASSERT x->'room'->>'tactics'='true' AND (x->'room'->>'stake_op')::int=0,'free start includes strategy';
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  SELECT j INTO i FROM generate_series(0,jsonb_array_length(m)-1) j WHERE (s->'owners'->>j)::int=-1 AND academy_arena_online.adj(s,m,j,0) LIMIT 1;
  x:=academy_arena_online.api('target',jsonb_build_object('id',r,'target',i,'client_async',true,'client_tactic',true));
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;q:=s->'attempts'->0->'q';choice:=(q->>'answer')::int;
  x:=academy_arena_online.api('answer',jsonb_build_object('id',r,'token',q->>'token','choice',choice,'question_op',137,'client_async',true,'client_tactic',true));
  ASSERT (x->'tactic_bonus'->>0)::int=137 AND (x->>'stake_op')::int=0,'free start allows any later valid wager';
  -- Score wins at the move limit despite map surface, but elimination still has precedence.
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  s:=s||jsonb_build_object('turn_count',19,'tactic_bonus','[0,100000]'::jsonb);
  x:=academy_arena_online.async_resolve_action(s,m,0,0,0);
  ASSERT x->>'winner'='1' AND x->>'reason'='tactic_turn_limit','bonus determines final score';
  -- Live game: free initial stake, answer with OP, then answer normally.
  PERFORM academy_arena_online.presence_touch(b);
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',b,'map',mid,'mode','territory','async',false,'client_async',true,'client_op',true,'client_tactic',true,'stake_op',0));
  ch:=(x->>'id')::uuid;ASSERT x->>'status'='pending','live pending';
  PERFORM set_config('request.jwt.claim.sub',b::text,true);
  x:=academy_arena_online.challenge_api('accept',jsonb_build_object('id',ch,'client_async',true,'client_op',true,'client_tactic',true));r:=(x->>'id')::uuid;
  ASSERT x->>'async'='false' AND x->>'tactics'='true','real-time tactic enabled';
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  SELECT j INTO i FROM generate_series(0,jsonb_array_length(m)-1) j WHERE (s->'owners'->>j)::int=-1 AND academy_arena_online.adj(s,m,j,0) LIMIT 1;
  x:=academy_arena_online.api('target',jsonb_build_object('id',r,'target',i,'client_tactic',true));
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;q:=s->'attempts'->0->'q';choice:=(q->>'answer')::int;
  x:=academy_arena_online.api('answer',jsonb_build_object('id',r,'token',q->>'token','choice',choice,'question_op',50,'client_tactic',true));
  ASSERT (x->'tactic_bonus'->>0)::int=50,'live correct';
  SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  IF s->'attempts'->0='null'::jsonb THEN
   SELECT j INTO i FROM generate_series(0,jsonb_array_length(m)-1) j WHERE (s->'owners'->>j)::int=-1 AND academy_arena_online.adj(s,m,j,0) LIMIT 1;
   x:=academy_arena_online.api('target',jsonb_build_object('id',r,'target',i,'client_tactic',true));
   SELECT state INTO s FROM academy_arena_online.rooms WHERE id=r;
  END IF;
  q:=s->'attempts'->0->'q';choice:=(q->>'answer')::int;
  x:=academy_arena_online.api('answer',jsonb_build_object('id',r,'token',q->>'token','choice',choice,'question_op',0,'client_tactic',true));
  ASSERT (x->'tactic_bonus'->>0)::int=50 AND (SELECT count(*) FROM academy_arena_online.op_question_risk WHERE room_id=r)=1,'next question is free';
  RAISE EXCEPTION 'TACTIC_TEST_ROLLBACK' USING ERRCODE='P0002';
 EXCEPTION WHEN no_data_found THEN IF SQLERRM<>'TACTIC_TEST_ROLLBACK' THEN RAISE; END IF;
 END;
END $$;
