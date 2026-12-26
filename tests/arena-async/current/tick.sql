CREATE OR REPLACE FUNCTION academy_arena_online.tick(s jsonb, m jsonb, nowms bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare d jsonb:=s->'duel'; a0 jsonb; a1 jsonb; q jsonb; ok0 boolean; ok1 boolean; w int; i int; sc jsonb; tier int; started bigint; last_capture bigint; death boolean;
begin

 -- Existing map victory rules still take precedence.
 s:=academy_arena_online.check_mode(s,m);if s->'winner'<>'null'::jsonb then return s;end if;
 started:=coalesce((s->>'started_at')::bigint,nowms);
 last_capture:=coalesce((s->>'last_capture_at')::bigint,started);
 s:=s||jsonb_build_object('started_at',started,'last_capture_at',last_capture);
 death:=coalesce((s->>'sudden_death')::boolean,false);
 if death then
  if d is null or d='null'::jsonb or not coalesce((d->>'sudden')::boolean,false) then return s;end if;
  a0:=d->'answers'->0; a1:=d->'answers'->1;
  if nowms<(d->>'deadline')::bigint and (a0='null'::jsonb or a1='null'::jsonb) then return s;end if;
  ok0:=coalesce((a0->>'choice')::int=(d->'q'->>'answer')::int,false);
  ok1:=coalesce((a1->>'choice')::int=(d->'q'->>'answer')::int,false);
  s:=academy_arena_online.record_answer(s,0,ok0,d->'q'->>'category');
  s:=academy_arena_online.record_answer(s,1,ok1,d->'q'->>'category');
  s:=academy_arena_online.record_error(s,0,ok0,d->'q',(a0->>'choice')::int);
  s:=academy_arena_online.record_error(s,1,ok1,d->'q',(a1->>'choice')::int);
  w:=case when ok0 and not ok1 then 0 when ok1 and not ok0 then 1 when ok0 and ok1 and abs((a0->>'at')::bigint-(a1->>'at')::bigint)>100 then case when (a0->>'at')::bigint<(a1->>'at')::bigint then 0 else 1 end else -1 end;
  s:=academy_arena_online.event(s,jsonb_build_object('type','duel_round','i',d->'i','round',d->'round','winner',w,'sudden',true));
  if w>=0 or (d->>'round')::int>=3 then return academy_arena_online.finish_mode(s,w,'sudden_death');end if;
  q:=academy_arena_online.next_question(s,(d->>'tier')::int,d->'q'->>'id');
  if q is null then return academy_arena_online.finish_mode(s,-1,'sudden_death');end if;
  s:=academy_arena_online.remember_question(s,q);
  d:=d||jsonb_build_object('q',q,'round',(d->>'round')::int+1,'answers','[null,null]'::jsonb,'start',nowms+2500,'deadline',nowms+17500,'phase','question','next',null,'roundWinner',null);
  return jsonb_set(s,'{duel}',d);
 end if;
 -- At the normal territory deadline, settle a completed final round before judging the area.
 if s->>'mode'='territory' and nowms>=coalesce((s->>'ends_at')::bigint,nowms+1)
    and d->>'phase'='feedback' and (d->>'round')::int >= (d->>'need')::int then
  i:=(d->>'i')::int;w:=case when (d->'score'->>0)::int>(d->'score'->>1)::int then 0 when (d->'score'->>1)::int>(d->'score'->>0)::int then 1 else (d->>'defender')::int end;
  s:=jsonb_set(s,'{duel}','null');s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',w));s:=academy_arena_online.capture(s,m,i,w);d:=s->'duel';
  if s->'winner'<>'null'::jsonb then return s;end if;
 end if;
 if (
   (nowms-started>=180000 and nowms-last_capture>=90000 and (s->>'mode'<>'territory' or nowms<coalesce((s->>'ends_at')::bigint,nowms+1)))
   or (coalesce(s->>'mode','classic')<>'territory' and nowms-started>=480000)
   or (s->>'mode'='territory' and nowms>=coalesce((s->>'ends_at')::bigint,nowms+1) and academy_arena_online.area(s,m,0)=academy_arena_online.area(s,m,1))
 ) and (
   d is null or d='null'::jsonb or d->>'phase'<>'question' or nowms>=coalesce((s->>'ends_at')::bigint,nowms+1)
 ) then
  select ord::int-1,(v->>'questions')::int into i,tier from jsonb_array_elements(m) with ordinality x(v,ord) order by (v->>'questions')::int desc,ord limit 1;
  q:=academy_arena_online.next_question(s,tier);
  if q is not null then
   s:=academy_arena_online.remember_question(s,q);
   s:=s||jsonb_build_object('sudden_death',true,'attempts','[null,null]'::jsonb,'duel',jsonb_build_object('i',i,'attacker',0,'defender',1,'need',1,'round',1,'score','[0,0]'::jsonb,'q',q,'tier',tier,'sudden',true,'answers','[null,null]'::jsonb,'start',nowms+2500,'deadline',nowms+17500,'phase','question'));
   return academy_arena_online.event(s,jsonb_build_object('type','sudden_death','i',i));
  end if;
 end if;

 if s->>'mode'='territory' and s->>'ends_at' is not null and nowms>=(s->>'ends_at')::bigint then
  if d->>'phase'='feedback' and (d->>'round')::int >= (d->>'need')::int then
   i:=(d->>'i')::int;w:=case when (d->'score'->>0)::int>(d->'score'->>1)::int then 0 when (d->'score'->>1)::int>(d->'score'->>0)::int then 1 else (d->>'defender')::int end;
   s:=jsonb_set(s,'{duel}','null');s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',w));s:=academy_arena_online.capture(s,m,i,w);
  end if;
  return academy_arena_online.check_mode(s,m,nowms);
 end if;
 if d is null or d='null'::jsonb then return s; end if;
 i:=(d->>'i')::int;
 if d->>'phase'='question' then
  a0:=d->'answers'->0; a1:=d->'answers'->1;
  if nowms<(d->>'deadline')::bigint and (a0='null'::jsonb or a1='null'::jsonb) then return s; end if;
  ok0:=coalesce((a0->>'choice')::int=(d->'q'->>'answer')::int,false);
  ok1:=coalesce((a1->>'choice')::int=(d->'q'->>'answer')::int,false);
  s:=academy_arena_online.record_answer(s,0,ok0,d->'q'->>'category');
  s:=academy_arena_online.record_answer(s,1,ok1,d->'q'->>'category');
  s:=academy_arena_online.record_error(s,0,ok0,d->'q',(a0->>'choice')::int);
  s:=academy_arena_online.record_error(s,1,ok1,d->'q',(a1->>'choice')::int);
  w:=case when ok0 and not ok1 then 0 when ok1 and not ok0 then 1 when ok0 and ok1 and abs((a0->>'at')::bigint-(a1->>'at')::bigint)>100 then case when (a0->>'at')::bigint<(a1->>'at')::bigint then 0 else 1 end else -1 end;
  sc:=d->'score';if w>=0 then sc:=jsonb_set(sc,array[w::text],to_jsonb((sc->>w)::int+1));end if;
  d:=d||jsonb_build_object('score',sc,'phase','feedback','roundWinner',w,'next',nowms+3500);
  s:=jsonb_set(s,'{duel}',d);
  return academy_arena_online.event(s,jsonb_build_object('type','duel_round','i',i,'round',d->'round','winner',w));
 elsif d->>'phase'='feedback' and nowms>=(d->>'next')::bigint then
  if (d->>'round')::int >= (d->>'need')::int then
   w:=case when (d->'score'->>0)::int>(d->'score'->>1)::int then 0 when (d->'score'->>1)::int>(d->'score'->>0)::int then 1 else (d->>'defender')::int end;
   s:=jsonb_set(s,'{duel}','null');
   s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',w));
   return academy_arena_online.capture(s,m,i,w);
  end if;
  q:=academy_arena_online.next_question(s,(m->i->>'questions')::int,d->'q'->>'id');
  if q is null then raise exception 'Banco incompleto'; end if;
  s:=academy_arena_online.remember_question(s,q);
  d:=d||jsonb_build_object('q',q,'round',(d->>'round')::int+1,'answers','[null,null]'::jsonb,'start',nowms+2000,'deadline',nowms+17000,'phase','question','next',null,'roundWinner',null);
  return jsonb_set(s,'{duel}',d);
 end if;
 return s;
end $function$
;
