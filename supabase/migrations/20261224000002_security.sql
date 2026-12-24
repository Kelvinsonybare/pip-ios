-- Two layers: grants decide which operations and columns the app may touch at
-- all, RLS decides which rows. Signed-out users (`anon`) get nothing.

revoke all on all tables in schema public from anon, authenticated;

grant usage on schema private to authenticated;
grant execute on function private.is_valid_frequency(text, jsonb) to authenticated;

grant select on
  public.profiles, public.habit_categories, public.habits, public.habit_completions,
  public.habit_starts, public.habit_start_actions, public.daily_checkins,
  public.notification_preferences, public.pip_interaction_history,
  public.achievements, public.user_achievements, public.user_rewards, public.reward_events
to authenticated;

grant update (display_name, avatar_url, timezone, onboarding_completed)
  on public.profiles to authenticated;
grant update (push_enabled, daily_summary_enabled, reminder_preferences)
  on public.notification_preferences to authenticated;
grant insert, update, delete on
  public.habit_categories, public.habits, public.habit_completions,
  public.habit_starts, public.habit_start_actions, public.daily_checkins
to authenticated;
grant insert on public.pip_interaction_history to authenticated;

alter table public.profiles enable row level security;
alter table public.habit_categories enable row level security;
alter table public.habits enable row level security;
alter table public.habit_completions enable row level security;
alter table public.habit_starts enable row level security;
alter table public.habit_start_actions enable row level security;
alter table public.daily_checkins enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.pip_interaction_history enable row level security;
alter table public.achievements enable row level security;
alter table public.user_achievements enable row level security;
alter table public.user_rewards enable row level security;
alter table public.reward_events enable row level security;

-- `(select auth.uid())` is evaluated once per query rather than once per row.

create policy "own profile" on public.profiles for all to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "own habits" on public.habits for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own completions" on public.habit_completions for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own starts" on public.habit_starts for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own start actions" on public.habit_start_actions for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own check-ins" on public.daily_checkins for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own notification preferences" on public.notification_preferences
  for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own interactions" on public.pip_interaction_history for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "read built-in and own categories" on public.habit_categories
  for select to authenticated
  using (user_id is null or user_id = (select auth.uid()));
create policy "add own categories" on public.habit_categories
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "edit own categories" on public.habit_categories
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "delete own categories" on public.habit_categories
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "read achievements" on public.achievements
  for select to authenticated using (true);
create policy "read own achievements" on public.user_achievements
  for select to authenticated using (user_id = (select auth.uid()));
create policy "read own rewards" on public.user_rewards
  for select to authenticated using (user_id = (select auth.uid()));
create policy "read own reward events" on public.reward_events
  for select to authenticated using (user_id = (select auth.uid()));
