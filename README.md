# Pip

A companion-led habit app for iOS that makes it easier to start, continue and start again.

**Status:** the main screens (welcome, choosing habits, today, filling one up), starting small, checking in,
coming back after a while, progress, making and changing habits, points, badges and Pip's coats, notifications, settings,
accounts and syncing.
Next: [getting it to testers](docs/testflight.md).

## Run it

You need Xcode 26 and iOS 17 or later.

1. Open `Pip.xcodeproj`.
2. Pick an iPhone simulator and press Run.

It works without a backend: data is stored on the device, and nothing about accounts is shown.

To try accounts without one, add `-pip-new` to the scheme's launch arguments. Any email address works, and the
code is 123456.

## Accounts

1. Create a Supabase project, then `supabase link` and `supabase db push`.
2. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and fill in the URL and **publishable**
   key. The app refuses to open with a secret or service-role key.
3. In the dashboard, under Authentication → Emails, put `supabase/templates/code.html` in both the **Confirm
   signup** and **Magic link** templates, and set up your own SMTP server. Supabase's built-in one only writes to
   members of your team.
4. For Sign in with Apple, choose your team in Xcode (it needs a paid Apple Developer account), then enable Apple
   under Authentication → Sign In / Providers with `com.kelvinsonybare.pip` as the client ID.

5. Before the App Store, Apple also wants its sign-in tokens revoked when an account is deleted. Make a key for Sign in
   with Apple in your developer account, and give it to the function that does this. The key never goes in the app or
   in this repository:

   ```bash
   supabase secrets set APPLE_TEAM_ID=… APPLE_KEY_ID=… APPLE_CLIENT_ID=com.kelvinsonybare.pip APPLE_PRIVATE_KEY="$(cat AuthKey_….p8)"
   ```

   ```bash
   supabase functions deploy revoke-apple
   ```

What people chose to share about their use is in the view `private.usage_by_day`, which only the dashboard can read.
[Backups](docs/backups.md) are worth setting up before real people have accounts.

## Tests

CI runs all of them on every push, and builds the release that would go to TestFlight:

- `PipTests`: rules, storage, Pip's reactions, reminders, and syncing. One test lets two phones do random things with a
  connection that comes and goes, and checks that they end up the same.
- `PipUITests`: walks through the app, waits for a reminder from iOS and taps it, runs Apple's accessibility audit on
  each screen, and checks that nothing moves with animations off.
- `supabase/functions`: `node --test` for the function that talks to Apple, with a stand-in for Apple.
- `supabase/tests`: the schema, and that nobody can read or change what belongs to somebody else.

## Database

With the [Supabase CLI](https://supabase.com/docs/guides/local-development) and Docker:

```bash
supabase start      # local stack, with the migrations applied
supabase test db    # schema and row-level security tests
python3 supabase/tests/api_test.py    # sign in, sync and delete an account through the API
```

If the email has a link instead of a code, run `docker restart supabase_auth_pip`: it started before its template
was available.

`supabase/tests/sync.json` holds the rows that both the API test and the app's tests use, so the two cannot
drift apart.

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
                                     → Reminders → the phone's notifications
                                     → Syncer ⇄ Supabase
```

- **Local first.** Every change is saved on the device before anything else happens.
- **Queue.** `PendingOperation` holds what still has to reach Supabase, in order. An operation is removed only once
  the server has confirmed it, and sending one twice does no harm. `Syncer` sends after every change and retries
  with growing pauses.
- **Taking over changes.** When the app opens it fetches the whole account in one consistent answer
  (`my_habit_data()`) and makes the device match, except for rows with unsent changes. If two phones change the
  same day offline, the one that syncs last wins.
- **One owner.** Habits made before signing in join the account. After that they belong to it: signing out clears
  the device, and nobody else can sign in over them.
- **Events are published only after a successful save**, so Pip never celebrates something that was lost.
- **Notifications are planned ahead on the phone**, up to 60 reminders and three others at a time, and planned again whenever a habit changes or the
  app opens. That way they leave out what is already done and work without a connection. They end by themselves if
  the app isn't opened for a long time.
- **Starting and completing are separate** in the app, on the device and in the database. `StartAction` suggests a
  first step that is smaller than the habit; one that somebody writes themselves is stored in `habit_start_actions`.
  When the two minutes are over the habit is still open, until they say it is done.
- **Points and badges** are worked out twice by the same rules: by the app (`RewardRules`), so that they show at once and
  offline, and by triggers in the database, whose result counts. Undoing takes points back; a badge stays. Points unlock
  Pip's coats and are never spent.
- **Pip has one mood at a time.** A milestone goes before a finished habit, that before a start, and that before a
  greeting. Between reactions each screen has its own posture (`RootView.settle`).
- **A lighter day** keeps the habits that go best in view, and puts the rest one tap away. It never changes a goal.
- **Coming back** means that two or more planned days went by without a visit or anything done. Pip then suggests one
  small thing. Nowhere does the app count what was missed; `History` only knows what was done.
- **Keeping still.** Views read `\.reduceMotion`, which is on with either Reduce Motion or Pip's own setting. Don't read
  the phone's setting directly.
- **Days are `LocalDay`, not `Date`**, so a completion stays on its day when the user changes time zone.

| Folder | Contents |
|---|---|
| `Pip/App` | Entry point and dependency setup |
| `Pip/Features` | Screens |
| `Pip/Companion` | Pip: reactions, lines and drawing |
| `Pip/Core` | Design tokens, Supabase, local storage, reminders, shared usage, event bus |
| `Pip/Data` | Models, repositories and syncing |
| `PipTests`, `PipUITests` | App tests. The UI tests also take the screenshots CI attaches to each run |
| `docs` | Getting a version to testers, and backups |
| `supabase` | Migrations, email template, a function, and database and API tests |

New files under `Pip/` and `PipTests/` join the project automatically.
