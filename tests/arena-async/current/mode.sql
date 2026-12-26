CREATE OR REPLACE FUNCTION academy_arena_online.mode(p text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin if p is null then return 'classic';end if;if p not in ('flag','territory','classic') then raise exception 'Modo inválido';end if;return p;end $function$
;
