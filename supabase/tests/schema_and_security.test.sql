-- Run with `supabase test db`.
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;

select plan(83);

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000000', 'a@example.com', '{"full_name": "Ada"}'),
  ('bbbbbbbb-0000-0000-0000-000000000000', 'b@example.com',
   jsonb_build_object('full_name', repeat('x', 200)));

-- Sign-up
select is((select display_name from profiles where id::text like 'aaaa%'), 'Ada',
  'sign-up creates a profile');
select is((select char_length(display_name) from profiles where id::text like 'bbbb%'), 80,
  'an over-long name is truncated, not rejected');
select is((select count(*)::int from notification_preferences where not push_enabled), 2,
  'notifications start switched off');
select is((select count(*)::int from user_rewards), 2, 'sign-up creates a rewards row');

select is(
  (select count(*)::int from pg_class c
   where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and not c.relrowsecurity),
  0, 'every public table has RLS enabled');
select is(
  (select count(*)::int from information_schema.role_table_grants
   where table_schema = 'public' and grantee = 'anon'),
  0, 'signed-out users have no table access');

-- User A
set local role authenticated;
set local request.jwt.claims = '{"sub": "aaaaaaaa-0000-0000-0000-000000000000", "role": "authenticated"}';

select lives_ok($$
  insert into habits (id, name, category, icon, frequency_type, start_date)
  values ('a1000000-0000-0000-0000-000000000000', 'Read', 'Learning', '📚', 'daily', '2026-01-01')
$$, 'a habit can be created without sending user_id');
select is((select user_id::text from habits), 'aaaaaaaa-0000-0000-0000-000000000000',
  'and it belongs to the caller');

-- Frequencies
prepare add_habit(text, jsonb) as
  insert into habits (name, category, icon, frequency_type, frequency_config, start_date)
  values ('F', 'Fitness', '🏃', $1, $2, '2026-01-01');
select lives_ok($$execute add_habit('weekdays', '{"weekdays": [1, 3, 5]}')$$, 'selected weekdays');
select lives_ok($$execute add_habit('weekly_target', '{"times_per_week": 3}')$$, 'weekly target');
select throws_ok($$execute add_habit('weekdays', '{"weekdays": []}')$$, '23514', null, 'no weekdays');
select throws_ok($$execute add_habit('weekdays', '{"weekdays": [0]}')$$, '23514', null, 'weekday out of range');
select throws_ok($$execute add_habit('weekdays', '{"weekdays": [1, 1]}')$$, '23514', null, 'repeated weekday');
select throws_ok($$execute add_habit('weekdays', '{}')$$, '23514', null, 'weekdays missing');
select throws_ok($$execute add_habit('weekly_target', '{}')$$, '23514', null, 'target missing');
select throws_ok($$execute add_habit('weekly_target', '{"times_per_week": 8}')$$, '23514', null, 'target too high');
select throws_ok($$execute add_habit('hourly', '{}')$$, '23514', null, 'unknown frequency');

-- Amounts
select lives_ok($$insert into habits (name, category, icon, frequency_type, start_date, tracking_type, target_value, unit)
  values ('Water', 'Health & Wellness', '💧', 'daily', '2026-01-01', 'quantity', 6, 'Glasses')$$, 'an amount to reach');
select throws_ok($$insert into habits (name, category, icon, frequency_type, start_date, tracking_type, unit)
  values ('Water', 'Health & Wellness', '💧', 'daily', '2026-01-01', 'quantity', 'Glasses')$$, '23514', null, 'amount without a target');
select throws_ok($$insert into habits (name, category, icon, frequency_type, start_date, tracking_type, target_value)
  values ('Water', 'Health & Wellness', '💧', 'daily', '2026-01-01', 'quantity', 6)$$, '23514', null, 'amount without a unit');

-- Starting is not completing
insert into habit_starts (habit_id, start_type, completed_start_action)
  values ('a1000000-0000-0000-0000-000000000000', 'two_minute', true);
select is((select count(*)::int from habit_completions), 0,
  'finishing a starting action does not complete the habit');

select lives_ok($$
  insert into habit_completions (habit_id, scheduled_date)
  values ('a1000000-0000-0000-0000-000000000000', '2026-01-02')
$$, 'a habit can be completed');
select throws_ok($$
  insert into habit_completions (habit_id, scheduled_date)
  values ('a1000000-0000-0000-0000-000000000000', '2026-01-02')
$$, '23505', null, 'but only once per occurrence');

