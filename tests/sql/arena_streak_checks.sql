
do $test$
declare m jsonb:='[{"name":"Capital A","base":"player","area":25,"questions":1,"neighbors":[1,2]},{"name":"Neutral","area":25,"questions":2,"neighbors":[0,2,3]},{"name":"Defensa","area":25,"questions":2,"neighbors":[0,1,3]},{"name":"Capital B","base":"ai","area":25,"questions":1,"neighbors":[1,2]}]'::jsonb;
 initial jsonb:='{"owners":[0,-1,1,1],"attempts":[null,null],"duel":null,"winner":null,"events":[],"stats":[{"correct":0,"total":0,"topics":{}},{"correct":0,"total":0,"topics":{}}],"messages":["",""],"async":true,"mode":"flag","turn":0,"turn_deadline":172900000,"turn_serial":1,"turn_count":0}'::jsonb;
 s jsonb;q jsonb;oldq jsonb;t bigint:=1000000;cnt int;
begin
 s:=academy_arena_online.async_action(initial,m,0,'target','{"target":1}',t);
 q:=s->'attempts'->0->'q';oldq:=q;
 s:=academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',q->>'token','choice',q->'answer'),t+1);
 if (s->>'turn')::int<>0 or (s->'attempts'->0->>'done')::int<>1 then raise exception 'Correct partial capture must retain turn';end if;
 if academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',oldq->>'token','choice',oldq->'answer'),t+2)<>s then raise exception 'Old token accepted';end if;
 q:=s->'attempts'->0->'q';
 s:=academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',q->>'token','choice',q->'answer'),t+3);
 if (s->>'turn')::int<>0 or (s->>'turn_serial')::int<>1 or (s->'owners'->>1)::int<>0 or s->'attempts'->0<>'null'::jsonb then raise exception 'Correct completed capture must retain turn';end if;
 if (s->>'turn_deadline')::bigint<>(initial->>'turn_deadline')::bigint then raise exception 'Correct answer reset deadline';end if;
 s:=academy_arena_online.async_action(s,m,0,'target','{"target":2}',t+4);
 s:=academy_arena_online.async_action(s,m,0,'open_question','{}',t+5);q:=s->'duel'->'q';
 s:=academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',q->>'token','choice',q->'answer'),t+6);
 if (s->>'turn')::int<>0 or (s->'duel'->'score'->>0)::int<>1 or s->'duel'->'q'->>'token'=q->>'token' then raise exception 'Duel correct must keep turn and issue a distinct question';end if;
 s:=academy_arena_online.async_action(s,m,0,'open_question','{}',t+7);q:=s->'duel'->'q';
 s:=academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',q->>'token','choice',((q->>'answer')::int+1)%4),t+8);
 if (s->>'turn')::int<>1 or (s->'duel'->'score'->>0)::int<>1 then raise exception 'Wrong duel answer must pass turn and preserve score';end if;
 s:=academy_arena_online.async_action(s,m,1,'open_question','{}',t+9);q:=s->'duel'->'q';
 s:=academy_arena_online.async_action(s,m,1,'answer',jsonb_build_object('token',q->>'token','choice',q->'answer'),t+10);
 if (s->>'turn')::int<>1 or (s->'duel'->'score'->>1)::int<>1 then raise exception 'Defender retains on correct';end if;
 s:=academy_arena_online.async_action(s,m,1,'open_question','{}',t+11);q:=s->'duel'->'q';
 s:=academy_arena_online.async_action(s,m,1,'answer',jsonb_build_object('token',q->>'token','choice',q->'answer'),t+12);
 if (s->>'turn')::int<>1 or s->'duel'<>'null'::jsonb or (s->'owners'->>2)::int<>1 then raise exception 'Winning defense must retain territory and turn';end if;
 s:=academy_arena_online.async_action(initial,m,0,'target','{"target":1}',t);q:=s->'attempts'->0->'q';
 s:=academy_arena_online.async_action(s,m,0,'answer',jsonb_build_object('token',q->>'token','choice',((q->>'answer')::int+1)%4),t+1);
 if (s->>'turn')::int<>1 or (s->'owners'->>1)::int<>-1 then raise exception 'Wrong neutral answer must pass without capture';end if;
 s:=academy_arena_online.async_action(initial,m,0,'target','{"target":2}',t);
 s:=academy_arena_online.async_action(s,m,0,'open_question','{}',t+1);
 s:=academy_arena_online.async_tick(s,m,t+16000);
 if (s->>'turn')::int<>1 or (s->'stats'->0->>'total')::int<>1 then raise exception 'Timeout must pass turn and register no correct answer';end if;
 -- A legacy pair with an already registered answer resolves once, then becomes a streak duel.
 s:=academy_arena_online.async_action(initial,m,0,'target','{"target":2}',t);
 q:=s->'duel'->'q';s:=jsonb_set(s,'{duel}',(s->'duel')-'streak');
 s:=jsonb_set(s,'{duel,answers,0}',jsonb_build_object('choice',q->'answer','elapsed',1000));
 s:=academy_arena_online.async_switch(s,1,t+1);
 s:=academy_arena_online.async_action(s,m,1,'open_question','{}',t+2);
 s:=academy_arena_online.async_action(s,m,1,'answer',jsonb_build_object('token',q->>'token','choice',((q->>'answer')::int+1)%4),t+3);
 if (s->>'turn')::int<>0 or s->'duel'->>'streak'<>'true' or (s->'duel'->'score'->>0)::int<>1 then raise exception 'Legacy partial duel not safely migrated';end if;
 if exists(select 1 from generate_series(1,4) t(n) cross join lateral academy_question_private.arena_sales_variants('practice',t.n) v where v.bank_key like '%:calc:%' or v.bank_key like '%:catalog%') then raise exception 'Non-sales questions remain';end if;
 raise notice 'Turn streak, token replay, defense, timeout, legacy migration and math exclusions passed';
end $test$;
