
-- One-time migration of existing academic XP to OP. Historical XP remains untouched.
ALTER TABLE academy_arena_online.challenges ADD COLUMN stake_op bigint NOT NULL DEFAULT 0 CHECK (stake_op BETWEEN 0 AND 4503599627370495),
 ADD COLUMN stake_async boolean NOT NULL DEFAULT false;
CREATE TABLE academy_arena_online.op_opening (
 uid uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 amount bigint NOT NULL CHECK(amount>=0)
);
ALTER TABLE academy_arena_online.op_opening ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON academy_arena_online.op_opening FROM PUBLIC, anon, authenticated;
-- Only the account's own authoritative profile and uniquely matching legacy email key are migrated.
WITH owners AS (
 SELECT u.id, trim(both '_' from regexp_replace(lower(coalesce(u.email,'')), '[^a-z0-9]+','_','g')) k
 FROM auth.users u WHERE academy_arena_online.member(u.id)
), keys AS (SELECT k FROM owners WHERE k<>'' GROUP BY k HAVING count(*)=1)
INSERT INTO academy_arena_online.op_opening(uid,amount)
SELECT o.id,greatest(0,coalesce(a.xp,120),coalesce(p.xp,0))
FROM owners o LEFT JOIN public.asesores a ON a.id=o.id
LEFT JOIN keys k ON k.k=o.k LEFT JOIN public.advisor_progress p ON p.advisor_key=k.k;
CREATE INDEX academy_arena_stake_sender ON academy_arena_online.challenges(sender) WHERE stake_op>0;
CREATE INDEX academy_arena_stake_recipient ON academy_arena_online.challenges(recipient) WHERE stake_op>0;
CREATE UNIQUE INDEX academy_arena_stake_room ON academy_arena_online.challenges(room_id) WHERE stake_op>0 AND room_id IS NOT NULL;
-- Position is computed from immutable challenge amount + authoritative room status, not client XP.
CREATE FUNCTION academy_arena_online.op_wallet(u uuid)
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $$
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
 opening AS (SELECT coalesce((SELECT amount FROM academy_arena_online.op_opening WHERE uid=u),120) amount)
 SELECT jsonb_build_object('available',opening.amount+earned.total+sums.delta-sums.reserved,
 'reserved',sums.reserved,'net',sums.delta,'opening',opening.amount,'verified_earned',earned.total)
 FROM sums,earned,opening;
$$;
REVOKE ALL ON FUNCTION academy_arena_online.op_wallet(uuid) FROM PUBLIC,anon,authenticated;
CREATE FUNCTION academy_arena_online.op_amount(v jsonb) RETURNS bigint LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog' AS $$
DECLARE n text;
BEGIN
 IF v IS NULL THEN RETURN 0; END IF;
 n:=v#>>'{}';
 IF n IS NULL OR n !~ '^[0-9]{1,16}$' OR n::numeric>4503599627370495 THEN RAISE EXCEPTION 'Ingresa una cantidad entera de OP válida'; END IF;
 RETURN n::bigint;
END $$;
REVOKE ALL ON FUNCTION academy_arena_online.op_amount(jsonb) FROM PUBLIC,anon,authenticated;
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
  if ch.stake_op>0 then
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
 return jsonb_build_object('id',r.id,'code',case when coalesce((s->>'matchmaking')::boolean,false) then null else r.code end,'map',r.map,'mode',coalesce(s->>'mode','classic'),'ends_at',s->'ends_at','sudden_death',coalesce((s->>'sudden_death')::boolean,false),'matchmaking',coalesce((s->>'matchmaking')::boolean,false),'reason',s->'reason','areas',case when side<0 or r.status='finished' then jsonb_build_array(academy_arena_online.area(s,m,0),academy_arena_online.area(s,m,1)) else null end,'status',r.status,'stake_op',coalesce((select c.stake_op from academy_arena_online.challenges c where c.room_id=r.id and c.stake_op>0),0),'async',coalesce(s->>'async','false')='true','turn',s->'turn','turn_deadline',s->'turn_deadline','turn_serial',s->'turn_serial','turn_count',s->'turn_count','side',side,'mine',my_name,'opponent',other_name,'owners',o,'area',case when side>=0 then academy_arena_online.area(s,m,side) else null end,'attempt',a,'duel',d,'stats',case when side>=0 then s->'stats'->side else s->'stats' end,'winner',s->'winner','now',nowms,'message',case when side>=0 then s->'messages'->side else null end,'events',case when side<0 or r.status='finished' then s->'events' else '[]'::jsonb end);
end $function$;
CREATE OR REPLACE FUNCTION academy_arena_online.settle_due(p_ids uuid[], nowms bigint)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare row_v record; s jsonb;
begin
 -- Reclaim abandoned live wager rooms after 48h of inactivity; turn-based rooms use their own deadline.
 update academy_arena_online.rooms r set status='cancelled',updated_at=clock_timestamp()
 where r.id in (select x.id from academy_arena_online.rooms x join academy_arena_online.challenges c on c.room_id=x.id
 where c.stake_op>0 and x.status='playing' and coalesce(x.state->>'async','false')<>'true' and x.updated_at<clock_timestamp()-interval '48 hours'
 and (p_ids is null or x.p1=any(p_ids) or x.p2=any(p_ids)) for update of x skip locked);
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
end $function$;

REVOKE ALL ON academy_arena_online.challenges FROM PUBLIC,anon,authenticated;
