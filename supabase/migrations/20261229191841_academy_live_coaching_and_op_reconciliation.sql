-- Repair only missing verified Camino rewards; existing rewards are never duplicated.
INSERT INTO academy_engine_private.reward_ledger(uid,kind,source_id,xp,earned_at)
SELECT j.uid,'journey',j.id,500,j.completed_at FROM academy_engine_private.journey j
WHERE j.completed_at IS NOT NULL AND j.steps_done=20 ON CONFLICT DO NOTHING;
CREATE OR REPLACE FUNCTION academy_engine_private.reward_summary(p_kind text,p_source uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE u uuid:=auth.uid(); v jsonb; base integer;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING errcode='42501'; END IF;
 PERFORM academy_path_private.require_role(array['master','supervisor','promoter']);
 SELECT greatest(0,coalesce(a.xp,0)) INTO base FROM public.asesores a WHERE a.id=u;
 SELECT jsonb_build_object('total',coalesce(sum(xp),0),'journey',coalesce(sum(xp) FILTER(WHERE kind='journey'),0),
 'arena_human',coalesce(sum(xp) FILTER(WHERE kind='arena_human'),0),'arena_bot',coalesce(sum(xp) FILTER(WHERE kind='arena_bot'),0),
 'award',coalesce(sum(xp) FILTER(WHERE kind=p_kind AND source_id=p_source),0))
 INTO v FROM academy_engine_private.reward_ledger WHERE uid=u;
 RETURN v||jsonb_build_object('base',coalesce(base,0),'historical',coalesce(base,0)+(v->>'total')::bigint,'wallet',academy_arena_online.op_wallet(u));
END $$;
-- Canonicalize only known topic labels. Unclassified activity is not counted as another category.
CREATE OR REPLACE FUNCTION academy_engine_private.coaching_topic(t text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
 SELECT CASE
 WHEN t IN ('Venta','Ventas','Alianzas') THEN 'Venta'
 WHEN t IN ('Equipos','A7 Pro 5G','Find X10','Find X9 Pro','Flagship','OPPO A6','Reno16 5G','Reno16 F 5G','Serie A') THEN 'Equipos'
 WHEN t IN ('Tecnología','Almacenamiento','Audio','Batería','Cámara','Carga','Conectividad','Memoria','Pantalla','Procesador','Resistencia','Sonido') THEN 'Tecnología'
 WHEN t IN ('ColorOS','Migración','Seguridad','Software') THEN 'ColorOS'
 WHEN t='Competencia' THEN 'Competencia' ELSE NULL END
$$;
REVOKE ALL ON FUNCTION academy_engine_private.coaching_topic(text) FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION academy_engine_private.staff_current(p_ids uuid[])
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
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
  WHERE m.status='finished' AND m.p2 IS NOT NULL AND m.updated_at>=now()-interval '30 days'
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
END $$;
