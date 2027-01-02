-- Teaching Desk database and storage setup
-- Run this script in the Supabase SQL Editor for the project used by app.js.

create table if not exists public.td_classes (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  room text not null default '',
  color text not null default '#f67030',
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.td_schedules (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  class_id text not null references public.td_classes(id) on delete cascade,
  day smallint not null check (day between 0 and 6),
  start_time text not null,
  end_time text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.td_items (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  type text not null default 'slides',
  class_id text references public.td_classes(id) on delete set null,
  title text not null default '',
  grade text not null default '',
  chapter text not null default '',
  duration text not null default '២ ម៉ោង',
  date text not null default '',
  url text not null default '',
  local_path text not null default '',
  file_name text not null default '',
  file_type text not null default '',
  file_size bigint not null default 0,
  storage_path text not null default '',
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.td_todos (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  class_id text references public.td_classes(id) on delete set null,
  text text not null,
  done boolean not null default false,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.td_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  deleted_defaults jsonb not null default '[]'::jsonb,
  default_edits jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists td_classes_user_id_idx on public.td_classes(user_id);
create index if not exists td_schedules_user_id_idx on public.td_schedules(user_id);
create index if not exists td_schedules_class_id_idx on public.td_schedules(class_id);
create index if not exists td_items_user_id_idx on public.td_items(user_id);
create index if not exists td_items_class_id_idx on public.td_items(class_id);
create index if not exists td_todos_user_id_idx on public.td_todos(user_id);
create index if not exists td_todos_class_id_idx on public.td_todos(class_id);

alter table public.td_classes enable row level security;
alter table public.td_schedules enable row level security;
alter table public.td_items enable row level security;
alter table public.td_todos enable row level security;
alter table public.td_preferences enable row level security;

grant select, insert, update, delete on
  public.td_classes,
  public.td_schedules,
  public.td_items,
  public.td_todos,
  public.td_preferences
to authenticated;

drop policy if exists "Teaching Desk classes owner access" on public.td_classes;
create policy "Teaching Desk classes owner access" on public.td_classes
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Teaching Desk schedules owner access" on public.td_schedules;
create policy "Teaching Desk schedules owner access" on public.td_schedules
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Teaching Desk items owner access" on public.td_items;
create policy "Teaching Desk items owner access" on public.td_items
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Teaching Desk todos owner access" on public.td_todos;
create policy "Teaching Desk todos owner access" on public.td_todos
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Teaching Desk preferences owner access" on public.td_preferences;
create policy "Teaching Desk preferences owner access" on public.td_preferences
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

insert into storage.buckets (id, name, public)
values ('td-files', 'td-files', false)
on conflict (id) do update set public = excluded.public;

drop policy if exists "Teaching Desk files select own folder" on storage.objects;
create policy "Teaching Desk files select own folder" on storage.objects
  for select to authenticated
  using (bucket_id = 'td-files' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Teaching Desk files insert own folder" on storage.objects;
create policy "Teaching Desk files insert own folder" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'td-files' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Teaching Desk files update own folder" on storage.objects;
create policy "Teaching Desk files update own folder" on storage.objects
  for update to authenticated
  using (bucket_id = 'td-files' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'td-files' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "Teaching Desk files delete own folder" on storage.objects;
create policy "Teaching Desk files delete own folder" on storage.objects
  for delete to authenticated
  using (bucket_id = 'td-files' and (storage.foldername(name))[1] = (select auth.uid())::text);
