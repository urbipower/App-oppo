CREATE OR REPLACE FUNCTION academy_arena_online.map_mode_allowed(p_map text, p_mode text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$select case when p_mode='territory' then p_map in ('estepa','fiordos','volcan') when p_mode in ('flag','classic') then p_map in ('cordillera','bosque','desierto') else false end$function$
;
