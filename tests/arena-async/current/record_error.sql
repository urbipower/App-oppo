CREATE OR REPLACE FUNCTION academy_arena_online.record_error(s jsonb, side integer, ok boolean, q jsonb, choice integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare errs jsonb; item jsonb;
begin
 if ok or q is null or q='null'::jsonb then return s;end if;
 errs:=coalesce(s->'errors','[[],[]]'::jsonb);
 item:=jsonb_build_object('id',q->>'id','category',q->>'category','question',q->>'q','selected',case when choice is null then 'Sin respuesta' else q->'opts'->>choice end,'correct',q->'opts'->>((q->>'answer')::int));
 errs:=jsonb_set(errs,array[side::text],case when jsonb_array_length(errs->side)>=160 then ((errs->side)-0)||jsonb_build_array(item) else (errs->side)||jsonb_build_array(item) end);
 return jsonb_set(s,'{errors}',errs,true);
end $function$
;
