-- Points and badges, a colour for each habit, and what somebody likes to be called.
--
-- The app works rewards out by the same rules, so that they show up at once and
-- without a connection, but what counts is what these triggers write. The app
-- can read the reward tables and never change them.

alter table public.habits
  add column color text check (color in ('water', 'slate', 'violet', 'green', 'peach'));

alter table public.profiles
  add column coat text not null default 'blue' check (coat in ('blue', 'violet', 'mint', 'peach'));
grant update (coat) on public.profiles to authenticated;

alter table public.achievements add column key text not null unique;
insert into public.achievements (id, key, name, description, icon, points_reward) values
  ('f0000000-0000-4000-8000-000000000001', 'first_step', 'First Step', 'Finish a habit for the first time', '👣', 20),
  ('f0000000-0000-4000-8000-000000000002', 'getting_started', 'Getting Started', 'Finish something on three different days', '🌱', 20),
  ('f0000000-0000-4000-8000-000000000003', 'little_by_little', 'Little by Little', 'Finish ten times', '🧱', 30),
  ('f0000000-0000-4000-8000-000000000004', 'consistency_club', 'Consistency Club', 'Do one habit as often as you planned in a week', '🗓️', 30);

alter table public.reward_events
  -- The day it was for, wherever they were. Empty for starts.
  add column day date,
  add constraint reward_events_known check (event_type in ('habit_completed', 'habit_started', 'achievement'));

-- The balance follows the events, and nothing else changes it.
create function private.count_points()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  owner uuid := coalesce(new.user_id, old.user_id);
  change integer := coalesce(new.points, 0) - coalesce(old.points, 0);
begin
  update public.user_rewards
  set points_balance = greatest(points_balance + change, 0),
      total_points_earned = greatest(total_points_earned + change, 0)
  where user_id = owner;
  return null;
end;
$$;
create trigger count_points after insert or delete on public.reward_events
  for each row execute function private.count_points();

-- Once earned, a badge stays.
create function private.award_badges(owner uuid, habit uuid, on_day date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  done integer;
  days integer;
  is_week_done boolean;
begin
  select count(*), count(distinct e.day) into done, days
  from public.reward_events as e where e.user_id = owner and e.event_type = 'habit_completed';

  -- As often as they planned; for a daily habit most days are enough.
  select count(*) >= case h.frequency_type
      when 'daily' then 5
      when 'weekdays' then jsonb_array_length(h.frequency_config -> 'weekdays')
      else (h.frequency_config ->> 'times_per_week')::integer
    end
  into is_week_done
  from public.habits as h
  join public.habit_completions as c on c.habit_id = h.id
  where h.id = habit
    and date_trunc('week', c.scheduled_date) = date_trunc('week', on_day)
    and coalesce(c.value, 1) >= coalesce(h.target_value, 1)
  group by h.id;

  with earned as (
    insert into public.user_achievements (user_id, achievement_id)
    select owner, a.id from public.achievements as a
    where case a.key
      when 'first_step' then done >= 1
      when 'getting_started' then days >= 3
      when 'little_by_little' then done >= 10
      when 'consistency_club' then coalesce(is_week_done, false)
      else false
    end
    on conflict do nothing
    returning achievement_id
  )
  insert into public.reward_events (user_id, event_type, points, reference_id, day)
  select owner, 'achievement', a.points_reward, a.id, on_day
  from earned join public.achievements as a on a.id = earned.achievement_id
  on conflict do nothing;
end;
$$;

-- Ten points for finishing a habit. Undoing takes them back, but deleting a habit
-- later does not: it was done all the same.
create function private.reward_completion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  goal numeric;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.habits where id = old.habit_id) then
      delete from public.reward_events
      where user_id = old.user_id and event_type = 'habit_completed' and reference_id = old.id;
    end if;
    return null;
  end if;

  select coalesce(target_value, 1) into goal from public.habits where id = new.habit_id;
  if coalesce(new.value, 1) < goal then
    delete from public.reward_events
    where user_id = new.user_id and event_type = 'habit_completed' and reference_id = new.id;
    return null;
  end if;

  -- A day somewhere on Earth, and no more in it than somebody could mean.
  if new.scheduled_date > current_date + 1 or (
    select count(*) from public.reward_events
    where user_id = new.user_id and event_type = 'habit_completed' and day = new.scheduled_date
  ) >= 10 then
    return null;
  end if;
  insert into public.reward_events (user_id, event_type, points, reference_id, day)
  values (new.user_id, 'habit_completed', 10, new.id, new.scheduled_date)
  on conflict do nothing;
  perform private.award_badges(new.user_id, new.habit_id, new.scheduled_date);
  return null;
end;
$$;
create trigger reward_completion after insert or update or delete on public.habit_completions
  for each row execute function private.reward_completion();

-- Five points for a first step, once in twelve hours for each habit.
create function private.reward_start()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.completed_start_action and not exists (
    select 1 from public.reward_events as e
    join public.habit_starts as s on s.id = e.reference_id
    where e.user_id = new.user_id and e.event_type = 'habit_started'
      and s.habit_id = new.habit_id and s.id <> new.id
      and abs(extract(epoch from s.started_at - new.started_at)) < 12 * 3600
  ) then
    insert into public.reward_events (user_id, event_type, points, reference_id)
    values (new.user_id, 'habit_started', 5, new.id)
    on conflict do nothing;
  end if;
  return null;
end;
$$;
create trigger reward_start after insert or update on public.habit_starts
  for each row execute function private.reward_start();

revoke all on function
  private.count_points(), private.award_badges(uuid, uuid, date), private.reward_completion(), private.reward_start()
from public;

-- Syncing also brings the profile and the rewards.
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
    'checkins', coalesce((select jsonb_agg(d) from public.daily_checkins as d), '[]'),
    'profiles', coalesce((select jsonb_agg(p) from public.profiles as p), '[]'),
    'rewards', coalesce((
      select jsonb_agg(jsonb_build_object(
        'event_type', e.event_type, 'reference_id', e.reference_id, 'points', e.points, 'day', e.day, 'badge', a.key))
      from public.reward_events as e
      left join public.achievements as a on e.event_type = 'achievement' and a.id = e.reference_id), '[]')
  );
$$;
