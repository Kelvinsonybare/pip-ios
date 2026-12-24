# Pip

A companion-led habit app for iOS that makes it easier to start, continue and start again.

**Status:** the foundation, plus the main screens: welcome, choosing habits, today, and filling one up.
Accounts, syncing, creating your own habits and reminders are not built yet.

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

## Pip

Pip's fur is a set of still renders, made with Blender by `design/render_pip.py`: body, eyelids and one arm.
`PipView` stacks and moves them and draws the face on top, so there are no video files and any pose can
flow into any other. To change Pip's looks, edit the script and then:

```bash
pip install bpy pillow numpy
python design/render_pip.py renders --samples 30 --density 1.5
python design/make_assets.py renders Pip/Resources/Assets.xcassets
```

The measurements in `PipArt` must match the script. The typeface is Google Sans, under the SIL Open Font
License in `Pip/Resources/Fonts`.

## How it fits together

```text
View → HabitRepository → SwiftData: the change + a queued operation, in one save
                       → AppEventBus → PipCompanion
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
| `Pip/Features` | Screens |
| `Pip/Companion` | Pip: reactions, lines and drawing |
| `Pip/Core` | Design tokens, Supabase setup, local storage, event bus |
| `Pip/Data` | Models and repositories |
| `PipTests`, `PipUITests` | App tests. The UI tests also take the screenshots CI attaches to each run |
| `supabase` | Migrations and database tests |

New files under `Pip/` and `PipTests/` join the project automatically.
