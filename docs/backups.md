# Backups

What people have on their phones is safe with them: Pip works from a full copy there, and iPhone backups include it. This
is about the server, for the day a table is emptied by mistake.

## Before real people have accounts

- Use a Supabase plan with **daily backups** (the free one has none). For anything more precise than "yesterday", add
  Point-in-Time Recovery. Both are under **Database → Backups**.
- Keep one copy elsewhere, once a week. With the project linked:

```bash
supabase db dump --data-only -f pip-data.sql
```

That file holds email addresses' habits: keep it encrypted, and delete copies older than a month, so that a deleted
account is really gone. Say so in [PRIVACY.md](../PRIVACY.md) once you do this.

## Try it once

A backup nobody has restored is a guess. In a **new, empty** project, never the real one:

1. `supabase link` to it, then `supabase db push` for the tables.
2. Restore `pip-data.sql` with `psql`, using the connection string from **Connect** in the dashboard.
3. Point `Config/Secrets.xcconfig` at it and sign in. Habits, points and badges should be there.

## If it happens

1. In the dashboard, restore to before the mistake. The project is offline meanwhile; Pip keeps working and waits.
2. Phones then compare: whatever they had not sent yet is sent. Changes that had been sent after the backup are lost, on
   the phones too, as they follow the server. A more recent backup is what makes this small.
