# Getting Pip to testers

TestFlight is Apple's app for trying apps before they are in the App Store. Every push already builds the version
that goes there (the `release` check); what is left needs your own Apple account.

The first beta can go out **without accounts**: Pip then keeps everything on the phone, and says nothing about signing
in. To have them too, first follow "Accounts" in the [README](../README.md).

## Once

1. Join the [Apple Developer Program](https://developer.apple.com/programs/enroll/). It is paid, yearly, and approval
   can take a few days.
2. In Xcode, open **Xcode → Settings → Accounts** and add your Apple Account.
3. Open `Pip.xcodeproj`, click the blue **Pip** at the top of the left column, choose the **Pip** target, then
   **Signing & Capabilities**, and pick your **Team**. If Xcode says the identifier is taken, change
   `com.kelvinsonybare.pip` to one of your own.
4. In [App Store Connect](https://appstoreconnect.apple.com), choose **Apps → + → New App**: iOS, a name (App Store names
   are unique, so "Pip" alone is probably taken), your language, the identifier from step 3, and any SKU, such as `pip`.

## Every version

1. In Xcode, under **General**, raise **Build** by one. Apple refuses a number it has seen before.
2. At the top, choose **Any iOS Device (arm64)** instead of a simulator.
3. Choose **Product → Archive**. When it is done, a window opens.
4. Choose **Distribute App → App Store Connect → Upload** (or **TestFlight Internal Only**).
5. Wait for Apple's email that the build has been processed. It then appears under **TestFlight** in App Store Connect.

## Testers

- **Internal** testers are people on your App Store Connect team. They can start right away. Begin with yourself.
- **External** testers can be anybody, by email or a public link. Apple reviews the first build before they can start,
  and asks for the texts below.

**Beta description**

> Pip is a small blue friend who makes it easier to begin. Pick a habit, and Pip suggests a first step so tiny it is
> hard to say no to. On hard days there is less to do, and after time away there is nothing to catch up on.

**What to test**

> 1. Pick a habit or two, and do one tiny first step.
> 2. Make a habit of your own, with a reminder a few minutes from now. Does it arrive?
> 3. Tap "How's today?" and choose what fits. Does the day feel lighter?
> 4. Stay away for a few days, then come back. How does Pip's welcome feel?
> 5. Turn on larger text, dark mode or VoiceOver if you use them.
>
> To tell us something, take a screenshot in Pip and choose "Share Beta Feedback". Is anything Pip says unkind,
> confusing or annoying? We want to know that most of all.

**Privacy policy URL:** `https://github.com/Kelvinsonybare/pip-ios/blob/main/PRIVACY.md`. Read it first: it speaks for
you. **Contact details** are yours to fill in; Apple needs them, testers see only the feedback email.

**App Privacy** (needed for the App Store, not for TestFlight). Without accounts, "Data Not Collected". With them: email
address, name, user ID and other user content; all linked to the person, for app functionality, none for tracking. And
product interaction, for analytics, not linked: only people who turn on "Help Pip get better" share it.

## Try these on a real iPhone first

The automatic tests run in a simulator, which can't tell you everything:

- A reminder arrives with the phone locked, and tapping it opens the right habit.
- Pip moves smoothly, and the phone doesn't get warm.
- VoiceOver: switch it on and add a glass of water with your eyes closed.
- Aeroplane mode: do something, close Pip, open it again. It is still there.
- With accounts: sign in on two phones, then change something on each.

## When something goes wrong

Apple collects crashes from testers, and later from everybody who shares them. In Xcode, open **Window → Organizer →
Crashes**, pick Pip, and it shows the line of code. Feedback with screenshots is in App Store Connect, under
**TestFlight → Feedback**. Pip has no crash reporter of its own, so nothing more has to be explained in the privacy text.

## Before the App Store

- Put Apple's private key on the server, so that sign-in tokens are revoked when an account is deleted (see the README).
  Apple asks for this once Sign in with Apple is used.
- Decide on [backups](backups.md).
- Screenshots for the store, an age rating, and a support page.
