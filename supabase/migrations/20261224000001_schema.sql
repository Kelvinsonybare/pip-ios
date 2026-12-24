-- Pip core schema (PRD section 10).
--
-- Every table that points at a habit does so through (habit_id, user_id), not
-- habit_id alone. RLS only checks the row being written, so without this a user
-- could attach their own rows to somebody else's habit.

-- Helpers live outside `public` so the API does not expose them.
create schema if not exists private;

create function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- daily          {}
-- weekdays       {"weekdays": [1, 3, 5]}   ISO numbering, Monday = 1
-- weekly_target  {"times_per_week": 3}
create function private.is_valid_frequency(kind text, config jsonb)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  days jsonb;
begin
  if kind = 'daily' then
    return config = '{}'::jsonb;
  elsif kind = 'weekdays' then
    days := config -> 'weekdays';
    if days is null or jsonb_typeof(days) <> 'array' then
      return false;
    end if;
    return jsonb_array_length(days) between 1 and 7
      and days <@ '[1, 2, 3, 4, 5, 6, 7]'::jsonb
      and jsonb_array_length(days) =
        (select count(distinct d) from jsonb_array_elements(days) as d);
  elsif kind = 'weekly_target' then
    return coalesce(
      config -> 'times_per_week' <@ '[1, 2, 3, 4, 5, 6, 7]'::jsonb
        and jsonb_typeof(config -> 'times_per_week') = 'number',
      false
    );
  end if;
  return false;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  avatar_url text,
  timezone text not null default 'UTC' check (char_length(timezone) between 1 and 64),
  onboarding_completed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.habit_categories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  icon text not null,
  is_default boolean not null default false,
  -- Built-in categories belong to nobody; custom ones always have an owner.
  check (is_default = (user_id is null)),
  unique nulls not distinct (user_id, name)
);

create table public.habits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  description text check (char_length(description) <= 500),
  category text not null check (char_length(btrim(category)) between 1 and 40),
  icon text not null check (char_length(icon) between 1 and 64),
  frequency_type text not null,
  frequency_config jsonb not null default '{}'::jsonb,
  tracking_type text not null default 'simple'
    check (tracking_type in ('simple', 'quantity', 'duration')),
  target_value numeric check (target_value > 0),
  reminder_time time,
  start_date date not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint habits_frequency_valid
    check (private.is_valid_frequency(frequency_type, frequency_config)),
  unique (id, user_id)
);
create index habits_user_id_idx on public.habits (user_id);

create table public.habit_completions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  habit_id uuid not null,
  scheduled_date date not null,
  completed_at timestamptz not null default now(),
  value numeric check (value >= 0),
  notes text check (char_length(notes) <= 2000),
  created_at timestamptz not null default now(),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade,
  -- One completion per occurrence. Also what makes a retried sync harmless.
  unique (habit_id, scheduled_date)
);
create index habit_completions_user_date_idx
  on public.habit_completions (user_id, scheduled_date);

-- Starting is recorded separately and never implies a completion.
create table public.habit_starts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  habit_id uuid not null,
  started_at timestamptz not null default now(),
  start_type text not null check (start_type in ('two_minute', 'full')),
  duration_seconds integer check (duration_seconds >= 0),
  completed_start_action boolean not null default false,
  created_at timestamptz not null default now(),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade
);
create index habit_starts_user_started_idx on public.habit_starts (user_id, started_at);
create index habit_starts_habit_idx on public.habit_starts (habit_id);

create table public.habit_start_actions (
  id uuid primary key default gen_random_uuid(),
  habit_id uuid not null,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  estimated_duration integer check (estimated_duration > 0), -- seconds
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  foreign key (habit_id, user_id) references public.habits (id, user_id) on delete cascade
);
create index habit_start_actions_user_idx on public.habit_start_actions (user_id);
create index habit_start_actions_habit_idx on public.habit_start_actions (habit_id);
create unique index habit_start_actions_one_default
  on public.habit_start_actions (habit_id) where is_default;

create table public.daily_checkins (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  checkin_date date not null,
  energy_selection text not null
    check (energy_selection in ('ready', 'slow', 'overwhelmed', 'low_motivation')),
  created_at timestamptz not null default now(),
  unique (user_id, checkin_date)
);

create table public.notification_preferences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique default auth.uid() references auth.users (id) on delete cascade,
  push_enabled boolean not null default false,
  daily_summary_enabled boolean not null default false,
  reminder_preferences jsonb not null default '{}'::jsonb
    check (jsonb_typeof(reminder_preferences) = 'object'),
  updated_at timestamptz not null default now()
);

create table public.pip_interaction_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  event_type text not null check (char_length(event_type) between 1 and 64),
  related_habit_id uuid,
  interaction_date timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object'),
  foreign key (related_habit_id, user_id) references public.habits (id, user_id)
    on delete set null (related_habit_id)
);
create index pip_interaction_history_user_date_idx
  on public.pip_interaction_history (user_id, interaction_date);
create index pip_interaction_history_habit_idx
  on public.pip_interaction_history (related_habit_id);

-- Rewards arrive in Phase 2. The app can only ever read these tables.
create table public.achievements (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text not null,
  icon text not null,
  points_reward integer not null default 0 check (points_reward >= 0),
  criteria jsonb not null default '{}'::jsonb
);

create table public.user_achievements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  achievement_id uuid not null references public.achievements (id) on delete cascade,
  unlocked_at timestamptz not null default now(),
  unique (user_id, achievement_id)
);
create index user_achievements_achievement_idx on public.user_achievements (achievement_id);

create table public.user_rewards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users (id) on delete cascade,
  points_balance integer not null default 0 check (points_balance >= 0),
  total_points_earned integer not null default 0 check (total_points_earned >= 0),
  updated_at timestamptz not null default now()
);

create table public.reward_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  event_type text not null,
  points integer not null,
  reference_id uuid,
  created_at timestamptz not null default now(),
  -- The same thing cannot be rewarded twice.
  unique (user_id, event_type, reference_id)
);

create trigger set_updated_at before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.habits
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.notification_preferences
  for each row execute function private.set_updated_at();
create trigger set_updated_at before update on public.user_rewards
  for each row execute function private.set_updated_at();

-- Give each new account the rows the app expects to exist.
create function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Truncated, because an over-long name must not make sign-up fail.
  insert into public.profiles (id, display_name)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name',
                  new.raw_user_meta_data ->> 'name', ''), 80)
  );
  insert into public.notification_preferences (user_id) values (new.id);
  insert into public.user_rewards (user_id) values (new.id);
  return new;
end;
$$;
revoke all on function private.handle_new_user() from public;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

insert into public.habit_categories (name, icon, is_default) values
  ('Health & Wellness', '💧', true),
  ('Fitness', '🏃', true),
  ('Learning', '📚', true),
  ('Productivity', '✅', true),
  ('Personal Growth', '🌱', true),
  ('Mindfulness', '🧘', true),
  ('Lifestyle', '🏡', true),
  ('Finance', '💰', true);
