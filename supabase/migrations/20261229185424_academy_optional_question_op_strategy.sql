
-- Optional extra OP at answer submission; separate from invitation escrow.
CREATE TABLE academy_arena_online.op_question_risk(
 room_id uuid NOT NULL REFERENCES academy_arena_online.rooms(id),
 uid uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 token text NOT NULL CHECK(length(token) BETWEEN 1 AND 200),
 amount bigint NOT NULL CHECK(amount BETWEEN 1 AND 4503599627370495),
 correct boolean NOT NULL,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(room_id,uid,token)
);
ALTER TABLE academy_arena_online.op_question_risk ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON academy_arena_online.op_question_risk FROM PUBLIC,anon,authenticated;
CREATE INDEX academy_op_question_losses_idx ON academy_arena_online.op_question_risk(uid) WHERE NOT correct;
CREATE FUNCTION academy_arena_online.enable_question_tactics() RETURNS trigger
LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $$
BEGIN
 IF NEW.state->>'mode'='territory' AND current_setting('academy.tactic_client',true)='true' THEN
  NEW.state:=NEW.state||jsonb_build_object('tactics',true,'tactic_bonus','[0,0]'::jsonb,'tactic_last','[null,null]'::jsonb);
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION academy_arena_online.enable_question_tactics() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER academy_question_tactics_new_room BEFORE INSERT ON academy_arena_online.rooms
FOR EACH ROW EXECUTE FUNCTION academy_arena_online.enable_question_tactics();
CREATE FUNCTION academy_arena_online.tactic_score(s jsonb,m jsonb,side integer)
RETURNS numeric LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $$
 SELECT CASE WHEN s->>'tactics'='true' THEN
 coalesce((SELECT sum((v->>'points')::numeric) FROM jsonb_array_elements(m) WITH ORDINALITY x(v,ord) WHERE (s->'owners'->>(ord::int-1))::int=side),0)+coalesce((s->'tactic_bonus'->>side)::numeric,0)
 ELSE academy_arena_online.area(s,m,side) END
