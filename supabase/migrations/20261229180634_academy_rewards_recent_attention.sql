-- Independent, append-only XP rewards. Base XP synchronization remains unchanged.
create table academy_engine_private.reward_ledger (
 uid uuid not null references auth.users(id) on delete cascade,
 kind text not null check(kind in ('journey','arena_human','arena_bot')),
 source_id uuid not null,
 xp integer not null check(xp in (500,100,30)),
 earned_at timestamptz not null default now(),
 primary key(uid,kind,source_id)
);
alter table academy_engine_private.reward_ledger enable row level security;
revoke all on academy_engine_private.reward_ledger from public,anon,authenticated;
create index reward_ledger_uid_kind_time on academy_engine_private.reward_ledger(uid,kind,earned_at);
create or replace function academy_engine_private.capture_reward()
returns trigger language plpgsql security definer set search_path=pg_catalog as $$
declare u uuid; v integer; k text; source uuid; earned timestamptz; a jsonb;
begin
 if tg_table_schema='academy_engine_private' and tg_table_name='journey' then
  if new.completed_at is null or new.steps_done<>20 then return new; end if;
  u:=new.uid;source:=new.id;k:='journey';v:=500;earned:=new.completed_at;
 elsif tg_table_schema='academy_arena_online' and tg_table_name='rooms' then
  if new.status<>'finished' or new.p2 is null or new.state->>'winner' not in ('0','1') then return new; end if;
  if new.state->>'winner'='0' then u:=new.p1; else u:=new.p2; end if;
  -- A room with no actual participation is not rewarded.
  if coalesce((new.state->'stats'->((new.state->>'winner')::integer)->>'total')::integer,0)<3
    or coalesce((new.state->'stats'->(1-(new.state->>'winner')::integer)->>'total')::integer,0)<1 then return new; end if;
  source:=new.id;k:='arena_human';v:=100;earned:=new.updated_at;
 elsif tg_table_schema='academy_arena_private' and tg_table_name='match' then
  -- Offline client results are not an authoritative match. Grant only non-spendable,
  -- low capped practice XP after the existing server answer validation.
  a:=new.payload->'practice_metrics';
  if new.payload->>'result'<>'victory' or new.payload->'validated_practice' is distinct from 'true'::jsonb
    or coalesce((a->>'correct')::integer,0)<5 then return new; end if;
  u:=new.uid;source:=new.id;k:='arena_bot';v:=30;earned:=new.saved_at;
  perform pg_advisory_xact_lock(hashtext('academy_bot_xp'),hashtext(u::text));
  if (select count(*) from academy_engine_private.reward_ledger l where l.uid=u and l.kind=k
      and l.earned_at >= (date_trunc('day',earned at time zone 'America/Mexico_City') at time zone 'America/Mexico_City')
      and l.earned_at < ((date_trunc('day',earned at time zone 'America/Mexico_City')+interval '1 day') at time zone 'America/Mexico_City'))>=3 then return new; end if;
 else return new;
 end if;
 if u is not null then
  insert into academy_engine_private.reward_ledger(uid,kind,source_id,xp,earned_at)
  values(u,k,source,v,coalesce(earned,now())) on conflict do nothing;
 end if;
 return new;
