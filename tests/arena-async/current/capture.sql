CREATE OR REPLACE FUNCTION academy_arena_online.capture(s jsonb, m jsonb, i integer, side integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
 if (s->'owners'->>i)::int=side then return s; end if;
 s:=jsonb_set(s,array['owners',i::text],to_jsonb(side))||jsonb_build_object('last_capture_at',floor(extract(epoch from clock_timestamp())*1000)::bigint);
 s:=academy_arena_online.event(s,jsonb_build_object('type','capture','i',i,'side',side));
 return academy_arena_online.check_mode(s,m);
end $function$
;
