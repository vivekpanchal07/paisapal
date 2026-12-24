# PaisaPal

Android app in Flutter for personal expenses, budgets and splitting bills with friends.
It reads bank SMS on the phone and asks which category each payment belongs to.
Private use by the owner and friends, installed as an APK. Not going on the Play Store.

## Read before you work
- `docs/features.md`: what each part does, and what is out of scope
- `docs/database.md`: local tables, cloud collections, money rules
- `docs/design.md`: colours, type, components, screen notes
- `docs/build-plan.md`: the order of work and the current step
- `design/screens/*.png`: how each screen should look. `design/html/*.html` has exact sizes and spacing.

## Rules that must not be broken
1. **Only the user's share counts against a budget.** Pay 2,400 for four people: Food goes up by 600, and 1,800 is owed back. The one exception is the Accounts section of Budgets, which tracks what left each account, so it uses the full amount.
2. **Money is an integer number of paise.** Never use `double` for money. Format only when displaying, with Indian grouping (₹1,00,000).
3. **SMS stays on the phone.** Never upload, log or send message text, bank account digits or personal transactions. Only expenses the user chooses to split go to Firebase.
4. **Never count money twice.** Transfers between own accounts, credit card bill payments and settlements with friends are not income or spending.
5. **Screens never import Firebase or Drift.** They use repositories. Firebase will later be replaced by our own server.
6. Never commit keystores, passwords or real bank SMS.

## Stack
- Flutter, Android only for now. Keep Android-specific code in `lib/platform/` and `android/` so iPhone can be added later.
- State: Riverpod. Navigation: go_router.
- Local data: Drift (SQLite).
- Shared data and login: Firebase Auth (Google sign-in) and Cloud Firestore. Not needed until step 5.
- Notifications: flutter_local_notifications. FCM comes later. Until then "Remind" opens WhatsApp with a ready message.
- Check that a package is maintained and look up its current version before adding it. Add it with `flutter pub add`.

## Folder layout
```
lib/
  app/          theme, router, app start
  core/         Money type, dates, shared widgets
  data/         Drift database, Firebase code, repository implementations
  domain/       models, repository interfaces, budget and split calculations
  platform/     SMS and notification bridges
  sms/          SMS parser (pure Dart, no Flutter imports)
  features/     home, sort, split, budgets, friends, accounts, settings
test/           mirrors lib/
```

## How to work
- Do one step of `docs/build-plan.md` at a time. Plan first, wait for approval, then stop at the end of the step so it can be reviewed and committed.
- Keep changes small enough to review as a diff. Explain any new package in one line.
- Write tests for the SMS parser, money, budget and split calculations.
- Before saying a step is done, run `dart format .`, `flutter analyze` and `flutter test`.
- When a step is approved, tick it in `docs/build-plan.md`.
- Ask before changing the database structure, a rule above, or the design.
- **Do not make design assumptions.** `design/` is the agreed design. If a screen, state or rule is not in it or in `docs/`, ask the user before building it. See "When something is not designed" in `docs/design.md`.
