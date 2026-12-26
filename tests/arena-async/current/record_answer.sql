CREATE OR REPLACE FUNCTION academy_arena_online.record_answer(s jsonb, side integer, ok boolean, category text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare st jsonb; p text[];
begin
 st:=s->'stats'->side; st:=st||jsonb_build_object('total',(st->>'total')::int+1,'correct',(st->>'correct')::int+ok::int);
 st:=jsonb_set(st,array['topics',category],jsonb_build_object('total',coalesce((st->'topics'->category->>'total')::int,0)+1,'correct',coalesce((st->'topics'->category->>'correct')::int,0)+ok::int),true);
 return jsonb_set(s,array['stats',side::text],st);
end $function$
;
