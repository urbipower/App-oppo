
-- Shared coaching follow-up. Private table; public RPCs are invoker wrappers
-- over explicitly scoped, authenticated functions.
CREATE TABLE academy_engine_private.coaching_plan (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 uid uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 area text NOT NULL CHECK(area IN ('general','Venta','Equipos','Tecnología','ColorOS','Competencia','cr','human','bot','cliente_dificil','cliente_ia','ai')),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','in_progress','done','verified')),
 baseline int NOT NULL CHECK(baseline BETWEEN 0 AND 59),
 created_at timestamptz NOT NULL DEFAULT now(),
 due_at timestamptz NOT NULL DEFAULT now()+interval '7 days',
 created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 updated_at timestamptz NOT NULL DEFAULT now(),
 updated_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
 completed_at timestamptz,
 verified_at timestamptz,
 verified_score int CHECK(verified_score BETWEEN 70 AND 100)
);
ALTER TABLE academy_engine_private.coaching_plan ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON academy_engine_private.coaching_plan FROM PUBLIC,anon,authenticated;
CREATE UNIQUE INDEX coaching_plan_open_uid_area ON academy_engine_private.coaching_plan(uid,area) WHERE status<>'verified';
CREATE INDEX coaching_plan_uid_created ON academy_engine_private.coaching_plan(uid,created_at DESC);

CREATE FUNCTION academy_engine_private.coaching_plan_scope(p_ids uuid[])
RETURNS SETOF uuid LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE caller uuid:=auth.uid(); r text;
BEGIN
 IF caller IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 r:=academy_path_private.actor_role();
 IF r NOT IN ('master','supervisor') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF r='supervisor' AND NOT EXISTS(SELECT 1 FROM public.academy_staff s WHERE s.user_id=caller AND s.active AND s.can_progress) THEN
  RAISE EXCEPTION 'Sin permiso de progreso' USING ERRCODE='42501';
 END IF;
 IF coalesce(cardinality(p_ids),0)>3000 THEN RAISE EXCEPTION 'Demasiados usuarios'; END IF;
 RETURN QUERY SELECT DISTINCT (d->>'id')::uuid
 FROM jsonb_array_elements(academy_path_private.directory_rows()) d
 WHERE d->>'role'='promoter' AND coalesce(d->>'active','true')<>'false'
 AND (d->>'id')::uuid=ANY(p_ids)
 AND (r='master' OR EXISTS(SELECT 1 FROM public.academy_team t WHERE t.supervisor_id=caller AND t.advisor_id=(d->>'id')::uuid));
END $$;
REVOKE ALL ON FUNCTION academy_engine_private.coaching_plan_scope(uuid[]) FROM PUBLIC,anon,authenticated;

CREATE FUNCTION academy_engine_private.coaching_plan_metric(s jsonb,a text,verification boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $$
DECLARE m jsonb; sufficient boolean;
BEGIN
 IF a='general' THEN
  m:=s->'general'; sufficient:=coalesce((m->>'coverage')::int,0)>=3 AND (NOT verification OR coalesce((m->>'updated_topics')::int,0)>0);
 ELSIF a IN ('Venta','Equipos','Tecnología','ColorOS','Competencia') THEN
  m:=s->'topics'->a; sufficient:= CASE WHEN verification THEN coalesce((m->>'total')::numeric,0)>=5 ELSE coalesce((m->>'total')::numeric,0)+coalesce((m->>'baseline_total')::numeric,0)>=3 END;
 ELSIF a IN ('cr','human','bot','cliente_dificil','cliente_ia','ai') THEN
  m:=s->'metrics'->a; sufficient:=coalesce((m->>'total')::numeric,0)>=CASE WHEN a IN ('cr','human','bot') THEN 5 ELSE 100 END;
 ELSE RETURN NULL; END IF;
 IF sufficient IS DISTINCT FROM true OR (m->>'score') IS NULL THEN RETURN NULL; END IF;
 RETURN m;
END $$;
REVOKE ALL ON FUNCTION academy_engine_private.coaching_plan_metric(jsonb,text,boolean) FROM PUBLIC,anon,authenticated;

CREATE FUNCTION academy_engine_private.coaching_plan_list(p_ids uuid[])
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE allowed uuid[]; needs uuid[]; snaps jsonb; out_rows jsonb;
BEGIN
 SELECT coalesce(array_agg(u),'{}'::uuid[]) INTO allowed FROM academy_engine_private.coaching_plan_scope(p_ids) u;
 SELECT coalesce(array_agg(DISTINCT c.uid),'{}'::uuid[]) INTO needs FROM academy_engine_private.coaching_plan c WHERE c.uid=ANY(allowed) AND c.status='done';
 IF cardinality(needs)>0 THEN
  snaps:=academy_engine_private.staff_current(needs);
  WITH evidence AS (
   SELECT p.id,academy_engine_private.coaching_plan_metric(s,p.area,true) m
   FROM academy_engine_private.coaching_plan p JOIN jsonb_array_elements(snaps) s ON p.uid=(s->>'uid')::uuid
   WHERE p.uid=ANY(needs) AND p.status='done'
  ) UPDATE academy_engine_private.coaching_plan p
  SET status='verified',verified_at=now(),verified_score=(e.m->>'score')::int,updated_at=now()
  FROM evidence e WHERE p.id=e.id AND p.status='done' AND p.completed_at IS NOT NULL
   AND (e.m->>'latest')::timestamptz>p.completed_at AND (e.m->>'score')::int>=70
   AND (e.m->>'score')::int>=p.baseline+10;
 END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(q) ORDER BY q.updated_at DESC),'[]'::jsonb) INTO out_rows FROM (
  SELECT id,uid,area,status,baseline,created_at,due_at,updated_at,completed_at,verified_at,verified_score
  FROM academy_engine_private.coaching_plan WHERE uid=ANY(allowed)
  AND (status<>'verified' OR verified_at>=now()-interval '90 days')
 ) q;
 RETURN out_rows;
