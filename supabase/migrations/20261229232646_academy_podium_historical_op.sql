-- One source for historical OP. Duplicate legacy mirrors are alternatives, never additions.
CREATE OR REPLACE FUNCTION academy_engine_private.op_historical_bases()
RETURNS TABLE(uid uuid, base bigint)
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 WITH keys AS (
  SELECT u.id,trim(both '_' from regexp_replace(lower(trim(coalesce(u.email,''))),'[^a-z0-9]+','_','g')) k
  FROM auth.users u
 ), owners AS (
  SELECT id,k,count(*) OVER(PARTITION BY k) n FROM keys
 )
 SELECT o.id,greatest(0::bigint,coalesce(a.xp,0)::bigint,coalesce(p.xp,0)::bigint,coalesce(w.amount,0))
 FROM owners o LEFT JOIN public.asesores a ON a.id=o.id
 LEFT JOIN public.advisor_progress p ON o.k<>'' AND o.n=1 AND p.advisor_key=o.k
 LEFT JOIN academy_arena_online.op_opening w ON w.uid=o.id
$$;
REVOKE ALL ON FUNCTION academy_engine_private.op_historical_bases() FROM PUBLIC,anon,authenticated;

-- All historical rewards, not the performance score and not the spendable balance.
CREATE OR REPLACE FUNCTION academy_arena_private.op_rank()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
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
  WHERE academy_arena_online.member(u.id)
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
END $$;
REVOKE ALL ON FUNCTION academy_arena_private.op_rank() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION academy_arena_private.op_rank() TO authenticated;
CREATE OR REPLACE FUNCTION public.academy_op_rank()
RETURNS jsonb LANGUAGE sql STABLE SET search_path=pg_catalog AS $$ SELECT academy_arena_private.op_rank() $$;
REVOKE ALL ON FUNCTION public.academy_op_rank() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.academy_op_rank() TO authenticated;

-- Own profile and ranking use the same historical base and the same ledger.
-- No changes to wagers, available OP, or existing earned rewards.
CREATE OR REPLACE FUNCTION academy_engine_private.reward_summary(p_kind text,p_source uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE u uuid:=auth.uid(); v jsonb; base bigint;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 PERFORM academy_path_private.require_role(array['master','supervisor','promoter']);
 SELECT b.base INTO base FROM academy_engine_private.op_historical_bases() b WHERE b.uid=u;
 SELECT jsonb_build_object('total',coalesce(sum(xp),0),'journey',coalesce(sum(xp) FILTER(WHERE kind='journey'),0),
 'arena_human',coalesce(sum(xp) FILTER(WHERE kind='arena_human'),0),'arena_bot',coalesce(sum(xp) FILTER(WHERE kind='arena_bot'),0),
 'award',coalesce(sum(xp) FILTER(WHERE kind=p_kind AND source_id=p_source),0))
 INTO v FROM academy_engine_private.reward_ledger WHERE uid=u;
 RETURN v||jsonb_build_object('base',coalesce(base,0),'historical',coalesce(base,0)+(v->>'total')::bigint,'wallet',academy_arena_online.op_wallet(u));
END $$;
