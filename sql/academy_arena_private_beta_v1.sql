create schema if not exists academy_arena_private;
revoke all on schema academy_arena_private from public,anon,authenticated;
create or replace function academy_arena_private.allowed() returns boolean language sql stable security definer set search_path=pg_catalog as $$
 select auth.uid() is not null and exists(select 1 from academy_competition_private.owner o join auth.users u on u.id=o.uid join public.academy_staff s on s.user_id=o.uid where o.uid=auth.uid() and lower(btrim(u.email))=o.email and s.role='master' and s.active)
$$;
revoke all on function academy_arena_private.allowed() from public,anon,authenticated;
create table if not exists academy_arena_private.match (
 id uuid primary key, uid uuid not null references auth.users(id) on delete cascade,
 saved_at timestamptz not null default now(), payload jsonb not null
);
alter table academy_arena_private.match enable row level security;
revoke all on academy_arena_private.match from public,anon,authenticated;
create index if not exists academy_arena_match_uid_at on academy_arena_private.match(uid,saved_at desc);
create or replace function academy_arena_private.bootstrap() returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if not academy_arena_private.allowed() then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(v order by v->>'id'),'[]'::jsonb) from (
 select jsonb_build_object('id','path:'||b.id,'tier',case b.difficulty when 'Básica' then 1 when 'Intermedia' then 2 else 3 end,'category',b.topic,'q',b.question,'opts',b.options,'answer',b.correct) v from academy_path_private.bank b where b.difficulty in ('Básica','Intermedia','Avanzada') and jsonb_typeof(b.options)='array' and b.correct>=0 and b.correct<jsonb_array_length(b.options)
 union all
 select jsonb_build_object('id','cr:'||b.id,'tier',case b.level when 'reto' then 2 when 'master' then 3 else 4 end,'category',b.category,'q',b.question,'opts',b.options,'answer',b.correct) from academy_path_private.cr_bank b where b.level in ('reto','master','legend') and jsonb_typeof(b.options)='array' and b.correct>=0 and b.correct<jsonb_array_length(b.options)
 ) a);
end $$;
create or replace function academy_arena_private.rank(p_period text default 'all') returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
declare v_start timestamptz;
begin
 if not academy_arena_private.allowed() then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 if p_period not in ('all','month') or p_period is null then raise exception 'Periodo no válido'; end if;
 v_start:=case when p_period='month' then date_trunc('month',now() at time zone 'America/Mexico_City') at time zone 'America/Mexico_City' else '-infinity'::timestamptz end;
 return (
 with roster as (
 select u.id,coalesce(nullif(btrim(p.name),''),nullif(btrim(a.name),''),nullif(btrim(a.nombre),''),'Usuario') name,coalesce(p.region,'Sin región') region,coalesce(p.chain,'Sin cadena') chain,coalesce(s.role,'promoter') role,u.id=auth.uid() own
 from auth.users u left join public.asesores a on a.id=u.id left join public.academy_profiles p on p.user_id=u.id left join public.academy_staff s on s.user_id=u.id and s.active
 where a.id is not null or p.user_id is not null or u.id=auth.uid()
 ), practice as (
 select user_id,mode,count(*)::int n,count(*) filter(where outcome='won')::int wins,round(avg(grade),1) grade,
 round((.70*avg(greatest(0,least(100,grade)))+.30*100.0*count(*) filter(where outcome='won')/count(*)),1) value
 from public.academy_practice_attempt where mode in ('cliente_dificil','cliente_ia') and recorded_at>=v_start and grade is not null group by user_id,mode
 ), cr as (
 select uid,count(*)::int n,sum(greatest(0,least(score,total)))::int correct,sum(total)::int total,round(100.0*sum(greatest(0,least(score,total)))/nullif(sum(total),0),1) value
 from academy_path_private.cr_round where saved_at>=v_start and total>0 group by uid
 ), dg as (
 select user_id,1 n,score correct,question_total total,round(100.0*greatest(0,least(score,question_total))/nullif(question_total,0),1) value
 from public.academy_diag_attempt where finished_at>=v_start and question_total>0 and score is not null
 ), quest as (
 select uid,count(*)::int n,count(completed_at)::int completed,round(100.0*count(completed_at)/count(*),1) value
 from academy_path_private.quest_run where offered_at>=v_start group by uid
 ), metrics as (
 select r.*,d.n dn,d.wins dw,d.grade dg,d.value dv,i.n inn,i.wins iw,i.grade ig,i.value iv,c.n cn,c.correct cc,c.total ct,c.value cv,k.n kn,k.correct kc,k.total kt,k.value kv,q.n qn,q.completed qc,q.value qv
 from roster r left join practice d on d.user_id=r.id and d.mode='cliente_dificil' left join practice i on i.user_id=r.id and i.mode='cliente_ia' left join cr c on c.uid=r.id left join dg k on k.user_id=r.id left join quest q on q.uid=r.id
 ), weights as (
 select case when bool_or(dv is not null) then 30 else 0 end wd,case when bool_or(iv is not null) then 20 else 0 end wi,case when bool_or(cv is not null) then 25 else 0 end wc,case when bool_or(kv is not null) then 15 else 0 end wk,case when bool_or(qv is not null) then 10 else 0 end wq from metrics
 ), scored as (
 select m.*, (dv is not null)::int+(iv is not null)::int+(cv is not null)::int+(kv is not null)::int+(qv is not null)::int coverage,
 round(1000.0*(wd*coalesce(dv,0)+wi*coalesce(iv,0)+wc*coalesce(cv,0)+wk*coalesce(kv,0)+wq*coalesce(qv,0))/(100*nullif(wd+wi+wc+wk+wq,0)),0)::int points
 from metrics m cross join weights
 ), ranked as (
 select s.*,case when coverage>0 then rank() over(order by (coverage>0) desc,points desc nulls last,coverage desc) end position from scored s
 )
 select jsonb_build_object('period',p_period,'weights',(select to_jsonb(w) from weights w),'rows',coalesce(jsonb_agg(jsonb_build_object(
 'id',id,'name',name,'region',region,'chain',chain,'role',role,'own',own,'position',position,'points',case when coverage>0 then points else null end,'coverage',coverage,
 'difficult',case when dn is not null then jsonb_build_object('n',dn,'wins',dw,'grade',dg,'value',dv) end,
 'ai',case when inn is not null then jsonb_build_object('n',inn,'wins',iw,'grade',ig,'value',iv) end,
 'cr',case when cn is not null then jsonb_build_object('n',cn,'correct',cc,'total',ct,'value',cv) end,
 'diagnostic',case when kn is not null then jsonb_build_object('n',kn,'correct',kc,'total',kt,'value',kv) end,
 'path',case when qn is not null then jsonb_build_object('n',qn,'completed',qc,'value',qv) end
 ) order by position nulls last,lower(name),id),'[]'::jsonb)) from ranked
 );
