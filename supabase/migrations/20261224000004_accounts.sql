-- What the app needs for accounts and syncing, beyond plain reads and writes.

-- Everything the app keeps on the device, in one consistent answer. Fetching the
-- tables one by one, and in pages, could miss a row, and the app removes what it
-- no longer finds here. Runs as the caller, so RLS decides what is included.
create function public.my_habit_data()
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  select jsonb_build_object(
    'habits', coalesce((select jsonb_agg(h) from public.habits as h), '[]'),
    'completions', coalesce((select jsonb_agg(c) from public.habit_completions as c), '[]'),
    'starts', coalesce((select jsonb_agg(s) from public.habit_starts as s), '[]')
  );
$$;

-- Deletes the caller, and only the caller. Every table refers to auth.users with
-- `on delete cascade`, so all of their data goes in the same transaction.
create function public.delete_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.my_habit_data(), public.delete_account() from public, anon;
grant execute on function public.my_habit_data(), public.delete_account() to authenticated;
