CREATE OR REPLACE FUNCTION academy_arena_online.finish_mode(s jsonb, w integer, reason text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select academy_arena_online.event(s||jsonb_build_object('winner',w,'reason',reason,'attempts','[null,null]'::jsonb,'duel',null),jsonb_build_object('type','end','winner',w,'reason',reason))
$function$
;
