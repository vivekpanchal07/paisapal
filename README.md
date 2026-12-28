<p align="center">
  <img src="assets/icon/icon.png" width="96" alt="PaisaPal icon">
</p>

<h1 align="center">PaisaPal</h1>

<p align="center">
  <b>Your money, sorted from your bank SMS.</b><br>
  Expenses, budgets and bills split with friends, in one Android app.
</p>

<p align="center">
  <a href="https://vivekpanchal07.github.io/paisapal/">User guide</a> ·
  <a href="https://github.com/vivekpanchal07/paisapal/releases/download/v1.3.0/PaisaPal-1.3.0.apk">Download</a> ·
  <a href="CHANGELOG.md">What's new</a> ·
  <a href="#for-developers">For developers</a>
</p>

<p align="center">
  <img src="design/screens/1-home.png" width="23%" alt="Home: safe to spend today, messages to sort and recent payments">
  <img src="design/screens/2-sort-message.png" width="23%" alt="Sort: a bank message and a category to pick">
  <img src="design/screens/3-split-bill.png" width="23%" alt="Split the bill: 2,400 rupees shared by four people">
  <img src="design/screens/4-budgets.png" width="23%" alt="Budgets: category limits and accounts">
</p>
<p align="center"><sub>Screen designs with sample data. The app may differ in small details.</sub></p>

You pay as usual. PaisaPal reads the bank SMS and asks "₹450 at Swiggy. Which category?" One tap, and your budget is up to date.

## What it does

- **Sorts payments from bank SMS.** Works for bank, UPI and card messages, even when the app is closed, and catches up on missed ones when you open it. OTPs, offers and balance alerts are skipped.
- **Shows what is safe to spend today.** What is left of your monthly budget, spread over the days left. Category limits alert you at 80% and 100%.
- **Takes the rest by hand.** Cash, money in and transfers, from any bank, card or wallet you add.
- **Finds any payment.** Search by shop or note, and filter by date, category or account.
- **Splits bills.** Find a friend by email, or make a group. Split equally, by amount, by percent or by shares. Friends without the app can be included too.
- **Settles up.** See who owes whom, pay by UPI, or send a reminder on WhatsApp.
- **Counts only your share.** Pay ₹2,400 for four people and your Food budget goes up by ₹600.
- **Never counts money twice.** Transfers between your accounts, card bill payments and settle-ups are not spending. If a payment looks like one already there, it asks.
- **Reports and Excel export.** Each month by category, the last six months, and an .xlsx file when you want one.

## Install

**Current release: 1.3.0** (28 December 2026). Needs Android 7.0 or later.

PaisaPal is installed from an APK file and is not on the Play Store.

1. On your phone, [download PaisaPal 1.3.0](https://github.com/vivekpanchal07/paisapal/releases/download/v1.3.0/PaisaPal-1.3.0.apk) and open the file. If Android asks, allow **Install unknown apps**.
2. Open PaisaPal and allow **SMS** and **Notifications**.
3. On OnePlus, Oppo, Realme, Xiaomi or Vivo, also turn on **Auto-start** and set battery use to **No restrictions**.
4. Set a monthly budget. That's it.

**Want to help test?** [PaisaPal 1.4.0 beta 1](https://github.com/vivekpanchal07/paisapal/releases/download/v1.4.0-beta.1/PaisaPal-1.4.0-beta.1.apk) also reads payment notifications from bank apps, UPI apps and Gmail, for payments your bank sends no SMS about. Some payments may be missed. Back up first, because you cannot simply go back to 1.3.0.

**Updating:** install the new APK over the old one. Your data stays.

**Coming from a version before 1.1.0?** Android will say "App not installed", because the signing key changed. Do this once: back up in Settings, uninstall, install the current release, then restore.

The [user guide](https://vivekpanchal07.github.io/paisapal/) covers every screen, with answers to common problems.

## Your data

- Bank SMS are read on your phone. They are never sent to us or shown to friends.
- Only bills you choose to split are shared, and only with the people in that group or that friend.
- Backups are optional. They are encrypted on your phone, then saved to your own Google Drive or to a file with your password. A backup holds everything in the app, including the bank messages it has read.
- You need to sign in with Google only for splitting and Drive backup.

## Releases

| Version | Date | Highlights |
|---|---|---|
| 1.4.0-beta.1 | 28 December 2026 | Test version: payments from app and Gmail notifications, counted once. |
| **1.3.0** | 28 December 2026 | Accounts, add any payment, search and filters, find friends by email, missed SMS picked up. |
| 1.1.0 | 25 December 2026 | Reports, app lock, Excel export, editing, own categories, archive. First build signed with PaisaPal's own key. |
| 1.0.0 | 23–25 December 2026 | Test builds: SMS sorting, budgets, friends and groups, encrypted backup. |

Full list in [CHANGELOG.md](CHANGELOG.md). Steps for making a release are in [docs/release.md](docs/release.md).

## For developers

Flutter app for Android, with Riverpod, go_router and Drift (SQLite). Firebase Auth and Cloud Firestore are used only for sign-in and shared bills.

New laptop? Start with [SETUP.md](SETUP.md). Then:

```
flutter pub get
flutter run                          # on a phone connected by USB
dart run build_runner build          # after changing lib/data/tables.dart
flutter build apk --release          # signed APK, see docs/release.md
```

Before each commit:

```
dart format .
flutter analyze
flutter test
```

| Read | For |
|---|---|
| [docs/features.md](docs/features.md) | What each part does, and what is out of scope |
| [docs/database.md](docs/database.md) | Local tables, cloud collections and money rules |
| [docs/design.md](docs/design.md) | Colours, type, components and screen notes |
| [docs/build-plan.md](docs/build-plan.md) | Order of work and what comes later |

Never commit keystores, passwords or real bank SMS.
