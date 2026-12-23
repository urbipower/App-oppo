create schema if not exists academy_identity_private;
revoke all on schema academy_identity_private from public, anon, authenticated;
create or replace function academy_identity_private.own_identity()
returns jsonb language sql stable security definer set search_path = pg_catalog as $$
select jsonb_build_object(
'name',coalesce(nullif(btrim(p.name),''),nullif(btrim(a.name),''),nullif(btrim(a.nombre),''),nullif(btrim(u.raw_user_meta_data->>'full_name'),'')),
'store',coalesce(nullif(btrim(p.store),''),nullif(btrim(a.store),''),nullif(btrim(a.tienda),''),nullif(btrim(u.raw_user_meta_data->>'store'),'')),
'chain',p.chain,'region',p.region,'promoter_type',p.promoter_type)
from auth.users u left join public.academy_profiles p on p.user_id=u.id left join public.asesores a on a.id=u.id where u.id=auth.uid()
$$;
revoke all on function academy_identity_private.own_identity() from public, anon, authenticated;
grant usage on schema academy_identity_private to authenticated;
grant execute on function academy_identity_private.own_identity() to authenticated;
create or replace function public.academy_personal_identity()
returns jsonb language sql stable security invoker set search_path = pg_catalog as $$
select academy_identity_private.own_identity()
$$;
revoke all on function public.academy_personal_identity() from public, anon, authenticated;
grant execute on function public.academy_personal_identity() to authenticated;
create or replace function academy_identity_private.protect_advisor_identity()
returns trigger language plpgsql security definer set search_path = pg_catalog as $$
declare v_name text; v_store text;
begin
 if auth.uid() is null or auth.uid() is distinct from new.id then return new; end if;
 select nullif(btrim(p.name),''),nullif(btrim(p.store),'') into v_name,v_store from public.academy_profiles p where p.user_id=new.id;
 if tg_op='UPDATE' then
   if v_name is null then v_name:=coalesce(nullif(btrim(old.name),''),old.nombre); end if;
   if v_store is null then v_store:=coalesce(nullif(btrim(old.store),''),old.tienda); end if;
   new.name:=v_name;new.nombre:=v_name;new.store:=v_store;new.tienda:=v_store;
 else
   select coalesce(v_name,nullif(btrim(u.raw_user_meta_data->>'full_name'),'')),coalesce(v_store,nullif(btrim(u.raw_user_meta_data->>'store'),'')) into v_name,v_store from auth.users u where u.id=new.id;
   if v_name is not null then new.name:=v_name;new.nombre:=v_name;end if;
   if v_store is not null then new.store:=v_store;new.tienda:=v_store;end if;
 end if;
 return new;
end $$;
revoke all on function academy_identity_private.protect_advisor_identity() from public, anon, authenticated;
create trigger academy_protect_advisor_identity before insert or update on public.asesores for each row execute function academy_identity_private.protect_advisor_identity();