$$;
REVOKE ALL ON FUNCTION academy_arena_online.tactic_score(jsonb,jsonb,integer) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION academy_arena_online.op_wallet(u uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH positions AS (
 SELECT c.stake_op,
 CASE WHEN c.status='pending' AND c.expires_at>now() AND c.sender=u THEN c.stake_op
      WHEN c.status='accepted' AND r.status IN ('waiting','playing') THEN c.stake_op ELSE 0 END reserved,
 CASE WHEN c.status='accepted' AND r.status='finished' AND r.state->>'winner' IN ('0','1')
      THEN CASE WHEN (r.state->>'winner'='0' AND r.p1=u) OR (r.state->>'winner'='1' AND r.p2=u) THEN c.stake_op ELSE -c.stake_op END ELSE 0 END delta
 FROM academy_arena_online.challenges c LEFT JOIN academy_arena_online.rooms r ON r.id=c.room_id
 WHERE c.stake_op>0 AND u IN(c.sender,c.recipient)
 ), sums AS (SELECT coalesce(sum(reserved),0) reserved,coalesce(sum(delta),0) delta FROM positions),
 earned AS (SELECT coalesce(sum(xp),0) total FROM academy_engine_private.reward_ledger WHERE uid=u),
 opening AS (SELECT coalesce((SELECT amount FROM academy_arena_online.op_opening WHERE uid=u),120) amount), losses AS (SELECT coalesce(sum(amount),0) total FROM academy_arena_online.op_question_risk WHERE uid=u AND NOT correct)
 SELECT jsonb_build_object('available',opening.amount+earned.total+sums.delta-sums.reserved-losses.total,
 'reserved',sums.reserved,'net',sums.delta-losses.total,'question_losses',losses.total,'opening',opening.amount,'verified_earned',earned.total)
 FROM sums,earned,opening,losses;
$function$;

CREATE FUNCTION academy_arena_online.tactic_answer(s jsonb,m jsonb,p_room uuid,p_uid uuid,side integer,args jsonb,t bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog' AS $$
DECLARE amount bigint:=academy_arena_online.op_amount(args->'question_op'); d jsonb:=s->'duel'; a jsonb:=s->'attempts'->side; q jsonb; choice integer; i integer; ok boolean;
BEGIN
 IF amount=0 THEN RETURN s; END IF;
 IF s->>'tactics' IS DISTINCT FROM 'true' OR side NOT IN (0,1) OR args->>'client_tactic' IS DISTINCT FROM 'true'
 OR s->'winner'<>'null'::jsonb OR coalesce((s->>'async_cancelled')::boolean,false) OR coalesce((s->>'sudden_death')::boolean,false) THEN
  RAISE EXCEPTION 'No se puede potenciar esta pregunta';
 END IF;
 IF s->>'async'='true' AND side<>(s->>'turn')::int THEN RAISE EXCEPTION 'Ya no es tu turno'; END IF;
 choice:=(args->>'choice')::int;
 IF d->>'phase'='question' AND d->'q'->>'token'=args->>'token' AND d->'answers'->side='null'::jsonb
 AND t>=(d->>'start')::bigint AND t<(d->>'deadline')::bigint THEN q:=d->'q';
 ELSIF d='null'::jsonb AND a<>'null'::jsonb AND a->'q'->>'token'=args->>'token' THEN
  i:=(a->>'i')::int;
  IF i<0 OR i>=jsonb_array_length(m) OR NOT academy_arena_online.adj(s,m,i,side) OR (s->'owners'->>i)::int<>-1 THEN RAISE EXCEPTION 'El territorio ya no está disponible'; END IF;
  q:=a->'q';
 ELSE RAISE EXCEPTION 'La pregunta ya no está disponible'; END IF;
 IF choice IS NULL OR choice<0 OR choice>=jsonb_array_length(q->'opts') THEN RAISE EXCEPTION 'Respuesta inválida'; END IF;
 IF amount>(academy_arena_online.op_wallet(p_uid)->>'available')::numeric THEN RAISE EXCEPTION 'No tienes suficientes OP disponibles'; END IF;
 ok:=choice=(q->>'answer')::int;
 INSERT INTO academy_arena_online.op_question_risk(room_id,uid,token,amount,correct) VALUES(p_room,p_uid,q->>'token',amount,ok);
 IF ok THEN
  s:=jsonb_set(s,array['tactic_bonus',side::text],to_jsonb(coalesce((s->'tactic_bonus'->>side)::numeric,0)+amount));
 END IF;
 RETURN jsonb_set(s,array['tactic_last',side::text],jsonb_build_object('token',q->>'token','amount',amount,'correct',ok));
END $$;
REVOKE ALL ON FUNCTION academy_arena_online.tactic_answer(jsonb,jsonb,uuid,uuid,integer,jsonb,bigint) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION academy_arena_online.check_mode(s jsonb, m jsonb, nowms bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare mode text:=coalesce(s->>'mode','classic'); a numeric:=academy_arena_online.area(s,m,0); b numeric:=academy_arena_online.area(s,m,1); c0 int; c1 int;
begin
 if s->'winner'<>'null'::jsonb then return s;end if;
 if mode='territory' then
  if a=0 or b=0 then return academy_arena_online.finish_mode(s,case when a>b then 0 when b>a then 1 else -1 end,'elimination');end if;
  if nowms is not null and s->>'ends_at' is not null and nowms>=(s->>'ends_at')::bigint then
   a:=academy_arena_online.tactic_score(s,m,0);b:=academy_arena_online.tactic_score(s,m,1);
   return academy_arena_online.finish_mode(s,case when a>b then 0 when b>a then 1 else -1 end,case when s->>'tactics'='true' then 'tactic_time' else 'time' end);
  end if;
 else
  select ord::int-1 into c0 from jsonb_array_elements(m) with ordinality x(v,ord) where v->>'base'='player';
  select ord::int-1 into c1 from jsonb_array_elements(m) with ordinality x(v,ord) where v->>'base'='ai';
  if (s->'owners'->>c1)::int=0 then return academy_arena_online.finish_mode(s,0,'flag');end if;
  if (s->'owners'->>c0)::int=1 then return academy_arena_online.finish_mode(s,1,'flag');end if;
  if mode='classic' and a>=70 then return academy_arena_online.finish_mode(s,0,'area');end if;
  if mode='classic' and b>=70 then return academy_arena_online.finish_mode(s,1,'area');end if;
 end if;
 return s;
end $function$;
CREATE OR REPLACE FUNCTION academy_arena_online.async_resolve_action(s jsonb, m jsonb, actor integer, next_side integer, t bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare n int:=coalesce((s->>'turn_count')::int,0)+1; a numeric;b numeric;q jsonb;
begin
 s:=s||jsonb_build_object('turn_count',n);
 if s->'winner'<>'null'::jsonb then return s; end if;
 if s->>'mode'='territory' and n>=20 then
  a:=academy_arena_online.tactic_score(s,m,0); b:=academy_arena_online.tactic_score(s,m,1);
  if a<>b then return academy_arena_online.finish_mode(s,case when a>b then 0 else 1 end,case when s->>'tactics'='true' then 'tactic_turn_limit' else 'async_turn_limit' end); end if;
  q:=academy_arena_online.next_question(s,3);
  if q is null then raise exception 'Banco incompleto'; end if;
  s:=academy_arena_online.remember_question(s,q);
  s:=academy_arena_online.event(s,jsonb_build_object('type','sudden_death','i',-1));
  s:=s||jsonb_build_object('sudden_death',true,'duel',jsonb_build_object('i',-1,'attacker',next_side,'defender',1-next_side,'need',1,'round',1,'score','[0,0]'::jsonb,'q',q,'answers','[null,null]'::jsonb,'start',null,'deadline',null,'phase','await_open','sudden',true,'streak',true));
 end if;
 if next_side=actor then return s; end if;
 return academy_arena_online.async_switch(s,next_side,t);
end $function$;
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
   (nowms-started>=180000 and nowms-last_capture>=90000 and s->>'tactics' IS DISTINCT FROM 'true' and (s->>'mode'<>'territory' or nowms<coalesce((s->>'ends_at')::bigint,nowms+1)))
   or (coalesce(s->>'mode','classic')<>'territory' and nowms-started>=480000)
   or (s->>'mode'='territory' and nowms>=coalesce((s->>'ends_at')::bigint,nowms+1) and academy_arena_online.tactic_score(s,m,0)=academy_arena_online.tactic_score(s,m,1))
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
end $function$;
CREATE OR REPLACE FUNCTION academy_arena_online.api(action text, args jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare uid uuid:=auth.uid(); master boolean:=academy_arena_private.allowed(); r academy_arena_online.rooms; m jsonb; s jsonb; a jsonb; d jsonb; q jsonb; prev jsonb; nowms bigint:=floor(extract(epoch from clock_timestamp())*1000)::bigint;
 side int; i int; choice int; cnt int; ok boolean; target uuid; code text; mid uuid; data jsonb; qmode text; qmap text;
begin
 if uid is null or not academy_arena_online.allowed() then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 perform academy_arena_online.presence_touch(uid);
 perform set_config('academy.tactic_client',case when args->>'client_tactic'='true' then 'true' else 'false' end,true);
 -- Serialize wallet usage with the existing challenge reservation path BEFORE locking the room.
 if action='answer' and academy_arena_online.op_amount(args->'question_op')>0 then
  perform pg_advisory_xact_lock(hashtextextended(uid::text,5221));
 end if;
 if action='invite' then
  if not master then raise exception 'Solo Máster'; end if;
  select u.id into target from auth.users u where lower(btrim(u.email))=lower(btrim(args->>'email')) and (exists(select 1 from public.academy_profiles p where p.user_id=u.id) or exists(select 1 from public.academy_staff s where s.user_id=u.id and s.active and s.role='supervisor')) limit 1;
  if target is null then raise exception 'No se encontró una cuenta registrada'; end if;
  insert into academy_arena_online.testers(uid) values(target) on conflict do nothing;
  return jsonb_build_object('ok',true);


 elsif action='matchmake' then
  qmode:=case when args->>'mode'='territory' then 'territory' else 'flag' end;
  perform pg_advisory_xact_lock(hashtextextended(uid::text,5221));
  perform pg_advisory_xact_lock(hashtextextended('academy_arena_matchmaking:'||qmode,5222));
  perform academy_arena_online.settle_due(array[uid],nowms);
  -- An existing active queue or pairing wins over a second request.
  select * into r from academy_arena_online.rooms x where uid in(x.p1,x.p2) and x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and x.updated_at>now()-interval '2 hours' order by x.created_at desc limit 1 for update;
  if found then
   if not coalesce((r.state->>'matchmaking')::boolean,false) then raise exception 'Ya tienes una partida abierta. Continúala desde Partidas.';end if;
   if r.status='waiting' and r.p1=uid then
    update academy_arena_online.rooms x set state=x.state||jsonb_build_object('queue_expires_at',nowms+25000),updated_at=clock_timestamp() where x.id=r.id returning * into r;
   end if;
   return academy_arena_online.view_room(r,case when uid=r.p1 then 0 else 1 end,nowms);
  end if;
  -- Only users who explicitly joined the search queue and still send heartbeats.
  select * into r from academy_arena_online.rooms x
   where x.status='waiting' and x.p2 is null and x.p1<>uid and coalesce((x.state->>'matchmaking')::boolean,false)
    and x.state->>'mode'=qmode and (x.state->>'queue_expires_at')::bigint>nowms
    and academy_arena_online.member(x.p1)
   order by x.created_at,x.id limit 1 for update;
  if found then
   update academy_arena_online.rooms x set p2=uid,status='playing',state=(x.state-'queue_expires_at')||jsonb_build_object('started_at',nowms,'last_capture_at',nowms,'ends_at',case when qmode='territory' then nowms+600000 else null end),updated_at=clock_timestamp() where x.id=r.id returning * into r;
   return academy_arena_online.view_room(r,1,nowms);
  end if;
  select id,regions into qmap,m from academy_arena_online.maps x where academy_arena_online.map_mode_allowed(x.id,qmode) order by random() limit 1;
  if qmap is null then raise exception 'No hay mapas disponibles';end if;
  code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  select jsonb_build_object('owners',jsonb_agg(case when v->>'base'='player' then 0 when v->>'base'='ai' then 1 else -1 end order by ord),
   'attempts','[null,null]'::jsonb,'duel',null,'winner',null,'events','[]'::jsonb,
   'stats','[{"correct":0,"total":0,"topics":{}},{"correct":0,"total":0,"topics":{}}]'::jsonb,'messages','["Selecciona un territorio","Selecciona un territorio"]'::jsonb)
   into s from jsonb_array_elements(m) with ordinality x(v,ord);
  insert into academy_arena_online.rooms(map,code,p1,state) values(qmap,code,uid,s||jsonb_build_object('mode',qmode,'matchmaking',true,'queue_expires_at',nowms+25000)) returning * into r;
  return academy_arena_online.view_room(r,0,nowms);
 elsif action='cancel_matchmaking' then
  perform pg_advisory_xact_lock(hashtextextended(uid::text,5221));
  select * into r from academy_arena_online.rooms x where uid in (x.p1,x.p2) and x.status in ('waiting','playing') and coalesce((x.state->>'matchmaking')::boolean,false) order by x.created_at desc limit 1 for update;
  if not found then return jsonb_build_object('status','cancelled');end if;
  if r.status='waiting' and uid=r.p1 then update academy_arena_online.rooms x set status='cancelled',updated_at=clock_timestamp() where x.id=r.id returning * into r;end if;
  return academy_arena_online.view_room(r,case when uid=r.p1 then 0 else 1 end,nowms);
 elsif action='list' then
  perform academy_arena_online.settle_due(array[uid],nowms);
  return jsonb_build_object('master',master,'rooms',coalesce((select jsonb_agg(v order by v->>'date' desc) from (
  select jsonb_build_object('id',x.id,'map',x.map,'mode',coalesce(x.state->>'mode','classic'),'status',x.status,'mine',true,'async',coalesce(x.state->>'async','false')='true','turn_deadline',x.state->'turn_deadline','awaiting_you',(x.state->>'turn')::int=case when uid=x.p1 then 0 else 1 end,'turn_serial',x.state->'turn_serial','matchmaking',coalesce((x.state->>'matchmaking')::boolean,false),'code',case when x.p1=uid and x.status='waiting' and not coalesce((x.state->>'matchmaking')::boolean,false) then x.code else null end,'p1',coalesce(academy_arena_online.display_name(x.p1),'Jugador 1'),'p2',coalesce(academy_arena_online.display_name(x.p2),'Por confirmar'),'date',x.created_at,'winner',x.state->'winner') v
  from academy_arena_online.rooms x where uid in (x.p1,x.p2) and x.status in ('waiting','playing') order by x.created_at desc limit 40) z),'[]'::jsonb));
 elsif action='personal_history' then
  perform academy_arena_online.settle_due(array[uid],nowms);
  with matches as (
   select x.id,x.map,coalesce(x.state->>'mode','classic') mode,x.updated_at date,x.state->>'reason' reason,coalesce(x.state->>'async','false')='true' as async,coalesce(academy_arena_online.display_name(case when uid=x.p1 then x.p2 else x.p1 end),'Participante') opponent,
   case when (x.state->>'winner')::int=-1 then 'draw' when (x.state->>'winner')::int=case when uid=x.p1 then 0 else 1 end then 'victory' else 'defeat' end result
   from academy_arena_online.rooms x where uid in(x.p1,x.p2) and x.p2 is not null and x.status='finished' and x.state->>'winner' is not null
  ), page as (select * from matches order by date desc,id desc limit 12 offset greatest(0,least(100000,coalesce((args->>'offset')::int,0))))
  select jsonb_build_object('played',count(*),'wins',count(*) filter(where result='victory'),'losses',count(*) filter(where result='defeat'),'draws',count(*) filter(where result='draw'),'rows',coalesce((select jsonb_agg(to_jsonb(page) order by date desc,id desc) from page),'[]'::jsonb)) into data from matches;
  return data;
 elsif action='master_history' then
  if not master then raise exception 'Solo Máster' using errcode='42501';end if;
  perform academy_arena_online.settle_due(null::uuid[],nowms);
  with named as (
   select x.id,x.map,coalesce(x.state->>'mode','classic') mode,x.status,coalesce(x.state->>'async','false')='true' as async,x.created_at started_at,x.updated_at date,
    academy_arena_online.display_name(x.p1) p1,academy_arena_online.display_name(x.p2) p2,
    (x.state->>'winner')::int winner,x.state->>'reason' reason,
    jsonb_build_array(academy_arena_online.area(x.state,m0.regions,0),academy_arena_online.area(x.state,m0.regions,1)) areas,
    x.state->'stats' stats,jsonb_array_length(coalesce(x.state->'events','[]'::jsonb)) events
   from academy_arena_online.rooms x join academy_arena_online.maps m0 on m0.id=x.map
   where x.p2 is not null and x.status=case when args->>'status'='playing' then 'playing' else 'finished' end
  ), filtered as (select * from named where strpos(lower(coalesce(p1,'')||' '||coalesce(p2,'')),lower(left(btrim(coalesce(args->>'query','')),100)))>0 or btrim(coalesce(args->>'query',''))=''),
  page as (select * from filtered order by date desc,id desc limit 12 offset greatest(0,least(100000,coalesce((args->>'offset')::int,0))))
  select jsonb_build_object('total',count(*),'rows',coalesce((select jsonb_agg(to_jsonb(page) order by date desc,id desc) from page),'[]'::jsonb)) into data from filtered;
  return data;
 elsif action='master_replay' then
  if not master then raise exception 'Solo Máster' using errcode='42501';end if;
  perform academy_arena_online.settle_due(null::uuid[],nowms);
  mid:=(args->>'id')::uuid;
  select * into r from academy_arena_online.rooms x where x.id=mid and x.p2 is not null and x.status in ('playing','finished');
  if not found then raise exception 'Partida no disponible' using errcode='42501';end if;
  s:=r.state;
  select regions into m from academy_arena_online.maps where id=r.map;
  return jsonb_build_object('id',r.id,'map',r.map,'mode',coalesce(s->>'mode','classic'),'status',r.status,'async',coalesce(s->>'async','false')='true','turn',s->'turn','turn_deadline',s->'turn_deadline','started_at',r.created_at,'date',r.updated_at,'p1',academy_arena_online.display_name(r.p1),'p2',academy_arena_online.display_name(r.p2),'winner',s->'winner','reason',s->'reason','owners',s->'owners','areas',jsonb_build_array(academy_arena_online.area(s,m,0),academy_arena_online.area(s,m,1)),'stats',s->'stats','events',coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('type',e->'type','i',e->'i','side',e->'side','winner',e->'winner','attacker',e->'attacker','round',e->'round','reason',e->'reason')) order by ord) from jsonb_array_elements(coalesce(s->'events','[]'::jsonb)) with ordinality ev(e,ord)),'[]'::jsonb));
 elsif action='create' then
  select regions into m from academy_arena_online.maps where id=args->>'map';
  if m is null or not academy_arena_online.map_mode_allowed(args->>'map',academy_arena_online.mode(args->>'mode')) then raise exception 'El mapa no corresponde al modo de partida';end if;
  perform pg_advisory_xact_lock(hashtextextended(uid::text,5221));
  perform academy_arena_online.settle_due(array[uid],nowms);
  if exists(select 1 from academy_arena_online.rooms x where x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and uid in (x.p1,x.p2) and x.updated_at>now()-interval '2 hours') then raise exception 'Ya tienes una partida abierta';end if;
  code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  select jsonb_build_object('owners',jsonb_agg(case when v->>'base'='player' then 0 when v->>'base'='ai' then 1 else -1 end order by ord),
   'attempts','[null,null]'::jsonb,'duel',null,'winner',null,'events','[]'::jsonb,
   'stats','[{"correct":0,"total":0,"topics":{}},{"correct":0,"total":0,"topics":{}}]'::jsonb,'messages','["Selecciona un territorio","Selecciona un territorio"]'::jsonb)
   into s from jsonb_array_elements(m) with ordinality x(v,ord);
  insert into academy_arena_online.rooms(map,code,p1,state) values(args->>'map',code,uid,s||jsonb_build_object('mode',academy_arena_online.mode(args->>'mode'))) returning * into r;
  return academy_arena_online.view_room(r,0,nowms);
 elsif action='join' then
  perform pg_advisory_xact_lock(hashtextextended(uid::text,5221));
  select * into r from academy_arena_online.rooms x where x.code=upper(btrim(args->>'code')) for update;
  if not found or r.status<>'waiting' or coalesce((r.state->>'matchmaking')::boolean,false) or r.p1=uid or r.created_at<now()-interval '2 hours' then raise exception 'Código inválido o sala no disponible';end if;
  perform academy_arena_online.settle_due(array[uid],nowms);
  if exists(select 1 from academy_arena_online.rooms x where x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and uid in (x.p1,x.p2) and x.updated_at>now()-interval '2 hours') then raise exception 'Ya tienes una partida abierta';end if;
  update academy_arena_online.rooms x set p2=uid,status='playing',state=x.state||jsonb_build_object('started_at',nowms,'last_capture_at',nowms,'ends_at',case when x.state->>'mode'='territory' then nowms+600000 else null end),updated_at=clock_timestamp() where x.id=r.id returning * into r;
  return academy_arena_online.view_room(r,1,nowms);
 end if;
 mid:=(args->>'id')::uuid;
 select * into r from academy_arena_online.rooms x where x.id=mid for update;
 if not found or (uid<>r.p1 and uid is distinct from r.p2 and not master) then raise exception 'Partida no disponible' using errcode='42501';end if;
 side:=case when uid=r.p1 then 0 when uid=r.p2 then 1 else -1 end;
 if side<0 and action<>'state' then raise exception 'Solo lectura';end if;
 select regions into m from academy_arena_online.maps where id=r.map;
 s:=r.state;prev:=s;nowms:=floor(extract(epoch from clock_timestamp())*1000)::bigint;
 if r.status='playing' then s:=academy_arena_online.question_context(s,r.id,r.p1,r.p2);end if;
 if r.status='playing' and s->>'async'='true' then
  if args->>'client_async' is distinct from 'true' then raise exception 'Actualiza Academy para jugar partidas por turnos'; end if;
  -- No existing realtime timer or action can run on a turn-based room.
  nowms:=floor(extract(epoch from clock_timestamp())*1000)::bigint;
  s:=academy_arena_online.async_tick(s,m,nowms);
  if action='answer' and academy_arena_online.op_amount(args->'question_op')>0 then s:=academy_arena_online.tactic_answer(s,m,r.id,uid,side,args,nowms);end if;
  s:=academy_arena_online.async_action(s,m,side,action,args,nowms);
  r.status:=case when s->'winner'<>'null'::jsonb then 'finished' when coalesce((s->>'async_cancelled')::boolean,false) then 'cancelled' else 'playing' end;
  if r.state is distinct from s then
   update academy_arena_online.rooms x set state=s,status=r.status,updated_at=clock_timestamp() where x.id=r.id returning * into r;
  end if;
  return academy_arena_online.view_room(r,side,nowms);
 end if;
 if r.status='waiting' and action='quit' and side=0 then r.status:='cancelled';
 elsif r.status='playing' then
  s:=academy_arena_online.tick(s,m,nowms);
  if s->'winner'<>'null'::jsonb then r.status:='finished';
  elsif action='quit' and side>=0 then s:=academy_arena_online.finish_mode(s,1-side,'abandoned');r.status:='finished';
  elsif side>=0 then
   d:=s->'duel';a:=s->'attempts'->side;
   if action='target' and d='null'::jsonb and a='null'::jsonb then
    i:=(args->>'target')::int;
    if i is null or i<0 or i>=jsonb_array_length(m) or not academy_arena_online.adj(s,m,i,side) or (s->'owners'->>i)::int=side then raise exception 'Territorio no disponible';end if;
    if (s->'owners'->>i)::int=1-side then s:=academy_arena_online.duel(s,m,i,side,nowms);
    else
     q:=academy_arena_online.next_question(s,(m->i->>'questions')::int);if q is null then raise exception 'Banco incompleto';end if;
     s:=academy_arena_online.remember_question(s,q);
     a:=jsonb_build_object('i',i,'done',0,'need',(m->i->>'questions')::int,'q',q);
     s:=jsonb_set(s,array['attempts',side::text],a);
    end if;
   elsif action='cancel' and d='null'::jsonb then s:=jsonb_set(s,array['attempts',side::text],'null');
   elsif action='answer' then
    if academy_arena_online.op_amount(args->'question_op')>0 then s:=academy_arena_online.tactic_answer(s,m,r.id,uid,side,args,nowms);end if;
    choice:=(args->>'choice')::int;
    if d<>'null'::jsonb and d->>'phase'='question' and d->'q'->>'token'=args->>'token' and d->'answers'->side='null'::jsonb
      and nowms between (d->>'start')::bigint and (d->>'deadline')::bigint and choice>=0 and choice<jsonb_array_length(d->'q'->'opts') then
      d:=jsonb_set(d,array['answers',side::text],jsonb_build_object('at',nowms,'choice',choice));s:=jsonb_set(s,'{duel}',d);s:=academy_arena_online.tick(s,m,nowms);
    elsif d='null'::jsonb and a<>'null'::jsonb and a->'q'->>'token'=args->>'token' and choice>=0 and choice<jsonb_array_length(a->'q'->'opts') then
     i:=(a->>'i')::int;
     if not academy_arena_online.adj(s,m,i,side) or (s->'owners'->>i)::int<>-1 then s:=jsonb_set(s,array['attempts',side::text],'null');
     else
      ok:=choice=(a->'q'->>'answer')::int;s:=academy_arena_online.record_answer(s,side,ok,a->'q'->>'category');s:=academy_arena_online.record_error(s,side,ok,a->'q',choice);cnt:=(a->>'done')::int+1;
      if not ok then
       s:=jsonb_set(s,array['attempts',side::text],'null');s:=jsonb_set(s,array['messages',side::text],to_jsonb('Incorrecto: '||(a->'q'->'opts'->>((a->'q'->>'answer')::int))));
      elsif cnt>=(a->>'need')::int then
       s:=jsonb_set(s,array['attempts',side::text],'null');
       s:=academy_arena_online.capture(s,m,i,side);
       s:=jsonb_set(s,array['messages',side::text],to_jsonb('¡Conquistaste '||(m->i->>'name')||'!'));
       if s->'winner'='null'::jsonb and (s->'attempts'->(1-side)->>'i')::int=i then
        if academy_arena_online.adj(s,m,i,1-side) then s:=academy_arena_online.duel(s,m,i,1-side,nowms);else s:=jsonb_set(s,array['attempts',(1-side)::text],'null');end if;
       end if;
      else
       q:=academy_arena_online.next_question(s,(m->i->>'questions')::int,a->'q'->>'id');if q is null then raise exception 'Banco incompleto';end if;
       s:=academy_arena_online.remember_question(s,q);
       s:=jsonb_set(s,array['attempts',side::text],a||jsonb_build_object('done',cnt,'q',q));
      end if;
     end if;
    end if;
   end if;
  end if;
 end if;
 if s->'winner'<>'null'::jsonb then r.status:='finished';end if;
 if r.state is distinct from s or action='quit' then
   update academy_arena_online.rooms x set state=s,status=r.status,updated_at=clock_timestamp() where x.id=r.id returning * into r;
 end if;
 return academy_arena_online.view_room(r,side,nowms);
end $function$;
CREATE OR REPLACE FUNCTION academy_arena_online.challenge_api(action text, args jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare caller uuid:=auth.uid(); dest uuid; ch academy_arena_online.challenges; r academy_arena_online.rooms; mid uuid; m jsonb; s jsonb; code text; nowms bigint:=floor(extract(epoch from clock_timestamp())*1000)::bigint; result jsonb; lock1 uuid; lock2 uuid; stake bigint:=0;
begin
 if caller is null or not academy_arena_online.member(caller) then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 perform academy_arena_online.presence_touch(caller);
 perform set_config('academy.tactic_client',case when args->>'client_tactic'='true' then 'true' else 'false' end,true);
 if action='wallet' then
  perform academy_arena_online.settle_due(array[caller],nowms);
  return academy_arena_online.op_wallet(caller);
 elsif action='directory' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',x.uid,'name',academy_arena_online.display_name(x.uid),'role',coalesce(st.role,'promoter'),'online',academy_arena_online.is_present(x.uid),'ollie',case when a.starter_ollie in ('rana','llamas','alas') then a.starter_ollie when (u.raw_user_meta_data->>'starter_ollie') in ('rana','llamas','alas') then u.raw_user_meta_data->>'starter_ollie' else null end) order by academy_arena_online.display_name(x.uid)) from (select p.user_id uid from public.academy_profiles p union select a.id from public.asesores a union select s.user_id from public.academy_staff s where s.active) x left join public.academy_staff st on st.user_id=x.uid and st.active left join public.asesores a on a.id=x.uid left join auth.users u on u.id=x.uid where x.uid<>caller and academy_arena_online.member(x.uid) and not exists(select 1 from public.academy_staff m where m.user_id=x.uid and m.active and m.role='master')),'[]'::jsonb);
 elsif action='inbox' then
  perform academy_arena_online.settle_due(array[caller],nowms);
  return coalesce((select jsonb_agg(v order by v->>'created_at' desc) from (
   select jsonb_build_object('id',c.id,'direction',case when c.sender=caller then 'sent' else 'received' end,'name',academy_arena_online.display_name(case when c.sender=caller then c.recipient else c.sender end),'map',c.map,'mode',c.mode,'status',case when c.status='pending' and c.expires_at<=now() then 'expired' else c.status end,'created_at',c.created_at,'expires_at',c.expires_at,'room_id',c.room_id,'room_status',rm.status,'stake_op',c.stake_op,'stake_async',c.stake_async,'seen',c.seen_sender,'async',coalesce(rm.state->>'async','false')='true','turn_deadline',rm.state->'turn_deadline','turn_serial',rm.state->'turn_serial','reason',rm.state->'reason','awaiting_you',rm.status='playing' and (rm.state->>'turn')::int=case when caller=rm.p1 then 0 else 1 end) v
   from academy_arena_online.challenges c left join academy_arena_online.rooms rm on rm.id=c.room_id where caller in(c.sender,c.recipient) order by c.created_at desc limit 60) d),'[]'::jsonb);
 elsif action='send' then
  dest:=(args->>'recipient')::uuid;
  stake:=academy_arena_online.op_amount(args->'stake_op');
  if dest=caller or not academy_arena_online.member(dest) or exists(select 1 from public.academy_staff m where m.user_id=dest and m.active and m.role='master') then raise exception 'Participante no disponible';end if;
  if not exists(select 1 from academy_arena_online.maps x where x.id=args->>'map') or not academy_arena_online.map_mode_allowed(args->>'map',academy_arena_online.mode(args->>'mode')) then raise exception 'El mapa no corresponde al modo de partida';end if;
  perform pg_advisory_xact_lock(hashtextextended(least(caller,dest)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(caller,dest)::text,5221));
  update academy_arena_online.challenges c set status='expired' where c.status='pending' and c.expires_at<=now() and (c.sender=caller or c.recipient=caller or c.sender=dest or c.recipient=dest);
  if exists(select 1 from academy_arena_online.challenges c where c.status='pending' and ((c.sender=caller and c.recipient=dest) or (c.sender=dest and c.recipient=caller))) then raise exception 'Ya existe un reto pendiente entre ustedes';end if;
  if (select count(*) from academy_arena_online.challenges c where c.sender=caller and c.created_at>now()-interval '1 minute')>=5 then raise exception 'Espera un minuto antes de enviar otro reto';end if;
  if (select count(*) from academy_arena_online.challenges c where c.sender=caller and c.status='pending' and c.expires_at>now())>=5 then raise exception 'Ya tienes cinco retos pendientes';end if;
  perform academy_arena_online.settle_due(array[caller,dest],nowms);
  if stake>0 then
   if args->>'client_op' is distinct from 'true' then raise exception 'Actualiza Academy para competir con OP'; end if;
   if stake>(academy_arena_online.op_wallet(caller)->>'available')::numeric then raise exception 'No tienes suficientes OP disponibles'; end if;
   insert into academy_arena_online.challenges(sender,recipient,map,mode,expires_at,stake_op,stake_async)
   values(caller,dest,args->>'map',academy_arena_online.mode(args->>'mode'),now()+interval '48 hours',stake,coalesce((args->>'async')::boolean,false) or not academy_arena_online.is_present(dest)) returning * into ch;
   return jsonb_build_object('id',ch.id,'status',ch.status,'stake_op',ch.stake_op,'expires_at',ch.expires_at);
  end if;
  if args->>'client_async'='true' and (coalesce((args->>'async')::boolean,false) or not academy_arena_online.is_present(dest)) then
   insert into academy_arena_online.challenges(sender,recipient,map,mode,expires_at) values(caller,dest,args->>'map',academy_arena_online.mode(args->>'mode'),now()+interval '48 hours') returning * into ch;
   r:=academy_arena_online.async_start_room(ch,0,nowms);
   return jsonb_build_object('id',ch.id,'status','accepted','async',true,'room',academy_arena_online.view_room(r,0,nowms));
  end if;
  if exists(select 1 from academy_arena_online.rooms x where x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and x.updated_at>now()-interval '2 hours' and (caller in(x.p1,x.p2) or dest in(x.p1,x.p2))) then raise exception 'Uno de los participantes ya tiene una partida abierta';end if;
  insert into academy_arena_online.challenges(sender,recipient,map,mode) values(caller,dest,args->>'map',academy_arena_online.mode(args->>'mode')) returning * into ch;
  return jsonb_build_object('id',ch.id,'status',ch.status,'expires_at',ch.expires_at);
 end if;
 select * into ch from academy_arena_online.challenges c where c.id=(args->>'id')::uuid;
 if not found or caller not in(ch.sender,ch.recipient) then raise exception 'Reto no disponible' using errcode='42501';end if;
 if action in ('accept','start_async','decline','cancel') then
  perform pg_advisory_xact_lock(hashtextextended(least(ch.sender,ch.recipient)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(ch.sender,ch.recipient)::text,5221));
 end if;
 select * into ch from academy_arena_online.challenges c where c.id=ch.id for update;
 if not found or caller not in(ch.sender,ch.recipient) then raise exception 'Reto no disponible' using errcode='42501';end if;
 if action='seen' then
  if caller<>ch.sender or ch.status<>'accepted' then raise exception 'Reto no disponible';end if;
  update academy_arena_online.challenges c set seen_sender=true where c.id=ch.id;return jsonb_build_object('ok',true);
 elsif action='enter' then
  if ch.status<>'accepted' or ch.room_id is null then raise exception 'La partida no está disponible';end if;
  if caller=ch.sender then update academy_arena_online.challenges c set seen_sender=true where c.id=ch.id;end if;
  perform academy_arena_online.settle_due(array[caller],nowms);
  select * into r from academy_arena_online.rooms x where x.id=ch.room_id;
  if r.state->>'async'='true' and r.status='playing' and args->>'client_async' is distinct from 'true' then raise exception 'Actualiza Academy para jugar partidas por turnos'; end if;
  return academy_arena_online.view_room(r,case when caller=r.p1 then 0 else 1 end,nowms);
 end if;
 if ch.status<>'pending' or ch.expires_at<=clock_timestamp() then raise exception 'Este reto ya no está pendiente';end if;
 if action='decline' and caller=ch.recipient then
  update academy_arena_online.challenges c set status='declined' where c.id=ch.id;return jsonb_build_object('ok',true);
 elsif action='cancel' and caller=ch.sender then
  update academy_arena_online.challenges c set status='cancelled' where c.id=ch.id;return jsonb_build_object('ok',true);
 elsif (action='accept' and caller=ch.recipient) or (action='start_async' and caller=ch.sender) then
  if not academy_arena_online.member(ch.sender) then raise exception 'El rival ya no está autorizado';end if;
  perform pg_advisory_xact_lock(hashtextextended(least(ch.sender,ch.recipient)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(ch.sender,ch.recipient)::text,5221));
  perform academy_arena_online.settle_due(array[ch.sender,ch.recipient],nowms);
  if ch.stake_op>0 then
   if ch.expires_at<=clock_timestamp() then raise exception 'Este reto ya venció'; end if;
   if (academy_arena_online.op_wallet(ch.sender)->>'available')::numeric<0 then raise exception 'El rival ya no tiene saldo suficiente'; end if;
   if action<>'accept' or caller<>ch.recipient or args->>'client_op' is distinct from 'true' OR academy_arena_online.op_amount(args->'accept_stake')<>ch.stake_op then raise exception 'El rival debe aceptar explícitamente la cantidad de OP'; end if;
   if ch.stake_op>(academy_arena_online.op_wallet(caller)->>'available')::numeric then raise exception 'No tienes suficientes OP disponibles'; end if;
   -- The sender's amount is already reserved. The room creation commits both stakes atomically.
  end if;
  if action='start_async' and args->>'client_async' is distinct from 'true' then raise exception 'Actualiza Academy para jugar partidas por turnos'; end if;
  if args->>'client_async'='true' and (action='start_async' or ch.stake_async or not academy_arena_online.is_present(ch.sender)) then
   r:=academy_arena_online.async_start_room(ch,case when caller=ch.sender then 0 else 1 end,nowms);
   return academy_arena_online.view_room(r,case when caller=ch.sender then 0 else 1 end,nowms);
  end if;
  if exists(select 1 from academy_arena_online.rooms x where x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and x.updated_at>now()-interval '2 hours' and (ch.sender in(x.p1,x.p2) or ch.recipient in(x.p1,x.p2))) then raise exception 'Uno de ustedes ya tiene una partida abierta';end if;
  select regions into m from academy_arena_online.maps x where x.id=ch.map;
  select jsonb_build_object('owners',jsonb_agg(case when v->>'base'='player' then 0 when v->>'base'='ai' then 1 else -1 end order by ord),
   'attempts','[null,null]'::jsonb,'duel',null,'winner',null,'events','[]'::jsonb,
   'stats','[{"correct":0,"total":0,"topics":{}},{"correct":0,"total":0,"topics":{}}]'::jsonb,'messages','["Selecciona un territorio","Selecciona un territorio"]'::jsonb)
   into s from jsonb_array_elements(m) with ordinality a(v,ord);
  code:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,12));
  insert into academy_arena_online.rooms(map,code,p1,p2,status,state) values(ch.map,code,ch.sender,ch.recipient,'playing',s||jsonb_build_object('mode',ch.mode,'started_at',nowms,'last_capture_at',nowms,'ends_at',case when ch.mode='territory' then floor(extract(epoch from clock_timestamp())*1000)::bigint+600000 else null end)) returning * into r;
  update academy_arena_online.challenges c set status='accepted',room_id=r.id where c.id=ch.id;
  return academy_arena_online.view_room(r,1,nowms);
 end if;
 raise exception 'Acción no permitida' using errcode='42501';
