CREATE OR REPLACE FUNCTION academy_arena_online.question_context(s jsonb, p_room uuid, p1 uuid, p2 uuid)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select s||jsonb_build_object('question_room',p_room,'question_players',jsonb_build_array(p1,p2))
$function$
;
