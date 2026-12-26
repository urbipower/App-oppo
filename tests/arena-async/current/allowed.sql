CREATE OR REPLACE FUNCTION academy_arena_online.allowed()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 select academy_arena_online.member(auth.uid())
$function$
;
