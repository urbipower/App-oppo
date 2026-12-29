create or replace function academy_arena_online.async_duel_answer(s jsonb,m jsonb,side integer,choice integer,t bigint)
returns jsonb language plpgsql set search_path=pg_catalog as $$
declare d jsonb:=s->'duel';q jsonb:=d->'q';other int:=1-side;atk int:=(d->>'attacker')::int;def int:=(d->>'defender')::int;i int:=(d->>'i')::int;
 oldpair boolean:=not coalesce((d->>'streak')::boolean,false) and coalesce(d->'answers'->other,'null'::jsonb)<>'null'::jsonb;
 ok boolean:=coalesce(choice=(q->>'answer')::int,false);other_ok boolean;point_side int:=-1;winner_side int:=-1;next_side int;score jsonb:=d->'score';
 round_n int:=(d->>'round')::int;need int:=(d->>'need')::int;nextq jsonb;elapsed bigint;
begin
 if q is null or q='null'::jsonb or d->>'phase'<>'question' or side<>(s->>'turn')::int or d->'answers'->side<>'null'::jsonb then return s; end if;
 s:=academy_arena_online.record_answer(s,side,ok,q->>'category');
 s:=academy_arena_online.record_error(s,side,ok,q,choice);
 next_side:=case when ok then side else other end;
 if oldpair then
  other_ok:=coalesce((d->'answers'->other->>'choice')::int=(q->>'answer')::int,false);
  elapsed:=case when choice is null then 15000 else greatest(0,t-(d->>'start')::bigint) end;
  if ok and not other_ok then point_side:=side;
  elsif other_ok and not ok then point_side:=other;
  elsif ok and other_ok and abs(elapsed-(d->'answers'->other->>'elapsed')::bigint)>=100 then point_side:=case when elapsed<(d->'answers'->other->>'elapsed')::bigint then side else other end;
  end if;
 else
  if ok then point_side:=side;end if;
 end if;
 if point_side>=0 then score:=jsonb_set(score,array[point_side::text],to_jsonb((score->>point_side)::int+1));end if;
 s:=academy_arena_online.event(s,jsonb_build_object('type','duel_round','i',i,'attacker',atk,'round',round_n,'winner',point_side));
 s:=jsonb_set(s,array['messages',side::text],to_jsonb(case when ok then '¡Correcto! Conservas la iniciativa.' else 'Incorrecto. Respuesta: '||(q->'opts'->>((q->>'answer')::int))||'. Turno del rival.' end));
 if coalesce((d->>'sudden')::boolean,false) then
  if point_side>=0 then return academy_arena_online.finish_mode(s,point_side,'sudden_death');end if;
  if round_n>=6 then return academy_arena_online.finish_mode(s,-1,'sudden_death');end if;
 elsif (score->>atk)::int>=need or (score->>def)::int>=need then
  winner_side:=case when (score->>atk)::int>=need then atk else def end;
  s:=academy_arena_online.event(s,jsonb_build_object('type','duel_result','i',i,'winner',winner_side));
  if winner_side=atk then s:=academy_arena_online.capture(s,m,i,atk);end if;
  s:=s||jsonb_build_object('duel',null);
  s:=jsonb_set(s,array['messages',winner_side::text],to_jsonb(case when winner_side=atk then '¡Disputa ganada! Conquistaste el territorio y conservas el turno.' else '¡Defendiste el territorio! Conservas el turno.' end));
  s:=jsonb_set(s,array['messages',(1-winner_side)::text],to_jsonb('Disputa resuelta: el rival conserva la iniciativa.'::text));
  return academy_arena_online.async_resolve_action(s,m,side,winner_side,t);
 end if;
 nextq:=academy_arena_online.next_question(s,case when i<0 then 3 else (m->i->>'questions')::int end,q->>'id');
 if nextq is null then raise exception 'Banco incompleto';end if;
 s:=academy_arena_online.remember_question(s,nextq);
 s:=jsonb_set(s,'{duel}',d||jsonb_build_object('round',round_n+1,'score',score,'q',nextq,'answers','[null,null]'::jsonb,'phase','await_open','start',null,'deadline',null,'streak',true));
 if next_side=side then return s;end if;
 return academy_arena_online.async_switch(s,next_side,t);
