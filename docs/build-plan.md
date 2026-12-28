# Build plan

One step at a time. Review, run on a real phone, commit, then go on.

- [x] **0. Project set-up.** Add the fonts, colours, theme and four empty tabs. App name "PaisaPal" and launcher icon. Runs on a real phone.
- [x] **1. SMS test.** The riskiest part, so it comes first. Ask for SMS and notification permission with a clear reason. Receive a bank SMS while the app is closed, parse it in Dart and show a notification with working buttons. Keep it simple; no database yet.
  - Test as an installed release APK too, not only from VS Code. Android and Play Protect can block SMS access for apps installed from a file.
  - Test on the owner's phone and one friend's phone.
  - On Xiaomi, Oppo, Vivo and Realme, check auto-start and battery settings.
  - **If it does not work reliably, stop and discuss.** The fallback is pasting or sharing a message into the app.
- [x] **2. Local data.** Money type, Drift database, accounts, categories, manual expense, Home list.
- [x] **3. Sorting.** Sort screen, merchant rules, duplicates, transfers, refunds, card bill payments.
- [x] **4. Budgets.** Limits, safe to spend, 80% and 100% alerts, Budgets screen.
- [x] **5. Friends.** Firebase set-up, Google sign-in, groups, people not on PaisaPal, invites, split screen, balances, settle by UPI, WhatsApp reminder, security rules with tests. Encrypted backup to Google Drive and restore (moved here from step 6).
- [x] **6. Finish.** Reports, app lock, Excel export, signed release APK.
- [ ] **7. Notification test.** From January 2027 banks may stop SMS for payments up to ₹500. A test build (`--dart-define=NOTIFICATION_TEST=true`) lists the payment notifications of bank, UPI and email apps, to see which can be read. Nothing is saved to Sort. Chats, SMS and RCS are left out.
- [ ] **8. Payments from notifications.** Apps the user chooses, one payment from several sources counted once with Undo, settings screens (designs 46 to 49). The main way to catch payments without an SMS: it needs no Google permission. Gmail's own notifications of bank emails can be read too, off by default. Built with made-up messages; still to do: try it on a phone with bank apps, and tune the parser to their real wording.
- [ ] **9. Payments from Gmail.** Optional. Read on the phone, only mail from known bank addresses (designs 50 to 52). Axis Bank cards and slice UPI are written; HDFC Bank needs sample emails. Needs the Gmail API turned on in Google Cloud. Still to do: try it with a real account.
- [ ] **Later.** Push notifications, own server, iPhone.

## SMS samples
Add real messages from your own banks to `test/sms/samples/`, one file per bank. **Change the names, account digits, reference numbers and balances first.** The parser is only as good as these samples: aim for debit, credit, UPI, card, ATM, refund, OTP and promotion from each bank.

## First prompt for Claude Code
> Read CLAUDE.md and everything in docs/. Look at the images in design/screens. Then plan step 0 only. Do not write code until I approve the plan.
