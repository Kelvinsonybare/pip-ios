-- How the app is used, from people who chose to share it: which of a fixed list
-- of things happened, and on which day. Never what a habit is called, never who
-- somebody is. `install_id` is a random number that the app makes up when sharing
-- is turned on and throws away when it is turned off.

create table private.usage_events (
  id bigint generated always as identity primary key,
  install_id uuid not null,
  name text not null check (name in (
    'onboarding_started', 'onboarding_completed', 'account_created', 'habit_created', 'habit_updated',
    'habit_deleted', 'habit_started', 'habit_initiated', 'habit_completed', 'habit_completion_undone',
    'habit_rescheduled', 'comeback_prompt_shown', 'comeback_action_selected', 'daily_checkin_completed',
    'pip_interaction_triggered', 'achievement_unlocked', 'progress_screen_viewed', 'reminder_enabled',
    'reminder_opened')),
  day date not null,
  app_version text not null check (char_length(app_version) <= 16)
);
create index usage_events_install_idx on private.usage_events (install_id, day);
alter table private.usage_events enable row level security;

-- `events` is [{"name": "habit_completed", "day": "2026-01-05"}, …]. People without
-- an account can share too, so anybody can call this; it only ever adds rows, and
-- not many.
create function public.log_usage(install uuid, version text, events jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if jsonb_typeof(events) <> 'array' or jsonb_array_length(events) > 200 then
    raise exception 'too many events' using errcode = '22023';
  end if;
  if (select count(*) from private.usage_events where install_id = install and day >= current_date - 1) > 1000 then
    return;
  end if;
  insert into private.usage_events (install_id, name, day, app_version)
  select install, e ->> 'name', (e ->> 'day')::date, version
  from jsonb_array_elements(events) as e
  where (e ->> 'day')::date between current_date - 31 and current_date + 1;
end;
$$;

-- For somebody who stops sharing.
create function public.forget_usage(install uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from private.usage_events where install_id = install;
$$;

revoke all on function public.log_usage(uuid, text, jsonb), public.forget_usage(uuid) from public;
grant execute on function public.log_usage(uuid, text, jsonb), public.forget_usage(uuid) to anon, authenticated;

-- The numbers from PRD section 2, for whoever runs the database. Days, not people.
create view private.usage_by_day as
select day, name, count(*) as times, count(distinct install_id) as installs
from private.usage_events
group by day, name;