insert into pip_interaction_history (event_type, related_habit_id)
  values ('comeback', 'a1000000-0000-0000-0000-000000000000');

-- Rewards and built-in data are read-only
select throws_ok('update user_rewards set points_balance = 9999', '42501', null, 'cannot edit points');
select throws_ok($$insert into reward_events (user_id, event_type, points)
  values (auth.uid(), 'cheat', 9999)$$, '42501', null, 'cannot award points');
select throws_ok($$insert into user_achievements (user_id, achievement_id)
  values (auth.uid(), gen_random_uuid())$$, '42501', null, 'cannot unlock achievements');
select is((select count(*)::int from habit_categories), 8, 'built-in categories are visible');
select throws_ok($$insert into habit_categories (name, icon, is_default)
  values ('Fake', 'x', true)$$, '42501', null, 'cannot add built-in categories');
select is_empty($$update habit_categories set name = 'Hacked' returning 1$$,
  'cannot edit built-in categories');

-- Check-ins
insert into daily_checkins (checkin_date, energy_selection) values ('2026-01-02', 'overwhelmed');
select lives_ok($$insert into daily_checkins (checkin_date, energy_selection) values ('2026-01-02', 'ready')
  on conflict (user_id, checkin_date) do update set energy_selection = excluded.energy_selection$$,
  'a check-in can be changed');
select throws_ok($$insert into daily_checkins (checkin_date, energy_selection) values ('2026-01-03', 'lazy')$$,
  '23514', null, 'but only to something kind');

-- The first step of somebody's own
select lives_ok($$insert into habit_start_actions (habit_id, title, is_default)
  values ('a1000000-0000-0000-0000-000000000000', 'Open the book', true)$$, 'a habit can have its own first step');
insert into habit_start_actions (habit_id, title)
  values ('a1000000-0000-0000-0000-000000000000', 'Read one line');
select throws_ok($$insert into habit_start_actions (habit_id, title, is_default)
  values ('a1000000-0000-0000-0000-000000000000', 'Read one word', true)$$, '23505', null, 'but only one to begin with');

-- Syncing
prepare send_completion(numeric) as
  insert into habit_completions (id, habit_id, scheduled_date, value)
  values ('c1000000-0000-0000-0000-000000000000', 'a1000000-0000-0000-0000-000000000000', '2026-01-04', $1)
  on conflict (id) do update set value = excluded.value;
execute send_completion(1);
select lives_ok('execute send_completion(3)', 'the same row can be sent twice');
select results_eq($$
  select key, jsonb_array_length(value) from jsonb_each(my_habit_data()) order by key
$$, $$values ('checkins', 1), ('completions', 2), ('habits', 4), ('profiles', 1), ('rewards', 4), ('start_actions', 1), ('starts', 1)$$, 'everything arrives in one answer');
select is(
  (select c ->> 'value' from jsonb_array_elements(my_habit_data() -> 'completions') as c
   where c ->> 'scheduled_date' = '2026-01-04'), '3', 'with the latest value');

-- Rewards: two completions, a first step and the first badge, all from above
select results_eq('select points_balance, total_points_earned from user_rewards', 'values (45, 45)',
  'points add up by themselves');
execute send_completion(3);
select is((select points_balance from user_rewards), 45, 'sending something twice earns nothing');
delete from habit_completions where scheduled_date = '2026-01-04';
select is((select points_balance from user_rewards), 35, 'undoing takes the points back');
insert into habit_starts (habit_id, start_type, completed_start_action)
  values ('a1000000-0000-0000-0000-000000000000', 'two_minute', true);
select is((select points_balance from user_rewards), 35, 'starting over and over earns nothing more');
insert into habit_completions (habit_id, scheduled_date, value) select id, '2026-01-05', 5 from habits where unit is not null;
select is((select points_balance from user_rewards), 35, 'five of six glasses is not all of them');
update habit_completions set value = 6 where value = 5;
select is((select points_balance from user_rewards), 45, 'but six are');
delete from habit_completions where value = 6;
insert into habit_completions (habit_id, scheduled_date)
  select 'a1000000-0000-0000-0000-000000000000', '2026-01-05'::date + n from generate_series(0, 4) as n;
select results_eq('select key from user_achievements join achievements a on a.id = achievement_id order by key',
  array['consistency_club', 'first_step', 'getting_started'], 'most days of a week make a week');
