-- Syncing also brings the daily check-ins.
create or replace function public.my_habit_data()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'habits', coalesce((select jsonb_agg(h) from public.habits as h), '[]'),
    'completions', coalesce((select jsonb_agg(c) from public.habit_completions as c), '[]'),
    'starts', coalesce((select jsonb_agg(s) from public.habit_starts as s), '[]'),
    'start_actions', coalesce(
      (select jsonb_agg(a) from public.habit_start_actions as a where a.is_default), '[]'),
    'checkins', coalesce((select jsonb_agg(d) from public.daily_checkins as d), '[]')
  );
$$;
