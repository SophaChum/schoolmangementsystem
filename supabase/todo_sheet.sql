-- Adds the to-do sheet columns (date, time, room, teacher, students) to an existing project.
-- Run once in the Supabase SQL Editor. Existing tasks are kept.
alter table public.td_todos add column if not exists details jsonb not null default '{}'::jsonb;
notify pgrst, 'reload schema';
