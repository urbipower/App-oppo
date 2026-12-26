-- V16.52: private, server-authoritative asynchronous Conquista.
CREATE TABLE IF NOT EXISTS academy_arena_online.presence(
 uid uuid PRIMARY KEY, last_seen timestamptz NOT NULL
);
ALTER TABLE academy_arena_online.presence ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON academy_arena_online.presence FROM PUBLIC, anon, authenticated;
CREATE INDEX IF NOT EXISTS arena_async_active_deadline_idx ON academy_arena_online.rooms (((state->>'turn_deadline')::bigint)) WHERE status='playing' AND state->>'async'='true';

CREATE OR REPLACE FUNCTION academy_arena_online.presence_touch(u uuid)
RETURNS void LANGUAGE sql SET search_path=pg_catalog AS $$
 INSERT INTO academy_arena_online.presence(uid,last_seen)
 SELECT u,clock_timestamp() WHERE NOT EXISTS(SELECT 1 FROM academy_arena_online.presence WHERE uid=u AND last_seen>now()-interval '15 seconds')
 ON CONFLICT(uid) DO UPDATE SET last_seen=excluded.last_seen
 WHERE academy_arena_online.presence.last_seen<excluded.last_seen-interval '15 seconds'
$$;
CREATE OR REPLACE FUNCTION academy_arena_online.is_present(u uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT EXISTS(SELECT 1 FROM academy_arena_online.presence WHERE uid=u AND last_seen>now()-interval '75 seconds')
$$;
CREATE OR REPLACE FUNCTION academy_arena_online.async_switch(s jsonb, next_side int, t bigint)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
 SELECT s||jsonb_build_object('turn',next_side,'turn_deadline',t+172800000,'turn_serial',coalesce((s->>'turn_serial')::int,0)+1)
$$;

CREATE OR REPLACE FUNCTION academy_arena_online.async_start_room(ch academy_arena_online.challenges, first_side int, t bigint)
RETURNS academy_arena_online.rooms LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE m jsonb; s jsonb; r academy_arena_online.rooms;
BEGIN
 IF NOT academy_arena_online.member(ch.sender) OR NOT academy_arena_online.member(ch.recipient) THEN RAISE EXCEPTION 'Participante no disponible'; END IF;
 IF EXISTS(SELECT 1 FROM academy_arena_online.rooms x WHERE x.status='playing' AND x.state->>'async'='true' AND ((x.p1=ch.sender AND x.p2=ch.recipient) OR (x.p2=ch.sender AND x.p1=ch.recipient))) THEN RAISE EXCEPTION 'Ya tienen una partida por turnos'; END IF;
 IF (SELECT count(*) FROM academy_arena_online.rooms x WHERE x.status='playing' AND x.state->>'async'='true' AND ch.sender IN(x.p1,x.p2))>=3 OR
    (SELECT count(*) FROM academy_arena_online.rooms x WHERE x.status='playing' AND x.state->>'async'='true' AND ch.recipient IN(x.p1,x.p2))>=3 THEN RAISE EXCEPTION 'Uno de ustedes tiene tres partidas por turnos abiertas'; END IF;
 SELECT regions INTO m FROM academy_arena_online.maps WHERE id=ch.map;
 IF m IS NULL OR NOT academy_arena_online.map_mode_allowed(ch.map,ch.mode) THEN RAISE EXCEPTION 'Mapa no disponible'; END IF;
 SELECT jsonb_build_object('owners',jsonb_agg(case when v->>'base'='player' then 0 when v->>'base'='ai' then 1 else -1 end order by ord),
 'attempts','[null,null]'::jsonb,'duel',null,'winner',null,'events','[]'::jsonb,
 'stats','[{"correct":0,"total":0,"topics":{}},{"correct":0,"total":0,"topics":{}}]'::jsonb,'messages','["Selecciona un territorio","Selecciona un territorio"]'::jsonb)
 INTO s FROM jsonb_array_elements(m) WITH ORDINALITY a(v,ord);
 s:=academy_arena_online.async_switch(s||jsonb_build_object('async',true,'mode',ch.mode,'started_at',t,'last_capture_at',t,'turn_count',0,'ends_at',null),first_side,t);
 INSERT INTO academy_arena_online.rooms(map,code,p1,p2,status,state)
 VALUES(ch.map,upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),ch.sender,ch.recipient,'playing',s) RETURNING * INTO r;
 UPDATE academy_arena_online.challenges SET status='accepted',room_id=r.id,expires_at=clock_timestamp()+interval '48 hours',seen_sender=false WHERE id=ch.id;
 RETURN r;