end $$;
CREATE OR REPLACE FUNCTION academy_arena_online.async_action(s jsonb, m jsonb, side integer, action text, args jsonb, t bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE a jsonb:=s->'attempts'->side; d jsonb:=s->'duel'; q jsonb; i int; choice int; cnt int; ok boolean;
BEGIN
 IF s->'winner'<>'null'::jsonb OR coalesce((s->>'async_cancelled')::boolean,false) OR side<0 OR action='state' THEN RETURN s; END IF;
 IF action='quit' THEN
  IF coalesce((s->'stats'->(1-side)->>'total')::int,0)>0 THEN RETURN academy_arena_online.finish_mode(s,1-side,'abandoned'); END IF;
  RETURN s||jsonb_build_object('async_cancelled',true,'reason','unplayed','attempts','[null,null]'::jsonb,'duel',null);
 END IF;
 IF side<>(s->>'turn')::int THEN RETURN s; END IF;
 IF action='target' AND d='null'::jsonb AND a='null'::jsonb THEN
  i:=(args->>'target')::int;
  IF i IS NULL OR i<0 OR i>=jsonb_array_length(m) OR NOT academy_arena_online.adj(s,m,i,side) OR (s->'owners'->>i)::int=side THEN RAISE EXCEPTION 'Territorio no disponible'; END IF;
  IF (s->'owners'->>i)::int=1-side THEN
   s:=academy_arena_online.duel(s,m,i,side,t);
   RETURN jsonb_set(s,'{duel}',(s->'duel')||jsonb_build_object('phase','await_open','start',null,'deadline',null,'streak',true));
  END IF;
  q:=academy_arena_online.next_question(s,(m->i->>'questions')::int); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
  s:=academy_arena_online.remember_question(s,q);
  RETURN jsonb_set(s,array['attempts',side::text],jsonb_build_object('i',i,'done',0,'need',(m->i->>'questions')::int,'q',q));
 ELSIF action='open_question' AND d->>'phase'='await_open' AND d->'answers'->side='null'::jsonb THEN
  RETURN jsonb_set(s,'{duel}',d||jsonb_build_object('phase','question','start',t,'deadline',least(t+15000,(s->>'turn_deadline')::bigint)));
 ELSIF action='cancel' AND d='null'::jsonb AND a<>'null'::jsonb THEN
  RETURN academy_arena_online.async_finish_turn(jsonb_set(s,array['attempts',side::text],'null'),m,side,t);
 ELSIF action='answer' THEN
  choice:=(args->>'choice')::int;
  IF d->>'phase'='question' AND d->'q'->>'token'=args->>'token' AND d->'answers'->side='null'::jsonb AND t<(d->>'deadline')::bigint AND choice>=0 AND choice<jsonb_array_length(d->'q'->'opts') THEN
   RETURN academy_arena_online.async_duel_answer(s,m,side,choice,t);
  ELSIF d='null'::jsonb AND a<>'null'::jsonb AND a->'q'->>'token'=args->>'token' AND choice>=0 AND choice<jsonb_array_length(a->'q'->'opts') THEN
   i:=(a->>'i')::int; ok:=choice=(a->'q'->>'answer')::int; cnt:=(a->>'done')::int+1;
   s:=academy_arena_online.record_answer(s,side,ok,a->'q'->>'category');
   s:=academy_arena_online.record_error(s,side,ok,a->'q',choice);
   IF NOT ok OR cnt>=(a->>'need')::int THEN
    s:=jsonb_set(s,array['attempts',side::text],'null');
    IF ok THEN
     s:=academy_arena_online.capture(s,m,i,side);
     s:=jsonb_set(s,array['messages',side::text],to_jsonb('¡Conquistaste '||(m->i->>'name')||'! Respuesta correcta: conservas el turno.'));
    ELSE s:=jsonb_set(s,array['messages',side::text],to_jsonb('Incorrecto: '||(a->'q'->'opts'->>((a->'q'->>'answer')::int)))); END IF;
    RETURN academy_arena_online.async_resolve_action(s,m,side,case when ok then side else 1-side end,t);
   END IF;
   q:=academy_arena_online.next_question(s,(m->i->>'questions')::int,a->'q'->>'id'); IF q IS NULL THEN RAISE EXCEPTION 'Banco incompleto'; END IF;
   s:=academy_arena_online.remember_question(s,q);
   RETURN jsonb_set(jsonb_set(s,array['messages',side::text],to_jsonb('¡Correcto! Continúas conquistando.'::text)),array['attempts',side::text],a||jsonb_build_object('done',cnt,'q',q));
  END IF;
 END IF;
 RETURN s;
END $function$
;

