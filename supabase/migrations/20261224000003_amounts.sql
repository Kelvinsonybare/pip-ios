-- Amounts such as "2 of 6 glasses".
--
-- `value` holds how much was done on a day, so a row in habit_completions means
-- "something was done"; the day is complete once value reaches the habit's
-- target_value. Simple habits have no target and any row completes them.

alter table public.habits
  add column unit text check (char_length(btrim(unit)) between 1 and 24),
  add constraint habits_amount_complete check (
    tracking_type = 'simple' or (target_value is not null and unit is not null)
  );