END $$;

CREATE OR REPLACE FUNCTION academy_arena_online.async_finish_turn(s jsonb,m jsonb,actor int,t bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE n int:=coalesce((s->>'turn_count')::int,0)+1; a numeric; b numeric; q jsonb;
BEGIN
 s:=s||jsonb_build_object('turn_count',n);
 IF s->'winner'<>'null'::jsonb THEN RETURN s; END IF;
 IF s->>'mode'='territory' AND n>=20 THEN
  a:=academy_arena_online.area(s,m,0); b:=academy_arena_online.area(s,m,1);
  IF a<>b THEN RETURN academy_arena_online.finish_mode(s,case when a>b then 0 else 1 end,'async_turn_limit'); END IF;
  q:=academy_arena_online.next_question(s,3);
  IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
  s:=academy_arena_online.remember_question(s,q);
  s:=academy_arena_online.event(s,jsonb_build_object('type','sudden_death','i',-1));
  s:=s||jsonb_build_object('sudden_death',true,'duel',jsonb_build_object('i',-1,'attacker',1-actor,'defender',actor,'need',1,'round',1,'score','[0,0]'::jsonb,'q',q,'answers','[null,null]'::jsonb,'start',null,'deadline',null,'phase','await_open','sudden',true));
 END IF;
 RETURN academy_arena_online.async_switch(s,1-actor,t);
END $$;

CREATE OR REPLACE FUNCTION academy_arena_online.async_duel_answer(s jsonb,m jsonb,side int,choice int,t bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE d jsonb:=s->'duel'; q jsonb:=d->'q'; other int:=1-side; atk int:=(d->>'attacker')::int; def int:=(d->>'defender')::int; i int:=(d->>'i')::int;
 a jsonb; b jsonb; win int:=-1; ok0 boolean; ok1 boolean; score jsonb; round_n int:=(d->>'round')::int; need int:=(d->>'need')::int; nextq jsonb;
BEGIN
 IF choice IS NOT NULL THEN
  s:=academy_arena_online.record_answer(s,side,choice=(q->>'answer')::int,q->>'category');
  s:=academy_arena_online.record_error(s,side,choice=(q->>'answer')::int,q,choice);
 END IF;
 d:=jsonb_set(d,array['answers',side::text],jsonb_build_object('choice',choice,'elapsed',case when choice is null then 15000 else greatest(0,t-(d->>'start')::bigint) end));
 IF d->'answers'->other='null'::jsonb THEN
  s:=jsonb_set(s,'{duel}',d||jsonb_build_object('phase','await_open','start',null,'deadline',null));
  RETURN academy_arena_online.async_switch(s,other,t);
 END IF;
 a:=d->'answers'->0; b:=d->'answers'->1;
 ok0:=coalesce((a->>'choice')::int=(q->>'answer')::int,false); ok1:=coalesce((b->>'choice')::int=(q->>'answer')::int,false);
 IF ok0 AND NOT ok1 THEN win:=0;
 ELSIF ok1 AND NOT ok0 THEN win:=1;
 ELSIF ok0 AND ok1 AND abs((a->>'elapsed')::bigint-(b->>'elapsed')::bigint)>=100 THEN win:=case when (a->>'elapsed')::bigint<(b->>'elapsed')::bigint then 0 else 1 end; END IF;
 score:=d->'score';
 IF win>=0 THEN score:=jsonb_set(score,array[win::text],to_jsonb((score->>win)::int+1)); END IF;
 s:=academy_arena_online.event(s,jsonb_build_object('type','duel_round','i',i,'attacker',atk,'round',round_n,'winner',win));
 IF coalesce((d->>'sudden')::boolean,false) THEN
  IF win>=0 THEN RETURN academy_arena_online.finish_mode(s,win,'sudden_death'); END IF;
  IF round_n>=3 THEN RETURN academy_arena_online.finish_mode(s,-1,'sudden_death'); END IF;
 ELSIF round_n>=need THEN
  s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',case when (score->>atk)::int>(score->>def)::int then atk else def end));
  IF (score->>atk)::int>(score->>def)::int THEN s:=academy_arena_online.capture(s,m,i,atk); END IF;
  s:=s||jsonb_build_object('duel',null,'messages',jsonb_build_array('Disputa resuelta','Disputa resuelta'));
  RETURN academy_arena_online.async_finish_turn(s,m,atk,t);
 END IF;
 nextq:=academy_arena_online.next_question(s,case when i<0 then 3 else (m->i->>'questions')::int end,q->>'id');
 IF nextq IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
 s:=academy_arena_online.remember_question(s,nextq);
 s:=jsonb_set(s,'{duel}',d||jsonb_build_object('round',round_n+1,'score',score,'q',nextq,'answers','[null,null]'::jsonb,'phase','await_open','start',null,'deadline',null));
 RETURN academy_arena_online.async_switch(s,atk,t);
END $$;

CREATE OR REPLACE FUNCTION academy_arena_online.async_tick(s jsonb,m jsonb,t bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE side int:=(s->>'turn')::int; d jsonb:=s->'duel';
BEGIN
 IF s->'winner'<>'null'::jsonb OR coalesce((s->>'async_cancelled')::boolean,false) THEN RETURN s; END IF;
 IF t>=(s->>'turn_deadline')::bigint THEN
  IF coalesce((s->'stats'->(1-side)->>'total')::int,0)>0 THEN RETURN academy_arena_online.finish_mode(s,1-side,'inactivity'); END IF;
  RETURN s||jsonb_build_object('async_cancelled',true,'reason','unplayed','attempts','[null,null]'::jsonb,'duel',null);
 END IF;
 IF d->>'phase'='question' AND t>=(d->>'deadline')::bigint THEN
  RETURN academy_arena_online.async_duel_answer(s,m,side,null,t);
 END IF;
 RETURN s;
END $$;

CREATE OR REPLACE FUNCTION academy_arena_online.async_action(s jsonb,m jsonb,side int,action text,args jsonb,t bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path=pg_catalog AS $$
DECLARE a jsonb:=s->'attempts'->side; d jsonb:=s->'duel'; q jsonb; i int; choice int; cnt int; ok boolean;
BEGIN
 IF s->'winner'<>'null'::jsonb OR coalesce((s->>'async_cancelled')::boolean,false) OR side<0 OR action='state' THEN RETURN s; END IF;
 IF action='quit' THEN
  IF coalesce((s->'stats'->(1-side)->>'total')::int,0)>0 THEN RETURN academy_arena_online.finish_mode(s,1-side,'abandoned'); END IF;
  RETURN s||jsonb_build_object('async_cancelled',true,'reason','unplayed','attempts','[null,null]'::jsonb,'duel',null);
 END IF;
 IF side<>(s->>'turn')::int THEN RETURN s; END IF;
 IF action='target' AND d='null'::jsonb AND a='null'::jsonb THEN
  i:=(args->>'target')::int;
  IF i IS NULL OR i<0 OR i>=jsonb_array_length(m) OR NOT academy_arena_online.adj(s,m,i,side) OR (s->'owners'->>i)::int=side THEN RAISE EXCEPTION 'Territorio no disponible'; END IF;
  IF (s->'owners'->>i)::int=1-side THEN
   s:=academy_arena_online.duel(s,m,i,side,t);
   RETURN jsonb_set(s,'{duel}',(s->'duel')||jsonb_build_object('phase','await_open','start',null,'deadline',null));
  END IF;
  q:=academy_arena_online.next_question(s,(m->i->>'questions')::int); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
  s:=academy_arena_online.remember_question(s,q);
  RETURN jsonb_set(s,array['attempts',side::text],jsonb_build_object('i',i,'done',0,'need',(m->i->>'questions')::int,'q',q));
 ELSIF action='open_question' AND d->>'phase'='await_open' AND d->'answers'->side='null'::jsonb THEN
  RETURN jsonb_set(s,'{duel}',d||jsonb_build_object('phase','question','start',t,'deadline',least(t+15000,(s->>'turn_deadline')::bigint)));
 ELSIF action='cancel' AND d='null'::jsonb AND a<>'null'::jsonb THEN
  RETURN academy_arena_online.async_finish_turn(jsonb_set(s,array['attempts',side::text],'null'),m,side,t);
 ELSIF action='answer' THEN
  choice:=(args->>'choice')::int;
  IF d->>'phase'='question' AND d->'q'->>'token'=args->>'token' AND d->'answers'->side='null'::jsonb AND t<(d->>'deadline')::bigint AND choice>=0 AND choice<jsonb_array_length(d->'q'->'opts') THEN
   RETURN academy_arena_online.async_duel_answer(s,m,side,choice,t);
  ELSIF d='null'::jsonb AND a<>'null'::jsonb AND a->'q'->>'token'=args->>'token' AND choice>=0 AND choice<jsonb_array_length(a->'q'->'opts') THEN
   i:=(a->>'i')::int; ok:=choice=(a->'q'->>'answer')::int; cnt:=(a->>'done')::int+1;
   s:=academy_arena_online.record_answer(s,side,ok,a->'q'->>'category');
   s:=academy_arena_online.record_error(s,side,ok,a->'q',choice);
   IF NOT ok OR cnt>=(a->>'need')::int THEN
    s:=jsonb_set(s,array['attempts',side::text],'null');
    IF ok THEN
     s:=academy_arena_online.capture(s,m,i,side);
     s:=jsonb_set(s,array['messages',side::text],to_jsonb('¡Conquistaste '||(m->i->>'name')||'!'));
    ELSE s:=jsonb_set(s,array['messages',side::text],to_jsonb('Incorrecto: '||(a->'q'->'opts'->>((a->'q'->>'answer')::int)))); END IF;
    RETURN academy_arena_online.async_finish_turn(s,m,side,t);
   END IF;
   q:=academy_arena_online.next_question(s,(m->i->>'questions')::int,a->'q'->>'id'); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
   s:=academy_arena_online.remember_question(s,q);
   RETURN jsonb_set(s,array['attempts',side::text],a||jsonb_build_object('done',cnt,'q',q));
  END IF;
 END IF;
 RETURN s;
END $$;

REVOKE ALL ON FUNCTION academy_arena_online.presence_touch(uuid), academy_arena_online.is_present(uuid),
 academy_arena_online.async_switch(jsonb,int,bigint), academy_arena_online.async_start_room(academy_arena_online.challenges,int,bigint),
 academy_arena_online.async_finish_turn(jsonb,jsonb,int,bigint), academy_arena_online.async_duel_answer(jsonb,jsonb,int,int,bigint),
 academy_arena_online.async_tick(jsonb,jsonb,bigint), academy_arena_online.async_action(jsonb,jsonb,int,text,jsonb,bigint)
 FROM PUBLIC,anon,authenticated;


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
 return jsonb_build_object('id',r.id,'code',case when coalesce((s->>'matchmaking')::boolean,false) then null else r.code end,'map',r.map,'mode',coalesce(s->>'mode','classic'),'ends_at',s->'ends_at','sudden_death',coalesce((s->>'sudden_death')::boolean,false),'matchmaking',coalesce((s->>'matchmaking')::boolean,false),'reason',s->'reason','areas',case when side<0 or r.status='finished' then jsonb_build_array(academy_arena_online.area(s,m,0),academy_arena_online.area(s,m,1)) else null end,'status',r.status,'async',coalesce(s->>'async','false')='true','turn',s->'turn','turn_deadline',s->'turn_deadline','turn_serial',s->'turn_serial','turn_count',s->'turn_count','side',side,'mine',my_name,'opponent',other_name,'owners',o,'area',case when side>=0 then academy_arena_online.area(s,m,side) else null end,'attempt',a,'duel',d,'stats',case when side>=0 then s->'stats'->side else s->'stats' end,'winner',s->'winner','now',nowms,'message',case when side>=0 then s->'messages'->side else null end,'events',case when side<0 or r.status='finished' then s->'events' else '[]'::jsonb end);
end $function$
;

CREATE OR REPLACE FUNCTION academy_arena_online.settle_due(p_ids uuid[], nowms bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare row_v record; s jsonb;
begin
 update academy_arena_online.rooms r set status='cancelled',updated_at=clock_timestamp() where r.status='waiting' and coalesce((r.state->>'matchmaking')::boolean,false) and (r.state->>'queue_expires_at')::bigint<=nowms and (p_ids is null or r.p1=any(p_ids));
 for row_v in select r.id,r.p1,r.p2,r.state,m.regions from academy_arena_online.rooms r join academy_arena_online.maps m on m.id=r.map where r.status='playing' and coalesce(r.state->>'async','false')<>'true' and ((r.state->>'mode'='territory' and (r.state->>'ends_at')::bigint<=nowms) or coalesce((r.state->>'sudden_death')::boolean,false)) and (p_ids is null or r.p1=any(p_ids) or r.p2=any(p_ids)) for update of r skip locked loop
  s:=academy_arena_online.tick(academy_arena_online.question_context(row_v.state,row_v.id,row_v.p1,row_v.p2),row_v.regions,nowms);
  if s is distinct from row_v.state then update academy_arena_online.rooms set status=case when s->'winner'<>'null'::jsonb then 'finished' else 'playing' end,state=s,updated_at=clock_timestamp() where id=row_v.id;end if;
 end loop;
 for row_v in select r.id,r.p1,r.p2,r.state,m.regions from academy_arena_online.rooms r join academy_arena_online.maps m on m.id=r.map
  where r.status='playing' and r.state->>'async'='true'
   and ((r.state->>'turn_deadline')::bigint<=nowms or (r.state->'duel'->>'phase'='question' and (r.state->'duel'->>'deadline')::bigint<=nowms))
   and (p_ids is null or r.p1=any(p_ids) or r.p2=any(p_ids)) for update of r skip locked loop
  s:=academy_arena_online.async_tick(academy_arena_online.question_context(row_v.state,row_v.id,row_v.p1,row_v.p2),row_v.regions,nowms);
  if s is distinct from row_v.state then update academy_arena_online.rooms set status=case when s->'winner'<>'null'::jsonb then 'finished' when coalesce((s->>'async_cancelled')::boolean,false) then 'cancelled' else 'playing' end,state=s,updated_at=clock_timestamp() where id=row_v.id;end if;
 end loop;
end $function$
;

CREATE OR REPLACE FUNCTION academy_arena_online.challenge_api(action text, args jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare caller uuid:=auth.uid(); dest uuid; ch academy_arena_online.challenges; r academy_arena_online.rooms; mid uuid; m jsonb; s jsonb; code text; nowms bigint:=floor(extract(epoch from clock_timestamp())*1000)::bigint; result jsonb; lock1 uuid; lock2 uuid;
begin
 if caller is null or not academy_arena_online.member(caller) then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 perform academy_arena_online.presence_touch(caller);
 if action='directory' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',x.uid,'name',academy_arena_online.display_name(x.uid),'role',coalesce(st.role,'promoter'),'online',academy_arena_online.is_present(x.uid)) order by academy_arena_online.display_name(x.uid)) from (select p.user_id uid from public.academy_profiles p union select a.id from public.asesores a union select s.user_id from public.academy_staff s where s.active) x left join public.academy_staff st on st.user_id=x.uid and st.active where x.uid<>caller and academy_arena_online.member(x.uid)),'[]'::jsonb);
 elsif action='inbox' then
  perform academy_arena_online.settle_due(array[caller],nowms);
  return coalesce((select jsonb_agg(v order by v->>'created_at' desc) from (
   select jsonb_build_object('id',c.id,'direction',case when c.sender=caller then 'sent' else 'received' end,'name',academy_arena_online.display_name(case when c.sender=caller then c.recipient else c.sender end),'map',c.map,'mode',c.mode,'status',case when c.status='pending' and c.expires_at<=now() then 'expired' else c.status end,'created_at',c.created_at,'expires_at',c.expires_at,'room_id',c.room_id,'room_status',rm.status,'seen',c.seen_sender,'async',coalesce(rm.state->>'async','false')='true','turn_deadline',rm.state->'turn_deadline','turn_serial',rm.state->'turn_serial','reason',rm.state->'reason','awaiting_you',rm.status='playing' and (rm.state->>'turn')::int=case when caller=rm.p1 then 0 else 1 end) v
   from academy_arena_online.challenges c left join academy_arena_online.rooms rm on rm.id=c.room_id where caller in(c.sender,c.recipient) order by c.created_at desc limit 60) d),'[]'::jsonb);
 elsif action='send' then
  dest:=(args->>'recipient')::uuid;
  if dest=caller or not academy_arena_online.member(dest) then raise exception 'Participante no disponible';end if;
  if not exists(select 1 from academy_arena_online.maps x where x.id=args->>'map') or not academy_arena_online.map_mode_allowed(args->>'map',academy_arena_online.mode(args->>'mode')) then raise exception 'El mapa no corresponde al modo de partida';end if;
  perform pg_advisory_xact_lock(hashtextextended(least(caller,dest)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(caller,dest)::text,5221));
  update academy_arena_online.challenges c set status='expired' where c.status='pending' and c.expires_at<=now() and (c.sender=caller or c.recipient=caller or c.sender=dest or c.recipient=dest);
  if exists(select 1 from academy_arena_online.challenges c where c.status='pending' and ((c.sender=caller and c.recipient=dest) or (c.sender=dest and c.recipient=caller))) then raise exception 'Ya existe un reto pendiente entre ustedes';end if;
  if (select count(*) from academy_arena_online.challenges c where c.sender=caller and c.created_at>now()-interval '1 minute')>=5 then raise exception 'Espera un minuto antes de enviar otro reto';end if;
  if (select count(*) from academy_arena_online.challenges c where c.sender=caller and c.status='pending' and c.expires_at>now())>=5 then raise exception 'Ya tienes cinco retos pendientes';end if;
  perform academy_arena_online.settle_due(array[caller,dest],nowms);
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
 if ch.status<>'pending' or ch.expires_at<=now() then raise exception 'Este reto ya no está pendiente';end if;
 if action='decline' and caller=ch.recipient then
  update academy_arena_online.challenges c set status='declined' where c.id=ch.id;return jsonb_build_object('ok',true);
 elsif action='cancel' and caller=ch.sender then
  update academy_arena_online.challenges c set status='cancelled' where c.id=ch.id;return jsonb_build_object('ok',true);
 elsif (action='accept' and caller=ch.recipient) or (action='start_async' and caller=ch.sender) then
  if not academy_arena_online.member(ch.sender) then raise exception 'El rival ya no está autorizado';end if;
  perform pg_advisory_xact_lock(hashtextextended(least(ch.sender,ch.recipient)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(ch.sender,ch.recipient)::text,5221));
  perform academy_arena_online.settle_due(array[ch.sender,ch.recipient],nowms);
  if action='start_async' and args->>'client_async' is distinct from 'true' then raise exception 'Actualiza Academy para jugar partidas por turnos'; end if;
  if args->>'client_async'='true' and (action='start_async' or not academy_arena_online.is_present(ch.sender)) then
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
end $function$
;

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
 s:=r.state;prev:=s;
 if r.status='playing' then s:=academy_arena_online.question_context(s,r.id,r.p1,r.p2);end if;
 if r.status='playing' and s->>'async'='true' then
  if args->>'client_async' is distinct from 'true' then raise exception 'Actualiza Academy para jugar partidas por turnos'; end if;
  -- No existing realtime timer or action can run on a turn-based room.
  nowms:=floor(extract(epoch from clock_timestamp())*1000)::bigint;
  s:=academy_arena_online.async_tick(s,m,nowms);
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
end $function$
;

CREATE OR REPLACE FUNCTION academy_arena_online.team_results(p_supervisor uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare caller uuid:=auth.uid(); is_owner boolean:=academy_arena_private.allowed(); activity boolean:=false; progress boolean:=false; scope_id uuid; actor_role text;
begin
 if caller is null then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 if is_owner then
  scope_id:=p_supervisor;activity:=true;progress:=true;
  if scope_id is not null then
   select coalesce(s.can_activity,false),coalesce(s.can_progress,false) into activity,progress from public.academy_staff s where s.user_id=scope_id and s.role='supervisor' and s.active;
  end if;
 else
  select s.role,coalesce(s.can_activity,false),coalesce(s.can_progress,false) into actor_role,activity,progress from public.academy_staff s where s.user_id=caller and s.active and s.role='supervisor';
  if actor_role is distinct from 'supervisor' or (p_supervisor is not null and p_supervisor<>caller) then raise exception 'Acceso no autorizado' using errcode='42501';end if;
  scope_id:=caller;
 end if;
 if not coalesce(activity,false) and not coalesce(progress,false) then return jsonb_build_object('activity',false,'progress',false,'rows','[]'::jsonb);end if;
 return (with roster as (
 select t.advisor_id uid from public.academy_team t where scope_id is not null and t.supervisor_id=scope_id
 union select a.id from public.asesores a where scope_id is null
 union select p.user_id from public.academy_profiles p where scope_id is null
 union select s.user_id from public.academy_staff s where scope_id is null and s.active
 ), matches as (
 select r.id,r.updated_at date,r.map,coalesce(r.state->>'mode','territory') mode,x.uid,x.side,r.state->'stats'->x.side st,coalesce(r.state->'errors'->x.side,'[]'::jsonb) errs,(r.state->>'winner')::int winner,r.state->>'reason' reason,coalesce(r.state->>'async','false')='true' as async
 from academy_arena_online.rooms r cross join lateral (values(r.p1,0),(r.p2,1)) x(uid,side) join roster ro on ro.uid=x.uid where r.status='finished' and r.p2 is not null and r.state->>'winner' is not null
 ), totals as (
 select uid,count(*) played,count(*) filter(where winner=side) wins,count(*) filter(where winner=1-side) losses,count(*) filter(where winner=-1) draws,coalesce(sum((st->>'total')::int),0) total,coalesce(sum((st->>'correct')::int),0) correct,max(date) last from matches group by uid
 ), history_rank as (
 select m.*,row_number() over(partition by uid order by date desc,id) rn from matches m
 ), history_agg as (
 select uid,jsonb_agg(jsonb_build_object('id',id,'date',date,'map',map,'mode',mode,'async',async,'reason',reason,'outcome',case when winner=side then 'Victoria' when winner=-1 then 'Empate' else 'Derrota' end,'correct',case when progress then (st->>'correct')::int end,'total',case when progress then (st->>'total')::int end) order by rn) items from history_rank where rn<=20 group by uid
 ), practice_matches as (
 select p.uid,p.id,p.saved_at date,p.payload data,
 case when p.payload->'validated_practice'='true'::jsonb and jsonb_typeof(p.payload->'practice_metrics')='object' then p.payload->'practice_metrics' else '{}'::jsonb end metrics
 from academy_arena_private.match p join roster r on r.uid=p.uid
 ), practice_totals as (
 select uid,count(*) played,count(*) filter(where data->>'result'='victory') wins,count(*) filter(where data->>'result'='defeat') losses,count(*) filter(where data->>'result'='draw') draws,
 count(*) filter(where data->>'result'='abandoned') abandoned,coalesce(sum((metrics->>'total')::int),0) total,coalesce(sum((metrics->>'correct')::int),0) correct
 from practice_matches group by uid
 ), practice_history_rank as (
 select p.*,row_number() over(partition by uid order by date desc,id) rn from practice_matches p
 ), practice_history as (
 select uid,jsonb_agg(jsonb_build_object('date',date,'map',data->>'map','mode',data->>'mode','outcome',case data->>'result' when 'victory' then 'Victoria' when 'defeat' then 'Derrota' when 'draw' then 'Empate' else 'Abandonada' end,'correct',case when progress then (metrics->>'correct')::int end,'total',case when progress then (metrics->>'total')::int end) order by rn) items
 from practice_history_rank where rn<=15 group by uid
 ), practice_error_rank as (
 select p.uid,e.value||jsonb_build_object('date',p.date) item,row_number() over(partition by p.uid order by p.date desc,e.ord) rn
 from practice_matches p cross join lateral jsonb_array_elements(coalesce(p.metrics->'errors','[]'::jsonb)) with ordinality e(value,ord)
 ), practice_errors as (
 select uid,jsonb_agg(item order by rn) items from practice_error_rank where rn<=15 group by uid
 ), topics as (
 select ma.uid,x.key category,sum((x.value->>'total')::int) total,sum((x.value->>'correct')::int) correct from matches ma cross join lateral jsonb_each(coalesce(ma.st->'topics','{}'::jsonb)) x group by ma.uid,x.key
 ), topic_agg as (
 select uid,jsonb_agg(jsonb_build_object('category',category,'total',total,'correct',correct) order by total-correct desc,category) items from topics group by uid
 ), err_rank as (
 select ma.uid,e.value||jsonb_build_object('date',ma.date) item,row_number() over(partition by ma.uid order by ma.date desc,e.ord desc) rn from matches ma cross join lateral jsonb_array_elements(ma.errs) with ordinality e(value,ord)
 ), err_agg as (select uid,jsonb_agg(item order by rn) items from err_rank where rn<=15 group by uid)
 select jsonb_build_object('activity',activity,'progress',progress,'rows',coalesce(jsonb_agg(jsonb_build_object('id',r.uid,'name',coalesce(academy_arena_online.display_name(r.uid),'Usuario'),'played',case when activity then coalesce(t.played,0) end,'wins',case when activity then coalesce(t.wins,0) end,'losses',case when activity then coalesce(t.losses,0) end,'draws',case when activity then coalesce(t.draws,0) end,'last',case when activity then t.last end,'total',case when progress then coalesce(t.total,0) end,'correct',case when progress then coalesce(t.correct,0) end,'topics',case when progress then coalesce(a.items,'[]'::jsonb) end,'errors',case when progress then coalesce(e.items,'[]'::jsonb) end,'history',case when activity then coalesce(h.items,'[]'::jsonb) end,
 'practice',jsonb_build_object('played',case when activity then coalesce(pt.played,0) end,'wins',case when activity then coalesce(pt.wins,0) end,'losses',case when activity then coalesce(pt.losses,0) end,'draws',case when activity then coalesce(pt.draws,0) end,'abandoned',case when activity then coalesce(pt.abandoned,0) end,'total',case when progress then coalesce(pt.total,0) end,'correct',case when progress then coalesce(pt.correct,0) end,'history',case when activity then coalesce(ph.items,'[]'::jsonb) end,'errors',case when progress then coalesce(pe.items,'[]'::jsonb) end)) order by lower(coalesce(academy_arena_online.display_name(r.uid),'Usuario')),r.uid),'[]'::jsonb)) from roster r left join totals t on t.uid=r.uid left join topic_agg a on a.uid=r.uid left join err_agg e on e.uid=r.uid left join history_agg h on h.uid=r.uid left join practice_totals pt on pt.uid=r.uid left join practice_history ph on ph.uid=r.uid left join practice_errors pe on pe.uid=r.uid);
end $function$
;
