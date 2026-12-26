CREATE OR REPLACE FUNCTION academy_arena_online.adj(s jsonb, m jsonb, i integer, side integer)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select exists(select 1 from jsonb_array_elements_text(m->i->'neighbors') x where (s->'owners'->>(x::int))::int=side)
$function$
;
