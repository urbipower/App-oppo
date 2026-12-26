CREATE OR REPLACE FUNCTION academy_arena_online.duel(s jsonb, m jsonb, i integer, side integer, nowms bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare q jsonb;
begin
 q:=academy_arena_online.next_question(s,(m->i->>'questions')::int);
 if q is null then raise exception 'Banco incompleto'; end if;
 s:=academy_arena_online.remember_question(s,q);
 s:=s||jsonb_build_object('attempts','[null,null]'::jsonb,'duel',jsonb_build_object('i',i,'attacker',side,'defender',(s->'owners'->>i)::int,'need',(m->i->>'questions')::int,'round',1,'score','[0,0]'::jsonb,'q',q,'answers','[null,null]'::jsonb,'start',nowms+2500,'deadline',nowms+17500,'phase','question'));
 return academy_arena_online.event(s,jsonb_build_object('type','duel','i',i,'side',side));
end $function$
;
