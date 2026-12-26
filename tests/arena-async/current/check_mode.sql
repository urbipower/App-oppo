CREATE OR REPLACE FUNCTION academy_arena_online.check_mode(s jsonb, m jsonb, nowms bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare mode text:=coalesce(s->>'mode','classic'); a numeric:=academy_arena_online.area(s,m,0); b numeric:=academy_arena_online.area(s,m,1); c0 int; c1 int;
begin
 if s->'winner'<>'null'::jsonb then return s;end if;
 if mode='territory' then
  if a=0 or b=0 then return academy_arena_online.finish_mode(s,case when a>b then 0 when b>a then 1 else -1 end,'elimination');end if;
  if nowms is not null and s->>'ends_at' is not null and nowms>=(s->>'ends_at')::bigint then return academy_arena_online.finish_mode(s,case when a>b then 0 when b>a then 1 else -1 end,'time');end if;
 else
  select ord::int-1 into c0 from jsonb_array_elements(m) with ordinality x(v,ord) where v->>'base'='player';
  select ord::int-1 into c1 from jsonb_array_elements(m) with ordinality x(v,ord) where v->>'base'='ai';
  if (s->'owners'->>c1)::int=0 then return academy_arena_online.finish_mode(s,0,'flag');end if;
  if (s->'owners'->>c0)::int=1 then return academy_arena_online.finish_mode(s,1,'flag');end if;
  if mode='classic' and a>=70 then return academy_arena_online.finish_mode(s,0,'area');end if;
  if mode='classic' and b>=70 then return academy_arena_online.finish_mode(s,1,'area');end if;
 end if;
 return s;
end $function$
;