end $function$;
CREATE OR REPLACE FUNCTION academy_arena_online.view_room(r academy_arena_online.rooms, side integer, nowms bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare s jsonb:=r.state; m jsonb; d jsonb; a jsonb; o jsonb; opponent int:=1-side; my_name text; other_name text;
begin
 select regions into m from academy_arena_online.maps where id=r.map;
 my_name:=academy_arena_online.display_name(case when side=1 then r.p2 else r.p1 end);
 other_name:=academy_arena_online.display_name(case when side=1 then r.p1 else r.p2 end);
 if side>=0 then
  a:=s->'attempts'->side;
  if a is not null and a<>'null'::jsonb then a:=jsonb_set(a,'{q}',(a->'q')-'answer'); end if;
 end if;
 d:=s->'duel';
 if d is not null and d<>'null'::jsonb then
  if side>=0 then
   d:=d||jsonb_build_object('submitted',d->'answers'->side<>'null'::jsonb);
   if d->>'phase'='feedback' then d:=d||jsonb_build_object('correctLabel',d->'q'->'opts'->((d->'q'->>'answer')::int));end if;
   if (s->>'async'='true' and (side<>(s->>'turn')::int or d->>'phase'<>'question' or r.status<>'playing')) or (d->>'phase'='question' and nowms<(d->>'start')::bigint) then d:=d-'q';else d:=jsonb_set(d,'{q}',(d->'q')-'answer');end if;
  else d:=d-'q';end if;
  d:=d-'answers';
 end if;
 select jsonb_agg(case when side<0 or r.status='finished' or (v::text)::int=side or academy_arena_online.adj(s,m,ord::int-1,side) then v else '-2'::jsonb end order by ord) into o from jsonb_array_elements(s->'owners') with ordinality x(v,ord);
 return jsonb_build_object('id',r.id,'code',case when coalesce((s->>'matchmaking')::boolean,false) then null else r.code end,'map',r.map,'mode',coalesce(s->>'mode','classic'),'ends_at',s->'ends_at','sudden_death',coalesce((s->>'sudden_death')::boolean,false),'matchmaking',coalesce((s->>'matchmaking')::boolean,false),'reason',s->'reason','areas',case when side<0 or r.status='finished' then jsonb_build_array(academy_arena_online.area(s,m,0),academy_arena_online.area(s,m,1)) else null end,'status',r.status,'tactics',coalesce(s->>'tactics','false')='true','tactic_scores',case when s->>'tactics'='true' then jsonb_build_array(academy_arena_online.tactic_score(s,m,0),academy_arena_online.tactic_score(s,m,1)) else null end,'tactic_bonus',s->'tactic_bonus','tactic_last',case when side>=0 then s->'tactic_last'->side else null end,'stake_op',coalesce((select c.stake_op from academy_arena_online.challenges c where c.room_id=r.id and c.stake_op>0),0),'async',coalesce(s->>'async','false')='true','turn',s->'turn','turn_deadline',s->'turn_deadline','turn_serial',s->'turn_serial','turn_count',s->'turn_count','side',side,'mine',my_name,'opponent',other_name,'owners',o,'area',case when side>=0 then academy_arena_online.area(s,m,side) else null end,'attempt',a,'duel',d,'stats',case when side>=0 then s->'stats'->side else s->'stats' end,'winner',s->'winner','now',nowms,'message',case when side>=0 then s->'messages'->side else null end,'events',case when side<0 or r.status='finished' then s->'events' else '[]'::jsonb end);
end $function$;