END $$;

CREATE FUNCTION academy_engine_private.coaching_plan_action(p_uid uuid,p_area text,p_action text,p_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE snap jsonb; m jsonb; row_plan academy_engine_private.coaching_plan; caller uuid:=auth.uid();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM academy_engine_private.coaching_plan_scope(array[p_uid])) THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_area IS NULL OR p_area NOT IN ('general','Venta','Equipos','Tecnología','ColorOS','Competencia','cr','human','bot','cliente_dificil','cliente_ia','ai') THEN RAISE EXCEPTION 'Área no válida' USING ERRCODE='22023'; END IF;
 IF p_action='create' THEN
  SELECT * INTO row_plan FROM academy_engine_private.coaching_plan WHERE uid=p_uid AND area=p_area AND status<>'verified';
  IF NOT FOUND THEN
   SELECT v INTO snap FROM jsonb_array_elements(academy_engine_private.staff_current(array[p_uid])) v WHERE (v->>'uid')::uuid=p_uid;
   m:=academy_engine_private.coaching_plan_metric(snap,p_area,false);
   IF m IS NULL OR (m->>'score')::int NOT BETWEEN 0 AND 59 THEN RAISE EXCEPTION 'Se necesita evidencia reciente de refuerzo' USING ERRCODE='22023'; END IF;
   INSERT INTO academy_engine_private.coaching_plan(uid,area,baseline,created_by,updated_by)
    VALUES(p_uid,p_area,(m->>'score')::int,caller,caller)
    ON CONFLICT(uid,area) WHERE status<>'verified' DO NOTHING RETURNING * INTO row_plan;
   IF NOT FOUND THEN SELECT * INTO row_plan FROM academy_engine_private.coaching_plan WHERE uid=p_uid AND area=p_area AND status<>'verified'; END IF;
  END IF;
 ELSIF p_action IN ('start','complete') THEN
  UPDATE academy_engine_private.coaching_plan SET status=CASE WHEN p_action='start' THEN 'in_progress' ELSE 'done' END,
   updated_at=now(),updated_by=caller,completed_at=CASE WHEN p_action='complete' THEN now() ELSE NULL END
   WHERE id=p_id AND uid=p_uid AND area=p_area AND status=CASE WHEN p_action='start' THEN 'pending' ELSE 'in_progress' END
   RETURNING * INTO row_plan;
  IF NOT FOUND THEN RAISE EXCEPTION 'El estado cambió. Actualiza el seguimiento.' USING ERRCODE='22023'; END IF;
 ELSE RAISE EXCEPTION 'Acción no válida' USING ERRCODE='22023'; END IF;
 RETURN to_jsonb(row_plan)-'created_by'-'updated_by';
END $$;

CREATE FUNCTION public.academy_coaching_plan_list_v1(p_ids uuid[])
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $$ SELECT academy_engine_private.coaching_plan_list(p_ids) $$;
CREATE FUNCTION public.academy_coaching_plan_action_v1(p_uid uuid,p_area text,p_action text,p_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $$ SELECT academy_engine_private.coaching_plan_action(p_uid,p_area,p_action,p_id) $$;
REVOKE ALL ON FUNCTION academy_engine_private.coaching_plan_list(uuid[]),academy_engine_private.coaching_plan_action(uuid,text,text,uuid),public.academy_coaching_plan_list_v1(uuid[]),public.academy_coaching_plan_action_v1(uuid,text,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION academy_engine_private.coaching_plan_list(uuid[]),academy_engine_private.coaching_plan_action(uuid,text,text,uuid),public.academy_coaching_plan_list_v1(uuid[]),public.academy_coaching_plan_action_v1(uuid,text,text,uuid) TO authenticated;
