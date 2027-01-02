-- SECURITY RULES for the school management app
-- Run the whole file in the Supabase SQL Editor. It is safe to run again.
--
-- After this script:
--   * Visitors who are not signed in cannot read or change classes or roles.
--   * Admins can use every class. Teachers and monitors can only use their own.
--   * Monitors can only change attendance, whatever their browser sends.
--   * Nobody can change roles from the app. Do that in the Supabase dashboard.
--
-- It REPLACES every existing policy on public.classes and public.user_roles,
-- because one old, loose policy would be enough to bypass the new ones.
-- The old policies are saved in app_private.policy_backup first.

begin;

create schema if not exists app_private;
revoke all on schema app_private from public, anon;
grant usage on schema app_private to authenticated;

create table if not exists app_private.policy_backup (
  saved_at timestamptz not null default now(),
  tablename text, policyname text, permissive text, roles text, cmd text, qual text, with_check text
);
revoke all on app_private.policy_backup from public, anon, authenticated;

do $$
declare p record;
begin
  for p in
    select * from pg_policies
    where schemaname = 'public' and tablename in ('classes', 'user_roles')
  loop
    insert into app_private.policy_backup (tablename, policyname, permissive, roles, cmd, qual, with_check)
    values (p.tablename, p.policyname, p.permissive, p.roles::text, p.cmd, p.qual, p.with_check);
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

-- Who is asking? These run with owner rights so they can read user_roles.
create or replace function app_private.my_role() returns text
language sql stable security definer set search_path = '' as $$
  select r.role::text from public.user_roles r where r.user_id = (select auth.uid()) limit 1
$$;
create or replace function app_private.my_class_id() returns text
language sql stable security definer set search_path = '' as $$
  select r.class_id::text from public.user_roles r where r.user_id = (select auth.uid()) limit 1
$$;
revoke all on function app_private.my_role(), app_private.my_class_id() from public, anon;
grant execute on function app_private.my_role(), app_private.my_class_id() to authenticated;

-- ROLES: each person can read only their own row, and nobody can edit it from the app
alter table public.user_roles enable row level security;
revoke all on public.user_roles from public, anon, authenticated;
grant select on public.user_roles to authenticated;
create policy "Read own role" on public.user_roles
  for select to authenticated using (user_id = (select auth.uid()));

-- CLASSES
alter table public.classes enable row level security;
revoke all on public.classes from public, anon, authenticated;
grant select, insert, update on public.classes to authenticated;   -- the app never deletes a class

create policy "Read allowed classes" on public.classes
  for select to authenticated
  using ((select app_private.my_role()) = 'admin'
    or ((select app_private.my_role()) in ('teacher', 'monitor') and id::text = (select app_private.my_class_id())));

create policy "Admins create classes" on public.classes
  for insert to authenticated
  with check ((select app_private.my_role()) = 'admin');

create policy "Update allowed classes" on public.classes
  for update to authenticated
  using ((select app_private.my_role()) = 'admin'
    or ((select app_private.my_role()) in ('teacher', 'monitor') and id::text = (select app_private.my_class_id())))
  with check ((select app_private.my_role()) = 'admin'
    or ((select app_private.my_role()) in ('teacher', 'monitor') and id::text = (select app_private.my_class_id())));

-- Limits inside a class. Work done in the dashboard (no signed-in app user) is not affected.
create or replace function app_private.guard_class_update() returns trigger
language plpgsql security definer set search_path = '' as $$
declare r text;
begin
  if (select auth.uid()) is null then return new; end if;
  r := app_private.my_role();

  if new.data is null or jsonb_typeof(new.data::jsonb) is distinct from 'object'
     or jsonb_typeof(new.data::jsonb -> 'students') is distinct from 'array' then
    raise exception 'Invalid class data';
  end if;

  if r is distinct from 'admin' then
    new.id := old.id;
    new.name := old.name;
  end if;

  if r = 'monitor' then
    -- keep everything as stored, and accept only the attendance part
    if jsonb_typeof(new.data::jsonb -> 'attendance') is distinct from 'object' then
      raise exception 'Invalid attendance data';
    end if;
    new.data := jsonb_set(coalesce(old.data::jsonb, '{}'::jsonb), '{attendance}', new.data::jsonb -> 'attendance');
  end if;
  return new;
end $$;
revoke all on function app_private.guard_class_update() from public, anon, authenticated;

drop trigger if exists guard_class_update on public.classes;
create trigger guard_class_update before update on public.classes
  for each row execute function app_private.guard_class_update();

commit;

notify pgrst, 'reload schema';
