CREATE OR REPLACE FUNCTION academy_arena_online.area(s jsonb, m jsonb, side integer)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select coalesce(sum((v->>'area')::numeric) filter(where (s->'owners'->>(ord::int-1))::int=side),0)
 from jsonb_array_elements(m) with ordinality a(v,ord)
$function$
;