end $$;
create or replace function academy_arena_private.save(p_id uuid,p_data jsonb) returns boolean language plpgsql volatile security definer set search_path=pg_catalog as $$
begin
 if not academy_arena_private.allowed() then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 if p_id is null or p_data is null or jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>100000 then raise exception 'Partida no válida';end if;
 if coalesce(p_data->>'map','') not in ('cordillera','bosque','desierto') or coalesce(p_data->>'result','') not in ('victory','defeat','abandoned') or jsonb_typeof(p_data->'events') is distinct from 'array' or jsonb_typeof(p_data->'owners') is distinct from 'array' then raise exception 'Partida no válida';end if;
 if jsonb_array_length(p_data->'events')>500 or jsonb_array_length(p_data->'owners') not in (19,20) then raise exception 'Partida no válida';end if;
 -- Private training logs are deliberately unverified and never affect the global ranking.
 insert into academy_arena_private.match(id,uid,payload) values(p_id,auth.uid(),p_data||jsonb_build_object('verified',false)) on conflict(id) do nothing;
 return true;
end $$;
create or replace function academy_arena_private.history() returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if not academy_arena_private.allowed() then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'saved_at',x.saved_at,'data',x.payload) order by x.saved_at desc),'[]'::jsonb) from (select id,saved_at,payload from academy_arena_private.match where uid=auth.uid() order by saved_at desc limit 30)x);
end $$;
revoke all on function academy_arena_private.bootstrap(),academy_arena_private.rank(text),academy_arena_private.save(uuid,jsonb),academy_arena_private.history() from public,anon,authenticated;
grant usage on schema academy_arena_private to authenticated;
grant execute on function academy_arena_private.allowed(),academy_arena_private.bootstrap(),academy_arena_private.rank(text),academy_arena_private.save(uuid,jsonb),academy_arena_private.history() to authenticated;
create or replace function public.academy_arena_access() returns boolean language sql stable security invoker set search_path=pg_catalog as $$select academy_arena_private.allowed()$$;
create or replace function public.academy_arena_bootstrap() returns jsonb language sql stable security invoker set search_path=pg_catalog as $$select academy_arena_private.bootstrap()$$;
create or replace function public.academy_arena_rank(p_period text default 'all') returns jsonb language sql stable security invoker set search_path=pg_catalog as $$select academy_arena_private.rank(p_period)$$;
create or replace function public.academy_arena_save(p_id uuid,p_data jsonb) returns boolean language sql volatile security invoker set search_path=pg_catalog as $$select academy_arena_private.save(p_id,p_data)$$;
create or replace function public.academy_arena_history() returns jsonb language sql stable security invoker set search_path=pg_catalog as $$select academy_arena_private.history()$$;
revoke all on function public.academy_arena_access(),public.academy_arena_bootstrap(),public.academy_arena_rank(text),public.academy_arena_save(uuid,jsonb),public.academy_arena_history() from public,anon,authenticated;
grant execute on function public.academy_arena_access(),public.academy_arena_bootstrap(),public.academy_arena_rank(text),public.academy_arena_save(uuid,jsonb),public.academy_arena_history() to authenticated;