insert into habit_completions (habit_id, scheduled_date)
  select 'a1000000-0000-0000-0000-000000000000', '2025-01-01'::date + n from generate_series(0, 3) as n;
select is((select count(*)::int from user_achievements), 4, 'ten small things are a lot');
select is((select points_balance from user_rewards), 5 + 100 + 100, 'and badges are worth something');
insert into habits (id, name, category, icon, frequency_type, start_date, color)
  values ('a4000000-0000-0000-0000-000000000000', 'Gone', 'Fitness', '🏃', 'daily', '2026-01-01', 'peach');
insert into habit_completions (habit_id, scheduled_date) values ('a4000000-0000-0000-0000-000000000000', '2026-02-01');
delete from habits where id = 'a4000000-0000-0000-0000-000000000000';
select is((select points_balance from user_rewards), 215, 'deleting a habit does not undo what was done');
insert into habits (name, category, icon, frequency_type, start_date)
  select 'Many ' || n, 'Fitness', '🏃', 'daily', '2026-01-01' from generate_series(1, 12) as n;
insert into habit_completions (habit_id, scheduled_date) select id, '2026-03-01' from habits where name like 'Many%';
select is((select points_balance from user_rewards), 315, 'ten a day is the most');
insert into habit_completions (habit_id, scheduled_date)
  values ('a1000000-0000-0000-0000-000000000000', current_date + 9);
select is((select points_balance from user_rewards), 315, 'tomorrow has not happened yet');
delete from habits where name like 'Many%';
select throws_ok($$update habits set color = 'red'$$, '23514', null, 'only colours that Pip has');
select lives_ok($$update profiles set display_name = 'Ada L.', coat = 'mint'$$, 'a name and a coat can be chosen');

insert into habit_categories (user_id, name, icon) values (auth.uid(), 'Garden', '🌱');
select is((select count(distinct t)::int from (
  select 'habits' as t from habits where user_id = auth.uid()
  union all select 'habit_completions' as t from habit_completions where user_id = auth.uid()
  union all select 'habit_starts' as t from habit_starts where user_id = auth.uid()
  union all select 'habit_start_actions' as t from habit_start_actions where user_id = auth.uid()
  union all select 'habit_categories' as t from habit_categories where user_id = auth.uid()
  union all select 'daily_checkins' as t from daily_checkins where user_id = auth.uid()
  union all select 'notification_preferences' as t from notification_preferences where user_id = auth.uid()
  union all select 'pip_interaction_history' as t from pip_interaction_history where user_id = auth.uid()
  union all select 'user_achievements' as t from user_achievements where user_id = auth.uid()
  union all select 'reward_events' as t from reward_events where user_id = auth.uid()
  union all select 'user_rewards' as t from user_rewards where user_id = auth.uid()) as mine), 11, 'user A has something in every table of their own');

-- User B sees and changes nothing of A's
set local request.jwt.claims = '{"sub": "bbbbbbbb-0000-0000-0000-000000000000", "role": "authenticated"}';

select is_empty('select 1 from habits', 'cannot read another user''s habits');
select is_empty('select 1 from habit_completions', 'nor completions');
select is_empty('select 1 from habit_starts', 'nor starts');
select is((select count(*)::int from profiles), 1, 'sees only their own profile');
select is_empty($$update habits set name = 'Hacked' returning 1$$, 'cannot edit them');
select is_empty('delete from habits returning 1', 'cannot delete them');
select throws_ok($$
  insert into habits (user_id, name, category, icon, frequency_type, start_date)
  values ('aaaaaaaa-0000-0000-0000-000000000000', 'X', 'Fitness', 'x', 'daily', '2026-01-01')
$$, '42501', null, 'cannot create a habit for someone else');
select throws_ok($$
  insert into habit_completions (habit_id, scheduled_date)
  values ('a1000000-0000-0000-0000-000000000000', '2026-01-03')
$$, '23503', null, 'cannot attach a completion to someone else''s habit');

select is(my_habit_data() - 'profiles', '{"habits": [], "completions": [], "starts": [], "start_actions": [], "checkins": [], "rewards": []}'::jsonb,
  'and gets none of it when syncing');