end $$;
revoke all on function academy_engine_private.capture_reward() from public,anon,authenticated;
create trigger academy_journey_reward after update of completed_at on academy_engine_private.journey for each row when(new.completed_at is not null and old.completed_at is null) execute function academy_engine_private.capture_reward();
create trigger academy_arena_human_reward after update of status on academy_arena_online.rooms for each row when(new.status='finished' and old.status is distinct from 'finished') execute function academy_engine_private.capture_reward();
create trigger academy_arena_bot_reward after insert on academy_arena_private.match for each row execute function academy_engine_private.capture_reward();
-- Restore missing completion rewards, including the existing completed journey.
insert into academy_engine_private.reward_ledger(uid,kind,source_id,xp,earned_at)
select j.uid,'journey',j.id,500,j.completed_at from academy_engine_private.journey j
where j.completed_at is not null and j.steps_done=20 on conflict do nothing;
create or replace function academy_engine_private.reward_summary(p_kind text,p_source uuid)
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'Acceso denegado' using errcode='42501'; end if;
 perform academy_path_private.require_role(array['master','supervisor','promoter']);
 return (select jsonb_build_object('total',coalesce(sum(xp),0),
  'journey',coalesce(sum(xp) filter(where kind='journey'),0),
  'arena_human',coalesce(sum(xp) filter(where kind='arena_human'),0),
  'arena_bot',coalesce(sum(xp) filter(where kind='arena_bot'),0),
  'award',coalesce(sum(xp) filter(where kind=p_kind and source_id=p_source),0))
  from academy_engine_private.reward_ledger where uid=u);
end $$;
revoke all on function academy_engine_private.reward_summary(text,uuid) from public,anon;
grant execute on function academy_engine_private.reward_summary(text,uuid) to authenticated;
create or replace function public.academy_reward_summary(p_kind text default null,p_source uuid default null)
returns jsonb language sql stable set search_path=pg_catalog as $$ select academy_engine_private.reward_summary(p_kind,p_source) $$;
revoke all on function public.academy_reward_summary(text,uuid) from public,anon;
grant execute on function public.academy_reward_summary(text,uuid) to authenticated;

