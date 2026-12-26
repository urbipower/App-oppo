CREATE OR REPLACE FUNCTION academy_arena_online.event(s jsonb, e jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case when jsonb_array_length(s->'events')<600 then jsonb_set(s,'{events}',s->'events'||jsonb_build_array(e)) else s end
$function$
;
