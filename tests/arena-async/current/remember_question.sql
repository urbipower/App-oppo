CREATE OR REPLACE FUNCTION academy_arena_online.remember_question(s jsonb, q jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case when q is null then s else jsonb_set(s,'{question_history}',coalesce(s->'question_history','[]'::jsonb)||jsonb_build_array(jsonb_build_object('id',q->>'id','hash',md5(q->>'q'))),true) end
$function$
;
