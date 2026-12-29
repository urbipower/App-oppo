-- Master accounts are test-only participants. Preserve their existing records, excluding test rooms from production evidence.
CREATE OR REPLACE FUNCTION academy_arena_online.is_trial_user(u uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT EXISTS(SELECT 1 FROM public.academy_staff s WHERE s.user_id=u AND s.role='master')
$$;
REVOKE ALL ON FUNCTION academy_arena_online.is_trial_user(uuid) FROM PUBLIC,anon,authenticated;
ALTER TABLE academy_arena_online.rooms ADD COLUMN test_only boolean NOT NULL DEFAULT false;
UPDATE academy_arena_online.rooms r SET test_only=true WHERE academy_arena_online.is_trial_user(r.p1) OR academy_arena_online.is_trial_user(r.p2);

CREATE OR REPLACE FUNCTION academy_arena_private.op_rank()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE caller uuid:=auth.uid(); owner_view boolean:=academy_arena_private.allowed();
BEGIN
 IF caller IS NULL OR NOT (owner_view OR academy_arena_online.allowed()) THEN RAISE EXCEPTION 'Acceso no autorizado' USING ERRCODE='42501'; END IF;
 RETURN (
 WITH roster AS (
  SELECT u.id,coalesce(nullif(btrim(p.name),''),nullif(btrim(a.name),''),nullif(btrim(a.nombre),''),nullif(btrim(u.raw_user_meta_data->>'name'),''),nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Usuario') name,
   p.region,p.chain,u.id=caller own,
   CASE WHEN a.active_ollie IN ('clasico','ejecutiva','explorador','alas','gamer','futbolista','rana','llamas','hipopotamo','marea','agua-burbuja','dorado','dragon','astronauta','navideno','fin-de-ano','panda','campeon-mx') THEN a.active_ollie
        WHEN a.starter_ollie IN ('clasico','ejecutiva','explorador','alas','gamer','futbolista','rana','llamas','hipopotamo','marea','agua-burbuja','dorado','dragon','astronauta','navideno','fin-de-ano','panda','campeon-mx') THEN a.starter_ollie
        WHEN u.raw_user_meta_data->>'starter_ollie' IN ('rana','llamas','alas') THEN u.raw_user_meta_data->>'starter_ollie' ELSE NULL END ollie
  FROM auth.users u LEFT JOIN public.asesores a ON a.id=u.id LEFT JOIN public.academy_profiles p ON p.user_id=u.id
  WHERE academy_arena_online.member(u.id) AND NOT academy_arena_online.is_trial_user(u.id)
 ), earned AS (
  SELECT l.uid,sum(l.xp) earned,
   coalesce(sum(l.xp) FILTER(WHERE l.kind='journey'),0) journey,
   coalesce(sum(l.xp) FILTER(WHERE l.kind='arena_human'),0) arena_human,
   coalesce(sum(l.xp) FILTER(WHERE l.kind='arena_bot'),0) arena_bot
  FROM academy_engine_private.reward_ledger l GROUP BY l.uid
 ), scores AS (
  SELECT r.*,coalesce(b.base,0) base,coalesce(e.earned,0) earned,coalesce(e.journey,0) journey,coalesce(e.arena_human,0) arena_human,coalesce(e.arena_bot,0) arena_bot,
   coalesce(b.base,0)+coalesce(e.earned,0) points
  FROM roster r LEFT JOIN academy_engine_private.op_historical_bases() b ON b.uid=r.id LEFT JOIN earned e ON e.uid=r.id
 ), ranked AS (
  SELECT s.*,CASE WHEN points>0 THEN rank() OVER(ORDER BY points DESC) END position FROM scores s
 )
 SELECT jsonb_build_object('kind','op','period','all','rows',coalesce(jsonb_agg(jsonb_build_object(
  'id',id,'name',name,'own',own,'position',position,'points',points,
  'ollie',CASE WHEN position BETWEEN 1 AND 3 THEN ollie END,
  'region',CASE WHEN own OR owner_view THEN region END,
  'chain',CASE WHEN own OR owner_view THEN chain END,
  'detail_allowed',own OR owner_view,
  'op',CASE WHEN own OR owner_view THEN jsonb_build_object('base',base,'verified',earned,'journey',journey,'arena_human',arena_human,'arena_bot',arena_bot,'other',earned-journey-arena_human-arena_bot) END
 ) ORDER BY position NULLS LAST,lower(name),id),'[]'::jsonb)) FROM ranked
 );
END $function$;

CREATE OR REPLACE FUNCTION academy_arena_private.rank(p_period text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare v_start timestamptz; owner_view boolean:=academy_arena_private.allowed();
begin
 if not (owner_view or academy_arena_online.allowed()) then raise exception 'Acceso no autorizado' using errcode='42501'; end if;
 if p_period not in ('all','month') or p_period is null then raise exception 'Periodo no válido'; end if;
 v_start:=case when p_period='month' then date_trunc('month',now() at time zone 'America/Mexico_City') at time zone 'America/Mexico_City' else '-infinity'::timestamptz end;
 return (
 with roster as (
 select u.id,coalesce(nullif(btrim(p.name),''),nullif(btrim(a.name),''),nullif(btrim(a.nombre),''),nullif(btrim(u.raw_user_meta_data->>'name'),''),nullif(btrim(u.raw_user_meta_data->>'full_name'),''),'Usuario') name,coalesce(p.region,'Sin región') region,coalesce(p.chain,'Sin cadena') chain,coalesce(s.role,'promoter') role,u.id=auth.uid() own,
 case when a.active_ollie in ('clasico','ejecutiva','explorador','alas','gamer','futbolista','rana','llamas','hipopotamo','marea','agua-burbuja','dorado','dragon','astronauta','navideno','fin-de-ano','panda','campeon-mx') then a.active_ollie when a.starter_ollie in ('clasico','ejecutiva','explorador','alas','gamer','futbolista','rana','llamas','hipopotamo','marea','agua-burbuja','dorado','dragon','astronauta','navideno','fin-de-ano','panda','campeon-mx') then a.starter_ollie else null end ollie
 from auth.users u left join public.asesores a on a.id=u.id left join public.academy_profiles p on p.user_id=u.id left join public.academy_staff s on s.user_id=u.id and s.active
 where (a.id is not null or p.user_id is not null or s.user_id is not null or u.id=auth.uid()) and not academy_arena_online.is_trial_user(u.id)
 ), practice as (
 select user_id,mode,count(*)::int n,count(*) filter(where outcome='won')::int wins,round(avg(grade),1) grade,
 round((.70*avg(greatest(0,least(100,grade)))+.30*100.0*count(*) filter(where outcome='won')/count(*)),1) value
 from public.academy_practice_attempt where mode in ('cliente_dificil','cliente_ia') and recorded_at>=v_start and grade is not null group by user_id,mode
 ), cr as (
 select uid,count(*)::int n,sum(greatest(0,least(score,total)))::int correct,sum(total)::int total,round(100.0*sum(greatest(0,least(score,total)))/nullif(sum(total),0),1) value
 from academy_path_private.cr_round where saved_at>=v_start and total>0 group by uid
 ), dg as (
 select distinct on (user_id) user_id,1 n,score correct,question_total total,round(100.0*greatest(0,least(score,question_total))/nullif(question_total,0),1) value
 from public.academy_diag_attempt where finished_at>=v_start and question_total>0 and score is not null order by user_id,finished_at desc
 ), quest as (
 select uid,count(*)::int n,count(completed_at)::int completed,round(100.0*count(completed_at)/count(*),1) value
 from academy_path_private.quest_run where offered_at>=v_start group by uid
 ), arena as (
 select x.uid,count(*)::int n,sum((x.st->>'correct')::int)::int correct,sum((x.st->>'total')::int)::int total,round(100.0*sum((x.st->>'correct')::int)/nullif(sum((x.st->>'total')::int),0),1) value
 from academy_arena_online.rooms r cross join lateral (values(r.p1,r.state->'stats'->0),(r.p2,r.state->'stats'->1)) x(uid,st) where not r.test_only and r.status='finished' and r.p2 is not null and r.updated_at>=v_start and (x.st->>'total')::int>0 group by x.uid
 ), metrics as (
 select r.*,d.n dn,d.wins dw,d.grade dg,d.value dv,i.n inn,i.wins iw,i.grade ig,i.value iv,c.n cn,c.correct cc,c.total ct,c.value cv,k.n kn,k.correct kc,k.total kt,k.value kv,q.n qn,q.completed qc,q.value qv,ar.n arn,ar.correct arc,ar.total art,ar.value arv
 from roster r left join practice d on d.user_id=r.id and d.mode='cliente_dificil' left join practice i on i.user_id=r.id and i.mode='cliente_ia' left join cr c on c.uid=r.id left join dg k on k.user_id=r.id left join quest q on q.uid=r.id left join arena ar on ar.uid=r.id
 ), weights as (
 select case when bool_or(dv is not null) then 27 else 0 end wd,case when bool_or(iv is not null) then 18 else 0 end wi,case when bool_or(cv is not null) then 22.5 else 0 end wc,case when bool_or(kv is not null) then 13.5 else 0 end wk,case when bool_or(qv is not null) then 9 else 0 end wq,case when bool_or(arv is not null) then 10 else 0 end wa from metrics
 ), scored as (
 select m.*, (dv is not null)::int+(iv is not null)::int+(cv is not null)::int+(kv is not null)::int+(qv is not null)::int+(arv is not null)::int coverage,
 round(1000.0*(wd*coalesce(dv,0)+wi*coalesce(iv,0)+wc*coalesce(cv,0)+wk*coalesce(kv,0)+wq*coalesce(qv,0)+wa*coalesce(arv,0))/(100*nullif(wd+wi+wc+wk+wq+wa,0)),0)::int points
 from metrics m cross join weights
 ), ranked as (
 select s.*,case when coverage>0 then rank() over(order by (coverage>0) desc,points desc nulls last,coverage desc) end position from scored s
 )
 select jsonb_build_object('period',p_period,'weights',(select to_jsonb(w) from weights w),'rows',coalesce(jsonb_agg(jsonb_build_object(
 'id',id,'name',name,'region',case when owner_view or own then region end,'chain',case when owner_view or own then chain end,'role',role,'own',own,'detail_allowed',owner_view or own,'ollie',case when position between 1 and 3 then ollie else null end,'position',position,'points',case when coverage>0 then points else null end,'coverage',case when owner_view or own then coverage end,
 'difficult',case when (owner_view or own) and dn is not null then jsonb_build_object('n',dn,'wins',dw,'grade',dg,'value',dv) end,
 'ai',case when (owner_view or own) and inn is not null then jsonb_build_object('n',inn,'wins',iw,'grade',ig,'value',iv) end,
 'cr',case when (owner_view or own) and cn is not null then jsonb_build_object('n',cn,'correct',cc,'total',ct,'value',cv) end,
 'diagnostic',case when (owner_view or own) and kn is not null then jsonb_build_object('n',kn,'correct',kc,'total',kt,'value',kv) end,
 'path',case when (owner_view or own) and qn is not null then jsonb_build_object('n',qn,'completed',qc,'value',qv) end,
 'arena',case when (owner_view or own) and arn is not null then jsonb_build_object('n',arn,'correct',arc,'total',art,'value',arv) end
 ) order by position nulls last,lower(name),id),'[]'::jsonb)) from ranked
 );
end $function$;

CREATE OR REPLACE FUNCTION academy_engine_private.staff_current(p_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE caller uuid:=auth.uid(); r text:=academy_path_private.actor_role();
BEGIN
 IF caller IS NULL OR r NOT IN ('master','supervisor') THEN RAISE EXCEPTION 'Acceso denegado' USING errcode='42501';END IF;
 IF r='supervisor' AND NOT EXISTS(SELECT 1 FROM public.academy_staff s WHERE s.user_id=caller AND s.active AND s.can_progress) THEN RAISE EXCEPTION 'Sin permiso de progreso' USING errcode='42501';END IF;
 IF coalesce(cardinality(p_ids),0)>3000 THEN RAISE EXCEPTION 'Demasiados usuarios';END IF;
 RETURN (WITH allowed AS MATERIALIZED (
  SELECT DISTINCT (d->>'id')::uuid uid FROM jsonb_array_elements(academy_path_private.directory_rows()) d
  WHERE d->>'role'='promoter' AND (d->>'id')::uuid=ANY(p_ids)
  AND (r='master' OR EXISTS(SELECT 1 FROM public.academy_team t WHERE t.supervisor_id=caller AND t.advisor_id=(d->>'id')::uuid))
 ), diagnostics AS MATERIALIZED (
  SELECT d.* FROM public.academy_diag_attempt d JOIN allowed al ON al.uid=d.user_id WHERE d.finished_at IS NOT NULL
 ), sim AS MATERIALIZED (
  SELECT a.user_id uid,a.mode source,a.id,a.recorded_at dt,a.grade::numeric correct,100::numeric total
  FROM public.academy_practice_attempt a JOIN allowed al ON al.uid=a.user_id WHERE a.turns>0 AND a.grade BETWEEN 0 AND 100 AND a.recorded_at>=now()-interval '30 days'
 ), cr AS MATERIALIZED (
  SELECT c.* FROM academy_path_private.cr_round c JOIN allowed al ON al.uid=c.uid WHERE c.total>0 AND c.saved_at>=now()-interval '30 days'
 ), human AS MATERIALIZED (
  SELECT x.uid,m.id,m.updated_at dt,m.state->'stats'->x.side stats FROM academy_arena_online.rooms m CROSS JOIN LATERAL(values(m.p1,0),(m.p2,1)) x(uid,side) JOIN allowed al ON al.uid=x.uid
  WHERE NOT m.test_only AND m.status='finished' AND m.p2 IS NOT NULL AND m.updated_at>=now()-interval '30 days'
 ), bot AS MATERIALIZED (
  SELECT m.uid,m.id,m.saved_at dt,m.payload->'practice_metrics' stats FROM academy_arena_private.match m JOIN allowed al ON al.uid=m.uid
  WHERE m.payload->'validated_practice'='true'::jsonb AND m.payload->>'result'<>'abandoned' AND m.saved_at>=now()-interval '30 days'
 ), missions AS MATERIALIZED (
  SELECT j.uid,m.id,m.topic,m.answered_at dt,CASE WHEN m.passed THEN 1::numeric ELSE 0::numeric END correct,1::numeric total
  FROM academy_engine_private.mission m JOIN academy_engine_private.journey j ON j.id=m.journey_id JOIN allowed al ON al.uid=j.uid
  WHERE m.answered_at>=now()-interval '30 days' AND m.passed IS NOT NULL
 ), events AS (
  SELECT * FROM sim UNION ALL
  SELECT uid,'cr',id,saved_at,score,total FROM cr UNION ALL
  SELECT uid,'human',id,dt,(stats->>'correct')::numeric,(stats->>'total')::numeric FROM human UNION ALL
  SELECT uid,'bot',id,dt,(stats->>'correct')::numeric,(stats->>'total')::numeric FROM bot
 ), ranked AS (
  SELECT *,row_number() OVER(PARTITION BY uid,source ORDER BY dt DESC,id DESC) rn FROM events WHERE total>0 AND correct BETWEEN 0 AND total
 ), metric AS (
  SELECT uid,source,count(*) n,sum(correct) correct,sum(total) total,max(dt) latest,
   max(100*correct/total) FILTER(WHERE rn=1) latest_score,
   max(total) FILTER(WHERE rn=1) latest_total,
   avg(100*correct/total) FILTER(WHERE rn>1) previous
  FROM ranked WHERE rn<=3 GROUP BY uid,source
 ), scored AS (
  SELECT *,round(CASE WHEN previous IS NULL THEN latest_score ELSE
   latest_score*(0.7*least(1,latest_total/5)) + previous*(1-0.7*least(1,latest_total/5)) END)::int score
  FROM metric
 ), metrics AS (
  SELECT uid,jsonb_object_agg(source,jsonb_build_object('n',n,'correct',correct,'total',total,'score',score,'latest',latest,'latest_score',round(latest_score),'previous',round(previous),'delta',CASE WHEN previous IS NOT NULL THEN score-round(previous) END,'recovered',coalesce(previous<70 AND score>=70,false),'declined',coalesce(score<previous-5,false))) v FROM scored GROUP BY uid
 ), topic_events AS (
  SELECT uid,topic,id,dt,correct,total FROM missions
  UNION ALL
  SELECT a.uid,a.topic,a.id,a.completed_at,a.score,count(i.position) FROM academy_path_private.attempt a JOIN allowed al ON al.uid=a.uid JOIN academy_path_private.item i ON i.attempt_id=a.id
  WHERE a.completed_at>=now()-interval '30 days' GROUP BY a.uid,a.topic,a.id,a.completed_at,a.score
  UNION ALL
  SELECT c.uid,b.category,c.id,c.saved_at,count(*) FILTER(WHERE i.choice=b.correct),count(*) FROM cr c JOIN academy_path_private.cr_item i ON i.round_id=c.id JOIN academy_path_private.cr_bank b ON b.id=i.bank_id GROUP BY c.uid,b.category,c.id,c.saved_at
  UNION ALL
  SELECT uid,t.key,id,dt,(t.value->>'correct')::numeric,(t.value->>'total')::numeric FROM human h CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(h.stats->'topics')='object' THEN h.stats->'topics' ELSE '{}'::jsonb END) t
  UNION ALL
  SELECT uid,t.key,id,dt,(t.value->>'correct')::numeric,(t.value->>'total')::numeric FROM bot h CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(h.stats->'topics')='object' THEN h.stats->'topics' ELSE '{}'::jsonb END) t
  UNION ALL
  SELECT uid,'Venta',id,dt,correct/25,4 FROM sim WHERE source IN ('cliente_dificil','cliente_ia','ai')
 ), canon AS (
  SELECT e.uid,academy_engine_private.coaching_topic(e.topic) topic,e.id,e.dt,sum(e.correct) correct,sum(e.total) total
  FROM topic_events e LEFT JOIN diagnostics d ON d.user_id=e.uid
  WHERE e.total>0 AND e.correct BETWEEN 0 AND e.total AND (d.finished_at IS NULL OR e.dt>d.finished_at)
  GROUP BY e.uid,academy_engine_private.coaching_topic(e.topic),e.id,e.dt
 ), trank AS (
  SELECT *,row_number() OVER(PARTITION BY uid,topic ORDER BY dt DESC,id DESC) rn FROM canon WHERE topic IS NOT NULL
 ), tw AS (
  SELECT *,least(5,total)*power(0.85::numeric,(rn-1)::numeric) w FROM trank WHERE rn<=12
 ), tmetric AS (
  SELECT uid,topic,count(*) evidence,sum(total) total,sum(correct) correct,sum(w) w,sum(w*correct/total) wc,max(dt) latest FROM tw GROUP BY uid,topic
 ), baseline AS (
  SELECT d.user_id uid,t.key topic,(t.value->>'correct')::numeric correct,(t.value->>'total')::numeric total
  FROM diagnostics d CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(d.categories)='object' THEN d.categories ELSE '{}'::jsonb END) t
  WHERE t.key IN ('Venta','Equipos','Tecnología','ColorOS','Competencia') AND (t.value->>'total')::numeric>0
 ), topic_scores AS (
  SELECT coalesce(b.uid,m.uid) uid,coalesce(b.topic,m.topic) topic,
   CASE WHEN b.total>0 THEN round(100*b.correct/b.total)::int END baseline,
   round(100*(coalesce(m.wc,0)+CASE WHEN b.total>0 THEN least(2,b.total)*b.correct/b.total ELSE 0 END)/
    nullif(coalesce(m.w,0)+CASE WHEN b.total>0 THEN least(2,b.total) ELSE 0 END,0))::int score,
   coalesce(m.evidence,0) evidence,coalesce(m.correct,0) correct,coalesce(m.total,0) total,coalesce(b.total,0) baseline_total,m.latest
  FROM baseline b FULL JOIN tmetric m USING(uid,topic)
 ), topics AS (
  SELECT uid,jsonb_object_agg(topic,jsonb_build_object('score',score,'baseline',baseline,'delta',score-baseline,'correct',correct,'total',total,'baseline_total',baseline_total,'latest',latest,'evidence',evidence)) v,
   jsonb_build_object('score',round(avg(score)),'baseline',round(avg(baseline)),'delta',round(avg(score) FILTER(WHERE baseline IS NOT NULL)-avg(baseline)),'coverage',count(*),'updated_topics',count(*) FILTER(WHERE evidence>0),'latest',max(latest)) general
  FROM topic_scores WHERE score IS NOT NULL GROUP BY uid
 ), bonus AS (
  SELECT l.uid,sum(l.xp) xp FROM academy_engine_private.reward_ledger l JOIN allowed al ON al.uid=l.uid GROUP BY l.uid
 )
 SELECT coalesce(jsonb_agg(jsonb_build_object('uid',a.uid,'metrics',coalesce(m.v,'{}'::jsonb),'topics',coalesce(t.v,'{}'::jsonb),'general',t.general,'bonus_xp',coalesce(b.xp,0))),'[]'::jsonb)
 FROM allowed a LEFT JOIN metrics m ON m.uid=a.uid LEFT JOIN topics t ON t.uid=a.uid LEFT JOIN bonus b ON b.uid=a.uid);
END $function$;

CREATE OR REPLACE FUNCTION academy_engine_private.evidence(p_uid uuid, p_since timestamp with time zone, p_until timestamp with time zone)
 RETURNS TABLE(uid uuid, topic text, subtopic text, source text, happened timestamp with time zone, good numeric, total numeric, weight numeric)
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select a.user_id,c.key,''::text,'diagnóstico',a.finished_at,
 least((c.value->>'total')::numeric,greatest(0,(c.value->>'correct')::numeric)),(c.value->>'total')::numeric,0.65::numeric
 from public.academy_diag_attempt a cross join lateral jsonb_each(case when jsonb_typeof(a.categories)='object' then a.categories else '{}'::jsonb end) c
 where not academy_arena_online.is_trial_user(a.user_id) and (p_uid is null or a.user_id=p_uid) and a.finished_at>=p_since and a.finished_at<p_until
 and jsonb_typeof(c.value->'correct')='number' and jsonb_typeof(c.value->'total')='number' and (c.value->>'total')::numeric>0
 union all
 select r.uid,coalesce(q.topic,b.category),coalesce(b.quest_id,''),'contrarreloj',r.saved_at,(i.choice=b.correct)::int::numeric,1,1
 from academy_path_private.cr_round r join academy_path_private.cr_item i on i.round_id=r.id
 join academy_path_private.cr_bank b on b.id=i.bank_id left join academy_path_private.quest_bank q on q.id=b.quest_id
 where not academy_arena_online.is_trial_user(r.uid) and (p_uid is null or r.uid=p_uid) and r.saved_at>=p_since and r.saved_at<p_until and i.choice is not null
 union all
 select a.uid,a.topic,''::text,'seguimiento',a.completed_at,least(10,greatest(0,a.score)),10,1.15
 from academy_path_private.attempt a where not academy_arena_online.is_trial_user(a.uid) and (p_uid is null or a.uid=p_uid) and a.completed_at>=p_since and a.completed_at<p_until and a.score is not null
 union all
 select a.user_id,k.topic,k.subtopic,'simulación',a.recorded_at,least(k.maxval,greatest(0,(a.rubric->>k.key)::numeric))/k.maxval,1,1.25
 from public.academy_practice_attempt a cross join (values
 ('need','Venta','sale-needs',15::numeric),('benefits','Venta','sale-battery',25),('pillars','Equipos','',20),
 ('objections','Venta','sale-brand',20),('trust','Venta','sale-brand',10),('closing','Venta','sale-close',10)
 ) k(key,topic,subtopic,maxval)
 where not academy_arena_online.is_trial_user(a.user_id) and (p_uid is null or a.user_id=p_uid) and a.recorded_at>=p_since and a.recorded_at<p_until and a.turns>0 and a.grade is not null and jsonb_typeof(a.rubric->k.key)='number'
 union all
 select j.uid,m.topic,m.subtopic,'camino',m.answered_at,m.passed::int::numeric,1,0.85
 from academy_engine_private.journey j join academy_engine_private.mission m on m.journey_id=j.id
 where not academy_arena_online.is_trial_user(j.uid) and (p_uid is null or j.uid=p_uid) and m.answered_at>=p_since and m.answered_at<p_until and m.passed is not null
 union all
 select x.uid,t.topic,''::text,'arena online',r.updated_at,
 least((v.value->>'total')::numeric,greatest(0,(v.value->>'correct')::numeric)),(v.value->>'total')::numeric,0.90::numeric
 from academy_arena_online.rooms r
 cross join lateral (values(r.p1,r.state->'stats'->0),(r.p2,r.state->'stats'->1)) x(uid,stats)
 cross join lateral jsonb_each(case when jsonb_typeof(x.stats->'topics')='object' then x.stats->'topics' else '{}'::jsonb end) v
 cross join lateral (select case
  when lower(v.key) in ('venta','ventas','argumentos de venta') then 'Venta'
  when lower(v.key) in ('coloros','migración','seguridad','personalización','sistema operativo') then 'ColorOS'
  when lower(v.key) in ('competencia','comparativa') then 'Competencia'
  when lower(v.key) in ('equipos','modelos','catálogo') or lower(v.key) ~ '^(oppo |reno|find|a[0-9])' then 'Equipos'
  when lower(v.key) in ('tecnología','alianzas','batería','cámara','carga','conectividad','memoria','pantalla','procesador','rendimiento','audio','fotografía','resistencia','ia') then 'Tecnología'
  else null end topic) t
 where not r.test_only and r.status='finished' and r.p2 is not null and x.uid is not null
 and (p_uid is null or x.uid=p_uid) and r.updated_at>=p_since and r.updated_at<p_until
 and t.topic is not null
 and jsonb_typeof(v.value->'total')='number' and jsonb_typeof(v.value->'correct')='number' and (v.value->>'total')::numeric>0
 union all
 -- Unverified offline results may guide only the individual's learning, never the
 -- collective cache or competitive scoring. Cap influence per topic and session.
 select p.uid,v.key,''::text,'arena práctica',p.saved_at,
 least((v.value->>'total')::numeric,20)*least(1,greatest(0,(v.value->>'correct')::numeric/nullif((v.value->>'total')::numeric,0))),
 least((v.value->>'total')::numeric,20),0.25::numeric
 from academy_arena_private.match p
 cross join lateral jsonb_each(case when jsonb_typeof(p.payload->'practice_metrics'->'topics')='object' then p.payload->'practice_metrics'->'topics' else '{}'::jsonb end) v
 where not academy_arena_online.is_trial_user(p.uid) and p_uid is not null and p.uid=p_uid and p.saved_at>=p_since and p.saved_at<p_until
 and p.payload->'validated_practice'='true'::jsonb
 and v.key in ('Venta','Equipos','Tecnología','ColorOS','Competencia')
 and jsonb_typeof(v.value->'total')='number' and jsonb_typeof(v.value->'correct')='number' and (v.value->>'total')::numeric>0;
$function$;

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
 return (with roster_all as (
 select t.advisor_id uid from public.academy_team t where scope_id is not null and t.supervisor_id=scope_id
 union select a.id from public.asesores a where scope_id is null
 union select p.user_id from public.academy_profiles p where scope_id is null
 union select s.user_id from public.academy_staff s where scope_id is null and s.active
 ), roster as (select uid from roster_all where not academy_arena_online.is_trial_user(uid)), matches as (
 select r.id,r.updated_at date,r.map,coalesce(r.state->>'mode','territory') mode,x.uid,x.side,r.state->'stats'->x.side st,coalesce(r.state->'errors'->x.side,'[]'::jsonb) errs,(r.state->>'winner')::int winner,r.state->>'reason' reason,coalesce(r.state->>'async','false')='true' as async
 from academy_arena_online.rooms r cross join lateral (values(r.p1,0),(r.p2,1)) x(uid,side) join roster ro on ro.uid=x.uid where not r.test_only and r.status='finished' and r.p2 is not null and r.state->>'winner' is not null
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
end $function$;

CREATE OR REPLACE FUNCTION academy_arena_online.supervisor_stats()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select case when not academy_arena_private.allowed() then null else coalesce((
 select jsonb_agg(jsonb_build_object('id',s.user_id,'name',academy_arena_online.display_name(s.user_id),'enabled',academy_arena_online.member(s.user_id),
 'sent',c.sent,'received',c.received,'accepted',c.accepted,'declined',c.declined,'pending',c.pending,'not_answered',c.not_answered,
 'matches',g.matches,'finished',g.finished,'wins',g.wins,'losses',g.losses,'draws',g.draws,'playing',g.playing,'correct',g.correct,'total',g.total,'last',greatest(g.last,c.last))
 order by lower(academy_arena_online.display_name(s.user_id))) from public.academy_staff s
 cross join lateral (select count(*) filter(where d.sender=s.user_id)::int sent,count(*) filter(where d.recipient=s.user_id)::int received,
 count(*) filter(where d.status='accepted')::int accepted,count(*) filter(where d.recipient=s.user_id and d.status='declined')::int declined,
 count(*) filter(where d.recipient=s.user_id and d.status='pending' and d.expires_at>now())::int pending,
 count(*) filter(where d.recipient=s.user_id and (d.status='expired' or (d.status='pending' and d.expires_at<=now())))::int not_answered,
 max(d.created_at) last from academy_arena_online.challenges d where s.user_id in(d.sender,d.recipient) and not academy_arena_online.is_trial_user(d.sender) and not academy_arena_online.is_trial_user(d.recipient)) c
 cross join lateral (select count(*) filter(where r.p2 is not null)::int matches,count(*) filter(where r.status='finished')::int finished,
 count(*) filter(where r.status='finished' and (r.state->>'winner')::int=case when r.p1=s.user_id then 0 else 1 end)::int wins,
 count(*) filter(where r.status='finished' and (r.state->>'winner')::int=case when r.p1=s.user_id then 1 else 0 end)::int losses,
 count(*) filter(where r.status='finished' and (r.state->>'winner')::int=-1)::int draws,
 count(*) filter(where r.status='playing')::int playing,
 coalesce(sum((r.state->'stats'->(case when r.p1=s.user_id then 0 else 1 end)->>'correct')::int),0)::int correct,
 coalesce(sum((r.state->'stats'->(case when r.p1=s.user_id then 0 else 1 end)->>'total')::int),0)::int total,max(r.updated_at) last
 from academy_arena_online.rooms r where not r.test_only and s.user_id in(r.p1,r.p2) and r.p2 is not null) g
 where s.role='supervisor' and s.active),'[]'::jsonb) end
$function$;

CREATE OR REPLACE FUNCTION academy_arena_online.next_question(s jsonb, p_tier integer, p_previous text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare selected record; options_shuffled jsonb; correct_index integer; players uuid[];
begin
 if p_tier not between 1 and 4 then return null; end if;
 select coalesce(array_agg(value::uuid) filter(where value is not null),'{}'::uuid[]) into players
 from jsonb_array_elements_text(coalesce(s->'question_players','[]'::jsonb)) x(value);
 with current_raw as materialized (
  select h.e->>'id' id,h.e->>'hash' hash,h.ord from jsonb_array_elements(coalesce(s->'question_history','[]'::jsonb)) with ordinality h(e,ord)
 ), previous_rooms as materialized (
  select distinct r.id,r.updated_at,r.state
  from unnest(players) p(uid)
  cross join lateral (
   select z.id,z.updated_at,z.state from academy_arena_online.rooms z
   where not z.test_only and (z.p1=p.uid or z.p2=p.uid) and z.id::text is distinct from s->>'question_room'
    and z.updated_at>=now()-interval '60 days'
    and jsonb_typeof(z.state->'question_history')='array'
    and jsonb_array_length(z.state->'question_history')>0
   order by z.updated_at desc,z.id limit 20
  ) r
 ), prior_raw as materialized (
  select h.e->>'id' id,h.e->>'hash' hash,r.updated_at,h.ord
  from previous_rooms r cross join lateral jsonb_array_elements(r.state->'question_history') with ordinality h(e,ord)
 ), current_hash as (select hash,max(ord) last_ord from current_raw group by hash),
 current_id as (select id,max(ord) last_ord from current_raw group by id),
 prior_hash as (select hash,max(updated_at) last_seen from prior_raw group by hash),
 prior_id as (select id,max(updated_at) last_seen from prior_raw group by id),
 families as materialized (
  select distinct academy_question_private.arena_family(id) family from (
   (select id from current_raw order by ord desc limit 40)
   union all
   (select id from prior_raw order by updated_at desc,ord desc limit 80)
  ) r
 ), bank as materialized (
  select v.*,md5(v.question) qhash,academy_question_private.arena_family(v.bank_key) family
  from academy_question_private.arena_sales_variants('competitive',p_tier) v
  where v.question is not null and jsonb_array_length(v.options)=4
 ), unique_texts as materialized (
  select distinct on (v.qhash) v.*,
   greatest(ch.last_ord,ci.last_ord) current_ord,
   greatest(ph.last_seen,pi.last_seen) past_at,
   case when v.bank_key=p_previous then 1 else 0 end immediate,
   case when f.family is not null then 1 else 0 end family_recent
  from bank v
  left join current_hash ch on ch.hash=v.qhash left join current_id ci on ci.id=v.bank_key
  left join prior_hash ph on ph.hash=v.qhash left join prior_id pi on pi.id=v.bank_key
  left join families f on f.family=v.family
  order by v.qhash,case when v.bank_key=p_previous then 1 else 0 end,
   greatest(ch.last_ord,ci.last_ord) nulls first,greatest(ph.last_seen,pi.last_seen) nulls first,random()
 )
 select v.* into selected from unique_texts v order by
  (v.current_ord is not null)::integer, v.immediate,
  (v.past_at is not null)::integer,
  v.current_ord nulls first,v.past_at nulls first,
  v.family_recent,
  -ln(greatest(random(),0.000001))*count(*) over(partition by v.topic) /
    (case v.topic when 'Venta' then 45.0 when 'Competencia' then 35.0 when 'Equipos' then 8.0 when 'Tecnología' then 7.0 else 5.0 end)
    * case when v.bank_key like '%:applied:%' then 0.65 else 1.0 end
 limit 1;
 if not found then return null; end if;
 select jsonb_agg(a.val order by a.pos),max(a.pos-1) filter(where a.ord=selected.correct+1)
 into options_shuffled,correct_index
 from (select e.val,e.ord,row_number() over(order by random()) pos from jsonb_array_elements(selected.options) with ordinality e(val,ord)) a;
 return jsonb_build_object('id',selected.bank_key,'category',selected.topic,'q',selected.question,'opts',options_shuffled,'answer',correct_index,'token',gen_random_uuid());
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
 if academy_arena_online.is_trial_user(uid) and action not in ('invite','list','personal_history','master_history','master_replay','state') then raise exception 'El perfil Máster solo puede observar partidas reales y practicar en modo de prueba' using errcode='42501';end if;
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
  select * into r from academy_arena_online.rooms x where not x.test_only and uid in(x.p1,x.p2) and x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and x.updated_at>now()-interval '2 hours' order by x.created_at desc limit 1 for update;
  if found then
   if not coalesce((r.state->>'matchmaking')::boolean,false) then raise exception 'Ya tienes una partida abierta. Continúala desde Partidas.';end if;
   if r.status='waiting' and r.p1=uid then
    update academy_arena_online.rooms x set state=x.state||jsonb_build_object('queue_expires_at',nowms+25000),updated_at=clock_timestamp() where x.id=r.id returning * into r;
   end if;
   return academy_arena_online.view_room(r,case when uid=r.p1 then 0 else 1 end,nowms);
  end if;
  -- Only users who explicitly joined the search queue and still send heartbeats.
  select * into r from academy_arena_online.rooms x
   where not x.test_only and x.status='waiting' and x.p2 is null and x.p1<>uid and coalesce((x.state->>'matchmaking')::boolean,false)
    and x.state->>'mode'=qmode and (x.state->>'queue_expires_at')::bigint>nowms
    and academy_arena_online.member(x.p1) and not academy_arena_online.is_trial_user(x.p1)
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
  select * into r from academy_arena_online.rooms x where not x.test_only and uid in (x.p1,x.p2) and x.status in ('waiting','playing') and coalesce((x.state->>'matchmaking')::boolean,false) order by x.created_at desc limit 1 for update;
  if not found then return jsonb_build_object('status','cancelled');end if;
  if r.status='waiting' and uid=r.p1 then update academy_arena_online.rooms x set status='cancelled',updated_at=clock_timestamp() where x.id=r.id returning * into r;end if;
  return academy_arena_online.view_room(r,case when uid=r.p1 then 0 else 1 end,nowms);
 elsif action='list' then
  perform academy_arena_online.settle_due(array[uid],nowms);
  return jsonb_build_object('master',master,'rooms',coalesce((select jsonb_agg(v order by v->>'date' desc) from (
  select jsonb_build_object('id',x.id,'map',x.map,'mode',coalesce(x.state->>'mode','classic'),'status',x.status,'mine',true,'async',coalesce(x.state->>'async','false')='true','turn_deadline',x.state->'turn_deadline','awaiting_you',(x.state->>'turn')::int=case when uid=x.p1 then 0 else 1 end,'turn_serial',x.state->'turn_serial','matchmaking',coalesce((x.state->>'matchmaking')::boolean,false),'code',case when x.p1=uid and x.status='waiting' and not coalesce((x.state->>'matchmaking')::boolean,false) then x.code else null end,'p1',coalesce(academy_arena_online.display_name(x.p1),'Jugador 1'),'p2',coalesce(academy_arena_online.display_name(x.p2),'Por confirmar'),'date',x.created_at,'winner',x.state->'winner') v
  from academy_arena_online.rooms x where not x.test_only and uid in (x.p1,x.p2) and x.status in ('waiting','playing') order by x.created_at desc limit 40) z),'[]'::jsonb));
 elsif action='personal_history' then
  perform academy_arena_online.settle_due(array[uid],nowms);
  with matches as (
   select x.id,x.map,coalesce(x.state->>'mode','classic') mode,x.updated_at date,x.state->>'reason' reason,coalesce(x.state->>'async','false')='true' as async,coalesce(academy_arena_online.display_name(case when uid=x.p1 then x.p2 else x.p1 end),'Participante') opponent,
   case when (x.state->>'winner')::int=-1 then 'draw' when (x.state->>'winner')::int=case when uid=x.p1 then 0 else 1 end then 'victory' else 'defeat' end result
   from academy_arena_online.rooms x where not x.test_only and uid in(x.p1,x.p2) and x.p2 is not null and x.status='finished' and x.state->>'winner' is not null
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
   where not x.test_only and x.p2 is not null and x.status=case when args->>'status'='playing' then 'playing' else 'finished' end
  ), filtered as (select * from named where strpos(lower(coalesce(p1,'')||' '||coalesce(p2,'')),lower(left(btrim(coalesce(args->>'query','')),100)))>0 or btrim(coalesce(args->>'query',''))=''),
  page as (select * from filtered order by date desc,id desc limit 12 offset greatest(0,least(100000,coalesce((args->>'offset')::int,0))))
  select jsonb_build_object('total',count(*),'rows',coalesce((select jsonb_agg(to_jsonb(page) order by date desc,id desc) from page),'[]'::jsonb)) into data from filtered;
  return data;
 elsif action='master_replay' then
  if not master then raise exception 'Solo Máster' using errcode='42501';end if;
  perform academy_arena_online.settle_due(null::uuid[],nowms);
  mid:=(args->>'id')::uuid;
  select * into r from academy_arena_online.rooms x where not x.test_only and x.id=mid and x.p2 is not null and x.status in ('playing','finished');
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
  if not found or r.test_only or academy_arena_online.is_trial_user(r.p1) or r.status<>'waiting' or coalesce((r.state->>'matchmaking')::boolean,false) or r.p1=uid or r.created_at<now()-interval '2 hours' then raise exception 'Código inválido o sala no disponible';end if;
  perform academy_arena_online.settle_due(array[uid],nowms);
  if exists(select 1 from academy_arena_online.rooms x where x.status in ('waiting','playing') and coalesce(x.state->>'async','false')<>'true' and uid in (x.p1,x.p2) and x.updated_at>now()-interval '2 hours') then raise exception 'Ya tienes una partida abierta';end if;
  update academy_arena_online.rooms x set p2=uid,status='playing',state=x.state||jsonb_build_object('started_at',nowms,'last_capture_at',nowms,'ends_at',case when x.state->>'mode'='territory' then nowms+600000 else null end),updated_at=clock_timestamp() where x.id=r.id returning * into r;
  return academy_arena_online.view_room(r,1,nowms);
 end if;
 mid:=(args->>'id')::uuid;
 select * into r from academy_arena_online.rooms x where x.id=mid for update;
 if not found or r.test_only or (uid<>r.p1 and uid is distinct from r.p2 and not master) then raise exception 'Partida no disponible' using errcode='42501';end if;
 side:=case when academy_arena_online.is_trial_user(uid) then -1 when uid=r.p1 then 0 when uid=r.p2 then 1 else -1 end;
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
 if academy_arena_online.is_trial_user(caller) and action not in ('directory','wallet','inbox') then raise exception 'El perfil Máster no participa en retos reales' using errcode='42501';end if;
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
   from academy_arena_online.challenges c left join academy_arena_online.rooms rm on rm.id=c.room_id where caller in(c.sender,c.recipient) and not academy_arena_online.is_trial_user(c.sender) and not academy_arena_online.is_trial_user(c.recipient) order by c.created_at desc limit 60) d),'[]'::jsonb);
 elsif action='send' then
  dest:=(args->>'recipient')::uuid;
  stake:=academy_arena_online.op_amount(args->'stake_op');
  if dest=caller or academy_arena_online.is_trial_user(dest) or not academy_arena_online.member(dest) or exists(select 1 from public.academy_staff m where m.user_id=dest and m.active and m.role='master') then raise exception 'Participante no disponible';end if;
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
 if not found or caller not in(ch.sender,ch.recipient) or academy_arena_online.is_trial_user(ch.sender) or academy_arena_online.is_trial_user(ch.recipient) then raise exception 'Reto no disponible' using errcode='42501';end if;
 if action in ('accept','start_async','decline','cancel') then
  perform pg_advisory_xact_lock(hashtextextended(least(ch.sender,ch.recipient)::text,5221));
  perform pg_advisory_xact_lock(hashtextextended(greatest(ch.sender,ch.recipient)::text,5221));
 end if;
 select * into ch from academy_arena_online.challenges c where c.id=ch.id for update;
 if not found or caller not in(ch.sender,ch.recipient) or academy_arena_online.is_trial_user(ch.sender) or academy_arena_online.is_trial_user(ch.recipient) then raise exception 'Reto no disponible' using errcode='42501';end if;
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

CREATE OR REPLACE FUNCTION academy_arena_private.save(p_id uuid, p_data jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare n int; stored jsonb; reviewed jsonb; validated_n integer;
begin
 if not academy_arena_online.allowed() then raise exception 'Acceso no autorizado' using errcode='42501';end if;
 if academy_arena_online.is_trial_user(auth.uid()) then return true;end if;
 if p_id is null or p_data is null or jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>160000 then raise exception 'Partida no válida';end if;
 select jsonb_array_length(regions) into n from academy_arena_online.maps where id=p_data->>'map';
 if n is null or not academy_arena_online.map_mode_allowed(p_data->>'map',academy_arena_online.mode(p_data->>'mode')) or coalesce(p_data->>'result','') not in ('victory','defeat','draw','abandoned') or jsonb_typeof(p_data->'events') is distinct from 'array' or jsonb_typeof(p_data->'owners') is distinct from 'array' then raise exception 'Partida no válida';end if;
 if jsonb_array_length(p_data->'events')>500 or jsonb_array_length(p_data->'owners')<>n then raise exception 'Partida no válida';end if;
 -- Offline reports are only indicative: even when the submitted choice can be checked
 -- against its original practice question, the session itself is not a verified match.
 stored:=(p_data-'answers'-'errors'-'validated_practice'-'practice_metrics')||jsonb_build_object('verified',false);
 if jsonb_typeof(p_data->'answers')='array' then
  if jsonb_array_length(p_data->'answers')>300 then raise exception 'Demasiadas respuestas';end if;
  with items as materialized (
   select e.ord,e.value->>'id' id,case when jsonb_typeof(e.value->'choice')='number' and e.value->>'choice' ~ '^[0-3]$' then (e.value->>'choice')::int end choice,
   jsonb_typeof(e.value->'choice')='null' timed_out
   from jsonb_array_elements(p_data->'answers') with ordinality e(value,ord)
  ), validated as materialized (
   select i.ord,v.bank_key id,v.topic,v.question,v.options,v.correct,i.choice,coalesce(i.choice=v.correct,false) ok
   from generate_series(1,4) t(n) cross join lateral academy_question_private.variants('practice',t.n) v
   join items i on i.id=v.bank_key
   where i.choice between 0 and jsonb_array_length(v.options)-1 or i.timed_out
  ), topics as (
   select topic,count(*) total,count(*) filter(where ok) correct from validated group by topic
  ), errors as (
   select jsonb_build_object('category',v.topic,'question',v.question,'selected',case when v.choice is null then 'Sin respuesta' else v.options->>v.choice end,'correct',v.options->>v.correct) item,v.ord
   from validated v where not v.ok order by v.ord desc limit 20
  )
  select jsonb_build_object('total',(select count(*) from validated),'correct',(select count(*) from validated where ok),
   'topics',coalesce((select jsonb_object_agg(topic,jsonb_build_object('total',total,'correct',correct)) from topics),'{}'::jsonb),
   'errors',coalesce((select jsonb_agg(item order by ord desc) from errors),'[]'::jsonb)) into reviewed;
  validated_n:=coalesce((reviewed->>'total')::int,0);
  stored:=stored||jsonb_build_object('validated_practice',validated_n>0,'practice_metrics',reviewed);
 end if;
 insert into academy_arena_private.match(id,uid,payload) values(p_id,auth.uid(),stored) on conflict(id) do nothing;
 return true;
end $function$;

CREATE OR REPLACE FUNCTION academy_arena_private.practice_sync_v1(p_owner uuid, p_seen text[], p_context boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid:=auth.uid(); ids jsonb:='[]'::jsonb; topics jsonb:='[]'::jsonb; saved integer:=0; batch_at timestamptz:=clock_timestamp();
begin
 if u is null or p_owner is distinct from u or not coalesce(academy_arena_online.allowed(),false) then
  raise exception 'Acceso no autorizado' using errcode='42501';
 end if;
 if academy_arena_online.is_trial_user(u) then return jsonb_build_object('ok',true,'saved',0,'ids','[]'::jsonb,'focus','[]'::jsonb);end if;
 if coalesce(cardinality(p_seen),0)>100 or exists(select 1 from unnest(coalesce(p_seen,'{}'::text[])) x where x is null or length(x)>200 or x !~ '^gen:practice:[1-4]:[a-zA-Z0-9:_-]+$') then
  raise exception 'Historial no válido' using errcode='22023';
 end if;
 if coalesce(cardinality(p_seen),0)>0 then
  with requested as (select id,max(ord) ord from unnest(p_seen) with ordinality x(id,ord) group by id),
   tiers as (select distinct split_part(id,':',3)::integer tier from requested),
   valid as (select r.id,r.ord from tiers t cross join lateral academy_question_private.variants('practice',t.tier) v join requested r on r.id=v.bank_key)
  insert into academy_arena_private.practice_seen_v1(uid,bank_key,seen_at)
   select u,id,batch_at+ord*interval '1 microsecond' from valid
   on conflict(uid,bank_key) do update set seen_at=greatest(academy_arena_private.practice_seen_v1.seen_at,excluded.seen_at);
  get diagnostics saved=row_count;
 end if;
 if coalesce(p_context,false) then
  select coalesce(jsonb_agg(z.bank_key order by z.seen_at,z.bank_key),'[]'::jsonb) into ids
  from (select bank_key,seen_at from academy_arena_private.practice_seen_v1 where uid=u order by seen_at desc,bank_key desc limit 4096) z;
  select coalesce(jsonb_agg(z.topic order by z.priority desc,z.topic),'[]'::jsonb) into topics
  from (select f.topic,f.priority from academy_engine_private.focus(u) f where f.observations>=3 and f.mastery<0.8 order by f.priority desc,f.topic limit 2) z;
 end if;
 return jsonb_build_object('ok',true,'saved',saved,'ids',ids,'focus',topics);
end $function$;

CREATE OR REPLACE FUNCTION academy_engine_private.capture_reward()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare u uuid; v integer; k text; source uuid; earned timestamptz; a jsonb;
begin
 if tg_table_schema='academy_engine_private' and tg_table_name='journey' then
  if new.completed_at is null or new.steps_done<>20 then return new; end if;
  u:=new.uid;source:=new.id;k:='journey';v:=500;earned:=new.completed_at;
 elsif tg_table_schema='academy_arena_online' and tg_table_name='rooms' then
  if new.test_only or new.status<>'finished' or new.p2 is null or new.state->>'winner' not in ('0','1') then return new; end if;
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
 if u is not null and not academy_arena_online.is_trial_user(u) then
  insert into academy_engine_private.reward_ledger(uid,kind,source_id,xp,earned_at)
  values(u,k,source,v,coalesce(earned,now())) on conflict do nothing;
 end if;
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.academy_practice_submit(p_attempt uuid, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 u uuid:=auth.uid();
 m jsonb;
 n int;
 conv int;
 b int;
 p int;
 o int;
 rude int;
 need int;
 benefit int;
 pillar int;
 objection int;
 trust int;
 closing int;
 g int;
 scores jsonb;
 v_mode text;
 v_outcome text;
 v_version text;
 dyn jsonb;
 response_count int;
 response_total bigint;
 idle_total bigint;
 initial_patience int;
 final_patience int;
 recovery_count int;
 opportunities int;
 warning_count int;
 closes int;
 early int;
 ready_signals int;
 reason_code text;
 personality text;
begin

 if u is null then
  raise exception 'Sesión requerida'
  using errcode='42501';
 end if;

 if academy_arena_online.is_trial_user(u) then return; end if;

 if p_attempt is null
 or p_data is null
 or jsonb_typeof(p_data)<>'object'
 or octet_length(p_data::text)>240000 then
  raise exception 'Intento inválido';
 end if;

 if exists(
  select 1
  from public.academy_practice_attempt a
  where a.id=p_attempt and a.user_id=u
 ) then
  return;
 end if;

 v_mode:=p_data->>'mode';
 v_outcome:=p_data->>'outcome';
 v_version:=p_data->>'version';

 if coalesce(v_version,'') not in ('1','2')
 or coalesce(v_mode,'') not in ('cliente_dificil','cliente_ia')
 or coalesce(v_outcome,'') not in ('won','lost') then
  raise exception 'Modo o resultado inválido';
 end if;

 if jsonb_typeof(p_data->'messages') is distinct from 'array'
 or jsonb_typeof(p_data->'evidence') is distinct from 'array'
 or jsonb_typeof(p_data->'measures') is distinct from 'object' then
  raise exception 'Evidencia incompleta';
 end if;

 if jsonb_array_length(p_data->'messages')
 not between 3 and
 (case when v_version='1' then 40 else 64 end)
 or jsonb_array_length(p_data->'evidence')
 not between
 (case when v_version='1' then 1 else 0 end)
 and 14 then
  raise exception 'Conversación inválida';
 end if;

 if exists(
  select 1
  from jsonb_array_elements(p_data->'messages') x
  where coalesce(x->>'from','') not in ('advisor','buyer')
  or length(coalesce(x->>'text','')) not between 1 and 6000
 ) then
  raise exception 'Mensaje inválido';
 end if;

 n:=coalesce((p_data->>'turns')::int,0);
 conv:=coalesce((p_data->>'conviction')::int,-1);

 if n not between
 (case when v_version='1' then 1 else 0 end)
 and 14
 or conv not between 0 and 100
 or jsonb_array_length(p_data->'evidence')<>n then
  raise exception 'Métricas de turno inválidas';
 end if;

 if (v_outcome='won' and conv<>100)
 or (v_outcome='lost' and conv=100) then
  raise exception 'Resultado inconsistente';
 end if;

 if trim(coalesce(p_data->>'model',''))=''
 or trim(coalesce(p_data->>'scenario',''))=''
 or trim(coalesce(p_data->>'rival',''))='' then
  raise exception 'Escenario incompleto';
 end if;

 m:=p_data->'measures';

 b:=coalesce((m->>'strong_turns')::int,-1);
 p:=coalesce((m->>'pillars')::int,-1);
 o:=coalesce((m->>'objections')::int,-1);
 rude:=coalesce((m->>'rude_turns')::int,-1);

 if b not between 0 and n
 or p not between 0 and 4
 or o not between 0 and n
 or rude not between 0 and n then
  raise exception 'Indicadores inválidos';
 end if;


 -- MÉTRICAS DINÁMICAS V15.9

 if v_version='2' then

  dyn:=p_data->'dynamics';

  if jsonb_typeof(dyn) is distinct from 'object' then
   raise exception 'Faltan métricas dinámicas';
  end if;

  personality:=coalesce(dyn->>'personality','');
  reason_code:=coalesce(dyn->>'reason_code','');

  if personality not in (
   'impaciente',
   'indeciso',
   'leal',
   'experto',
   'desconfiado',
   'practico',
   'apresurado'
  )
  or reason_code not in (
   'closed',
   'timeout',
   'impatience',
   'trust',
   'objections',
   'weak_arguments',
   'premature_close',
   'turn_limit'
  ) then
   raise exception 'Personalidad o motivo inválido';
  end if;

  if (v_outcome='won')<>(reason_code='closed')
  or (n=0 and reason_code<>'timeout') then
   raise exception 'Desenlace incompatible';
  end if;

  response_count:=coalesce((dyn->>'response_count')::int,-1);
  response_total:=coalesce((dyn->>'response_total_ms')::bigint,-1);
  idle_total:=coalesce((dyn->>'idle_total_ms')::bigint,-1);
  initial_patience:=coalesce((dyn->>'patience_initial')::int,-1);
  final_patience:=coalesce((dyn->>'patience_final')::int,-1);
  recovery_count:=coalesce((dyn->>'recoveries')::int,-1);
  opportunities:=coalesce((dyn->>'recovery_opportunities')::int,-1);
  warning_count:=coalesce((dyn->>'warnings')::int,-1);
  closes:=coalesce((dyn->>'closing_attempts')::int,-1);
  early:=coalesce((dyn->>'premature_closes')::int,-1);
  ready_signals:=coalesce((dyn->>'ready_signals')::int,-1);

  if response_count<>n
  or response_total not between 0 and n::bigint*3600000
  or idle_total not between 0 and response_total+150000
  or initial_patience not between 0 and 100
  or final_patience not between 0 and 100
  or opportunities not between 0 and n
  or recovery_count not between 0 and opportunities
  or warning_count not between 0 and n+1
  or closes not between 0 and n
  or early not between 0 and closes
  or ready_signals not between 0 and n then
   raise exception 'Métricas dinámicas inválidas';
  end if;

  if n=0 and (
   b<>0
   or p<>0
   or o<>0
   or rude<>0
   or m->>'trust'='true'
   or m->>'discovery'='true'
  ) then
   raise exception 'Intento sin argumentos inconsistente';
  end if;

  if exists(
   select 1
   from jsonb_array_elements(p_data->'evidence') x
   where coalesce((x->>'response_ms')::bigint,-1)
    not between 0 and 3600000
   or coalesce((x->>'idle_ms')::bigint,-1)
    not between 0 and (x->>'response_ms')::bigint
   or coalesce((x->>'patience_before')::int,-1)
    not between 0 and 100
   or coalesce((x->>'patience_after')::int,-1)
    not between 0 and 100
  ) then
   raise exception 'Evidencia dinámica inválida';
  end if;

 end if;


 -- RÚBRICA COMERCIAL: 100 PUNTOS

 need:=
  case when m->>'discovery'='true' then 8 else 0 end
  + case when b>=1 then 7 else 0 end;

 benefit:=round(25.0*least(b,2)/2.0)::int;

 pillar:=round(20.0*least(p,3)/3.0)::int;

 objection:=greatest(
  0,
  round(20.0*least(o,2)/2.0)::int
  - case when m->>'pending'='true' then 5 else 0 end
 );

 trust:=case
  when m->>'trust'='true'
  then greatest(0,10-rude*3)
  else 0
 end;

 closing:=case when v_outcome='won' then 10 else 0 end;

 g:=case
  when n=0 then 0
  else need+benefit+pillar+objection+trust+closing
 end;

 scores:=jsonb_build_object(
  'need',need,
  'benefits',benefit,
  'pillars',pillar,
  'objections',objection,
  'trust',trust,
  'closing',closing
 );

 insert into public.academy_practice_attempt(
  id,user_id,mode,outcome,model,scenario,rival,
  conviction,turns,grade,rubric,payload
 )
 values(
  p_attempt,
  u,
  v_mode,
  v_outcome,
  left(p_data->>'model',180),
  left(p_data->>'scenario',250),
  left(p_data->>'rival',180),
  conv,
  n,
  g,
  scores,
  p_data
 )
 on conflict(id) do nothing;

end $function$;

CREATE OR REPLACE FUNCTION academy_arena_online.mark_test_room()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
BEGIN
 IF academy_arena_online.is_trial_user(NEW.p1) OR academy_arena_online.is_trial_user(NEW.p2) OR (TG_OP='UPDATE' AND OLD.test_only) THEN NEW.test_only:=true; END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION academy_arena_online.mark_test_room() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER academy_mark_test_room BEFORE INSERT OR UPDATE OF p1,p2,test_only ON academy_arena_online.rooms FOR EACH ROW EXECUTE FUNCTION academy_arena_online.mark_test_room();
-- Refresh derived learning aggregate after excluding old test activity.
UPDATE academy_engine_private.collective_cache SET refreshed_at='-infinity'::timestamptz;
SELECT academy_engine_private.refresh_collective();

