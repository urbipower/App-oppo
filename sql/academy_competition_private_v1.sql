
-- Private competitor reference. Only an explicitly provisioned verified account may read it.
create schema academy_competition_private;
revoke all on schema academy_competition_private from public,anon,authenticated;
grant usage on schema academy_competition_private to authenticated;
create table academy_competition_private.owner (
 singleton boolean primary key default true check(singleton),
 uid uuid not null unique references auth.users(id) on delete cascade,
 email text not null check(email=lower(btrim(email)))
);
create table academy_competition_private.dossier (
 id text primary key,
 sort_order integer not null unique,
 content jsonb not null check(jsonb_typeof(content)='object'),
 reviewed_on date not null
);
alter table academy_competition_private.owner enable row level security;
alter table academy_competition_private.dossier enable row level security;
revoke all on all tables in schema academy_competition_private from public,anon,authenticated;
create function academy_competition_private.allowed()
returns boolean language sql stable security definer set search_path=pg_catalog as $$
 select auth.uid() is not null and exists (
  select 1 from academy_competition_private.owner o
  join auth.users u on u.id=o.uid
  join public.academy_staff s on s.user_id=o.uid
  where o.uid=auth.uid() and lower(btrim(u.email))=o.email and s.role='master' and s.active
 );
$$;
create function academy_competition_private.read_dossiers()
returns jsonb language plpgsql stable security definer set search_path=pg_catalog as $$
begin
 if not academy_competition_private.allowed() then
  raise exception 'Acceso no autorizado' using errcode='42501';
 end if;
 return coalesce((select jsonb_agg(d.content||jsonb_build_object('reviewed_on',d.reviewed_on) order by d.sort_order)
 from academy_competition_private.dossier d),'[]'::jsonb);
end $$;
revoke execute on all functions in schema academy_competition_private from public,anon,authenticated;
grant execute on function academy_competition_private.allowed() to authenticated;
grant execute on function academy_competition_private.read_dossiers() to authenticated;
create function public.academy_competition_access() returns boolean
language sql stable security invoker set search_path=pg_catalog as $$ select academy_competition_private.allowed(); $$;
create function public.academy_competition_read() returns jsonb
language sql stable security invoker set search_path=pg_catalog as $$ select academy_competition_private.read_dossiers(); $$;
revoke execute on function public.academy_competition_access() from public,anon,authenticated;
revoke execute on function public.academy_competition_read() from public,anon,authenticated;
grant execute on function public.academy_competition_access() to authenticated;
grant execute on function public.academy_competition_read() to authenticated;

-- The production migration provisions the single verified owner and seeds the eight private dossiers directly in Supabase.
-- Do not place the account identifier, email or private dossier data in application source or this repository.
notify pgrst,'reload schema';