-- A separate snapshot of recent evidence for coaching; reports retain their history.
create or replace function academy_engine_private.staff_current(p_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare caller uuid:=auth.uid(); r text:=academy_path_private.actor_role();
begin
 if caller is null or r not in ('master','supervisor') then raise exception 'Acceso denegado' using errcode='42501';end if;
 if r='supervisor' and not exists(select 1 from public.academy_staff s where s.user_id=caller and s.active and s.can_progress) then raise exception 'Sin permiso de progreso' using errcode='42501';end if;
 if coalesce(cardinality(p_ids),0)>3000 then raise exception 'Demasiados usuarios';end if;
 return (with allowed as materialized (
  select distinct (d->>'id')::uuid uid from jsonb_array_elements(academy_path_private.directory_rows()) d
  where d->>'role'='promoter' and (d->>'id')::uuid=any(p_ids)
  and (r='master' or exists(select 1 from public.academy_team t where t.supervisor_id=caller and t.advisor_id=(d->>'id')::uuid))
 ), events as (
  select a.user_id uid,a.mode source,a.id,a.recorded_at dt,a.grade::numeric correct,100::numeric total
  from public.academy_practice_attempt a join allowed al on al.uid=a.user_id where a.turns>0 and a.grade between 0 and 100
  union all
  select c.uid,'cr',c.id,c.saved_at,c.score,c.total from academy_path_private.cr_round c join allowed al on al.uid=c.uid where c.total>0
  union all
  select x.uid,'human',m.id,m.updated_at,(m.state->'stats'->x.side->>'correct')::numeric,(m.state->'stats'->x.side->>'total')::numeric
  from academy_arena_online.rooms m cross join lateral (values(m.p1,0),(m.p2,1)) x(uid,side) join allowed al on al.uid=x.uid
  where m.status='finished' and m.p2 is not null and coalesce((m.state->'stats'->x.side->>'total')::integer,0)>0
  union all
  select m.uid,'bot',m.id,m.saved_at,(m.payload->'practice_metrics'->>'correct')::numeric,(m.payload->'practice_metrics'->>'total')::numeric
  from academy_arena_private.match m join allowed al on al.uid=m.uid where m.payload->'validated_practice'='true'::jsonb and m.payload->>'result'<>'abandoned'
  and coalesce((m.payload->'practice_metrics'->>'total')::integer,0)>0
 ), ranked as (
  select *,row_number() over(partition by uid,source order by dt desc,id desc) rn from events where total>0 and correct between 0 and total
 ), metric as (
  select uid,source,count(*) n,sum(correct) correct,sum(total) total,
   count(*) filter(where rn<=2 and correct*100>=70*total and (source in ('cliente_dificil','cliente_ia') or total>=5)) as good_recent,
   sum(correct) filter(where rn<=2) two_correct,sum(total) filter(where rn<=2) two_total,max(dt) latest
  from ranked where rn<=3 group by uid,source
 ), metrics as (
  select uid,jsonb_object_agg(source,jsonb_build_object('n',n,'correct',case when good_recent=2 then two_correct else correct end,'total',case when good_recent=2 then two_total else total end,'latest',latest,'recovered',good_recent=2)) v from metric group by uid
 ), diagnostic_topics as (
  -- A later topic-specific follow-up is comparable evidence; a completed journey alone is not.
  select a.uid,a.topic,(a.score)::numeric correct,count(i.position)::numeric total,a.completed_at dt,1 evidence
  from academy_path_private.attempt a join allowed al on al.uid=a.uid join public.academy_diag_attempt d on d.user_id=a.uid
  join academy_path_private.item i on i.attempt_id=a.id
  where a.completed_at>d.finished_at and a.completed_at is not null
  group by a.uid,a.topic,a.id,a.score,a.completed_at having count(i.position)>=5
 ), cr_topic_groups as (
  select c.uid,b.category topic,c.id,c.saved_at dt,count(*) filter(where i.choice=b.correct)::numeric correct,count(*)::numeric total
  from academy_path_private.cr_round c join allowed al on al.uid=c.uid join public.academy_diag_attempt d on d.user_id=c.uid
  join academy_path_private.cr_item i on i.round_id=c.id join academy_path_private.cr_bank b on b.id=i.bank_id
  where c.saved_at>d.finished_at group by c.uid,b.category,c.id,c.saved_at
 ), cr_topic_rank as (
  select *,row_number() over(partition by uid,topic order by dt desc,id desc) rn from cr_topic_groups
 ), cr_topic_metrics as (
  select uid,topic,sum(correct) correct,sum(total) total,max(dt) dt,2 evidence from cr_topic_rank where rn<=3 group by uid,topic having count(*)>=2 and sum(total)>=5
 ), topic_union as (
  select * from diagnostic_topics union all select * from cr_topic_metrics
 ), topic_latest as (
  select distinct on(uid,topic) uid,topic,correct,total,dt,evidence from topic_union where total>=5 and correct between 0 and total order by uid,topic,dt desc,evidence
 ), topics as (
  select uid,jsonb_object_agg(topic,jsonb_build_object('correct',correct,'total',total,'latest',dt,'evidence',evidence)) v from topic_latest group by uid
 ), bonus as (
  select l.uid,sum(l.xp) xp from academy_engine_private.reward_ledger l join allowed al on al.uid=l.uid group by l.uid
 )
 select coalesce(jsonb_agg(jsonb_build_object('uid',a.uid,'metrics',coalesce(m.v,'{}'::jsonb),'topics',coalesce(t.v,'{}'::jsonb),'bonus_xp',coalesce(b.xp,0))),'[]'::jsonb)
 from allowed a left join metrics m on m.uid=a.uid left join topics t on t.uid=a.uid left join bonus b on b.uid=a.uid);
end $$;
revoke all on function academy_engine_private.staff_current(uuid[]) from public,anon;
grant execute on function academy_engine_private.staff_current(uuid[]) to authenticated;
create or replace function public.academy_staff_current_v1(p_ids uuid[])
returns jsonb language sql stable set search_path=pg_catalog as $$ select academy_engine_private.staff_current(p_ids) $$;
revoke all on function public.academy_staff_current_v1(uuid[]) from public,anon;
grant execute on function public.academy_staff_current_v1(uuid[]) to authenticated;
