-- Run this in the Supabase SQL Editor.
-- It creates a read-only public RPC for the ranking screen without exposing
-- the classes table directly to anonymous users.

create or replace function public.get_public_classes()
returns table(id text, name text, data jsonb)
language sql
stable
security definer
set search_path = ''
as $$
  select
    c.id::text,
    c.name::text,
    jsonb_build_object(
      'meta', jsonb_build_object(
        'className', c.data->'meta'->>'className',
        'grading', c.data->'meta'->'grading'
      ),
      'students', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', s->>'id',
          'name', s->>'name',
          'gender', s->>'gender',
          'dob', s->>'dob'
        ))
        from jsonb_array_elements(coalesce(c.data->'students', '[]'::jsonb)) s
      ), '[]'::jsonb),
      'subjects', coalesce(c.data->'subjects', '[]'::jsonb),
      'tests', coalesce(c.data->'tests', '[]'::jsonb),
      'testScores', coalesce(c.data->'testScores', '{}'::jsonb)
    )
  from public.classes c
  order by c.name;
$$;

revoke all on function public.get_public_classes() from public;
grant execute on function public.get_public_classes() to anon, authenticated;

notify pgrst, 'reload schema';