select is_empty($$
  select 'habits' as t from habits where user_id is distinct from auth.uid()
  union all select 'habit_completions' as t from habit_completions where user_id is distinct from auth.uid()
  union all select 'habit_starts' as t from habit_starts where user_id is distinct from auth.uid()
  union all select 'habit_start_actions' as t from habit_start_actions where user_id is distinct from auth.uid()
  union all select 'habit_categories' as t from habit_categories where user_id is distinct from auth.uid() and not is_default
  union all select 'daily_checkins' as t from daily_checkins where user_id is distinct from auth.uid()
  union all select 'notification_preferences' as t from notification_preferences where user_id is distinct from auth.uid()
  union all select 'pip_interaction_history' as t from pip_interaction_history where user_id is distinct from auth.uid()
  union all select 'user_achievements' as t from user_achievements where user_id is distinct from auth.uid()
  union all select 'reward_events' as t from reward_events where user_id is distinct from auth.uid()
  union all select 'user_rewards' as t from user_rewards where user_id is distinct from auth.uid()
$$, 'nothing in any table is visible to someone else');
select is_empty('update habit_completions set value = 9 returning 1', 'cannot change completions');
select is_empty('delete from habit_starts returning 1', 'nor delete starts');
select is_empty($$update habit_start_actions set title = 'Hacked' returning 1$$, 'nor change first steps');
select is_empty($$update daily_checkins set energy_selection = 'ready' returning 1$$, 'nor check-ins');
select is_empty($$update habit_categories set name = 'Hacked' returning 1$$, 'nor categories');
select throws_ok($$insert into daily_checkins (user_id, checkin_date, energy_selection)
  values ('aaaaaaaa-0000-0000-0000-000000000000', '2026-01-09', 'ready')$$, '42501', null,
  'cannot check in for someone else');
select throws_ok($$insert into habit_starts (habit_id, start_type)
  values ('a1000000-0000-0000-0000-000000000000', 'full')$$, '23503', null, 'cannot start their habit');
select throws_ok($$insert into habit_start_actions (habit_id, title)
  values ('a1000000-0000-0000-0000-000000000000', 'Hacked')$$, '23503', null, 'nor give it a first step');
select throws_ok($$insert into habits (id, name, category, icon, frequency_type, start_date)
  values ('a1000000-0000-0000-0000-000000000000', 'Hacked', 'Fitness', 'x', 'daily', '2026-01-01')
  on conflict (id) do update set name = excluded.name$$, '42501', null, 'cannot take over a habit by its id');

-- Deleting an account
select delete_account();
reset role;
select is((select string_agg(left(id::text, 4), ',') from auth.users), 'aaaa',
  'an account can delete itself, and only itself');
set local role anon;
set local request.jwt.claims = '{"role": "anon"}';
select throws_ok('select delete_account()', '42501', null, 'signed-out users cannot delete accounts');
select throws_ok('select my_habit_data()', '42501', null, 'nor sync');

-- Sharing how the app is used needs no account
prepare log_usage(text, int) as select log_usage(
  '11111111-0000-0000-0000-000000000000', '1.0',
  jsonb_build_array(jsonb_build_object('name', $1, 'day', current_date - $2)));
select lives_ok($$execute log_usage('habit_completed', 0)$$, 'something known can be shared');
select throws_ok($$execute log_usage('Read my diary', 0)$$, '23514', null, 'but nothing else');
execute log_usage('habit_completed', 90);
select throws_ok('select 1 from private.usage_events', '42501', null, 'nobody can read it back');
select throws_ok($$select log_usage(gen_random_uuid(), '1.0', (select jsonb_agg(n) from generate_series(1, 201) as n))$$,
  '22023', null, 'or send heaps at once');
reset role;
select is((select count(*)::int from private.usage_events), 1, 'old days are left out');
set local role anon;
select forget_usage('11111111-0000-0000-0000-000000000000');
reset role;
select is((select count(*)::int from private.usage_events), 0, 'and it can be forgotten');
set local role authenticated;
select throws_ok('select delete_account()', '42501', 'not signed in', 'nobody is not somebody');

-- Deletion
reset role;
delete from habits where id = 'a1000000-0000-0000-0000-000000000000';
select is((select count(*)::int from habit_completions) + (select count(*)::int from habit_starts), 0,
  'deleting a habit deletes its history');
select is((select count(*)::int from pip_interaction_history
  where user_id::text like 'aaaa%' and related_habit_id is null), 1,
  'but keeps the interaction, unlinked');

delete from auth.users where id = 'aaaaaaaa-0000-0000-0000-000000000000';
select is(
  (select count(*)::int from habits) + (select count(*)::int from pip_interaction_history)
  + (select count(*)::int from profiles where id::text like 'aaaa%'),
  0, 'deleting an account deletes its data');

select * from finish();
rollback;
