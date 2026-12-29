-- Test real server API in a subtransaction that is always rolled back.
DO $$
DECLARE a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); mid text; ch uuid; r uuid; x jsonb; refused boolean;
BEGIN
 BEGIN
  INSERT INTO auth.users(id,email) VALUES(a,a::text||'@example.invalid'),(b,b::text||'@example.invalid'),(c,c::text||'@example.invalid');
  INSERT INTO public.academy_profiles(user_id,name) VALUES(a,'Synthetic OP A'),(b,'Synthetic OP B'),(c,'Synthetic OP C') ON CONFLICT(user_id) DO NOTHING;
  INSERT INTO academy_arena_online.op_opening(uid,amount) VALUES(a,1000),(b,1000),(c,1000);
  SELECT id INTO mid FROM academy_arena_online.maps WHERE academy_arena_online.map_mode_allowed(id,'flag') LIMIT 1;
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  ASSERT (academy_arena_online.challenge_api('wallet','{}')->>'available')::int=1000,'opening';
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',b,'map',mid,'mode','flag','async',true,'client_async',true,'client_op',true,'stake_op',347));
  ch:=(x->>'id')::uuid;
  ASSERT x->>'status'='pending' AND x->'room' IS NULL,'requires consent';
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=653 AND (academy_arena_online.op_wallet(b)->>'available')::int=1000,'sender reservation only';
  refused:=false;BEGIN PERFORM academy_arena_online.challenge_api('start_async',jsonb_build_object('id',ch,'client_async',true,'client_op',true));EXCEPTION WHEN OTHERS THEN refused:=SQLERRM LIKE '%aceptar%';END;ASSERT refused,'sender cannot start';
  refused:=false;BEGIN PERFORM academy_arena_online.challenge_api('send',jsonb_build_object('recipient',c,'map',mid,'mode','flag','client_async',true,'client_op',true,'stake_op',654));EXCEPTION WHEN OTHERS THEN refused:=SQLERRM LIKE '%suficientes%';END;ASSERT refused,'over-reservation refused';
  PERFORM set_config('request.jwt.claim.sub',b::text,true);
  refused:=false;BEGIN PERFORM academy_arena_online.challenge_api('accept',jsonb_build_object('id',ch,'client_async',true,'client_op',true,'accept_stake',346));EXCEPTION WHEN OTHERS THEN refused:=SQLERRM LIKE '%aceptar%';END;ASSERT refused,'amount must match';
  refused:=false;BEGIN PERFORM academy_arena_online.challenge_api('accept',jsonb_build_object('id',ch,'client_async',true));EXCEPTION WHEN OTHERS THEN refused:=SQLERRM LIKE '%aceptar%';END;ASSERT refused,'old client cannot be charged';
  x:=academy_arena_online.challenge_api('accept',jsonb_build_object('id',ch,'client_async',true,'client_op',true,'accept_stake',347));r:=(x->>'id')::uuid;
  ASSERT (x->>'stake_op')::int=347 AND x->>'async'='true','stake returned and turn mode';
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=653 AND (academy_arena_online.op_wallet(b)->>'available')::int=653,'both reserved';
  PERFORM set_config('request.jwt.claim.sub',c::text,true);
  refused:=false;BEGIN PERFORM academy_arena_online.challenge_api('enter',jsonb_build_object('id',ch,'client_async',true));EXCEPTION WHEN OTHERS THEN refused:=SQLSTATE='42501';END;ASSERT refused,'outsider denied';
  UPDATE academy_arena_online.rooms SET status='finished',state=jsonb_set(state,'{winner}','0') WHERE id=r;
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=1347 AND (academy_arena_online.op_wallet(b)->>'available')::int=653,'winner receives pool once';
  ASSERT (academy_arena_online.op_wallet(a)->>'reserved')::int=0,'released';
  UPDATE academy_arena_online.rooms SET updated_at=clock_timestamp() WHERE id=r;
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=1347,'retry no duplicate';
  PERFORM set_config('request.jwt.claim.sub',a::text,true);
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',c,'map',mid,'mode','flag','client_async',true,'client_op',true,'stake_op',1347));ch:=(x->>'id')::uuid;
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=0,'entire available balance allowed';
  PERFORM academy_arena_online.challenge_api('cancel',jsonb_build_object('id',ch));
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=1347,'cancel refund';
  x:=academy_arena_online.challenge_api('send',jsonb_build_object('recipient',c,'map',mid,'mode','flag','client_async',true,'client_op',true,'stake_op',99));ch:=(x->>'id')::uuid;
  UPDATE academy_arena_online.challenges SET expires_at=now()-interval '1 second' WHERE id=ch;
  ASSERT (academy_arena_online.op_wallet(a)->>'available')::int=1347,'expiry refund';
  refused:=false;BEGIN PERFORM academy_arena_online.op_amount('-1'::jsonb);EXCEPTION WHEN OTHERS THEN refused:=true;END;ASSERT refused,'negative invalid';
  refused:=false;BEGIN PERFORM academy_arena_online.op_amount('1.5'::jsonb);EXCEPTION WHEN OTHERS THEN refused:=true;END;ASSERT refused,'decimal invalid';
  INSERT INTO academy_engine_private.reward_ledger(uid,kind,source_id,xp) VALUES(b,'journey',gen_random_uuid(),500);
  ASSERT (academy_arena_online.op_wallet(b)->>'available')::int=1153,'training replenishes wallet';
  RAISE EXCEPTION 'OP_TEST_ROLLBACK' USING ERRCODE='P0002';
 EXCEPTION WHEN no_data_found THEN IF SQLERRM<>'OP_TEST_ROLLBACK' THEN RAISE; END IF;
 END;
END $$;
