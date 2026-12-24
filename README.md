# Pip

A companion-led habit app for iOS that makes it easier to start, continue and start again.

**Status:** Sprint 1, the foundation. There is no habit UI yet; the app opens to a placeholder screen.

## Run it

You need Xcode 26 and iOS 17 or later.

1. Open `Pip.xcodeproj`.
2. Pick an iPhone simulator and press Run.

It works without a backend: data is stored on the device. To use a Supabase project, copy
`Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and fill in the URL and **publishable** key.
The app refuses to open with a secret or service-role key.

## Database

With the [Supabase CLI](https://supabase.com/docs/guides/local-development) and Docker:

```bash
supabase start      # local stack, with the migrations applied
supabase test db    # schema and row-level security tests
```

To apply the migrations to a hosted project, run `supabase link` and then `supabase db push`.

## How it fits together

```text
View → HabitRepository → SwiftData: the change + a queued operation, in one save
                       → AppEventBus → Pip (Sprint 4), analytics, …
```

- **Local first.** Every change is saved on the device before anything else happens.
- **Queue.** `PendingOperation` holds what still has to reach Supabase, in order. The part that sends it
  comes after sign-in exists.
- **Events are published only after a successful save**, so Pip never celebrates something that was lost.
- **Starting and completing are separate** in the app, on the device and in the database.
- **Days are `LocalDay`, not `Date`**, so a completion stays on its day when the user changes time zone.

| Folder | Contents |
|---|---|
| `Pip/App` | Entry point and dependency setup |
| `Pip/Core` | Design tokens, Supabase setup, local storage, event bus |
| `Pip/Data` | Models and repositories |
| `PipTests` | App tests |
| `supabase` | Migrations and database tests |

New files under `Pip/` and `PipTests/` join the project automatically.
