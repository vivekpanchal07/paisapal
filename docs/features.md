# Features

## Version 1

### SMS capture
- Detect bank, UPI and card messages. Ignore OTPs, promotions, balance alerts and payment requests.
- Extract amount, debit or credit, merchant, last digits of the account, date and reference number.
- Notify: "₹450 at Swiggy. Which category?" with up to three buttons: the suggested category, Split, More.
- "More" opens the Sort screen. Unanswered messages wait there.
- "Always use Food for Swiggy" saves a merchant rule. A rule suggests a category; it does not skip the question in version 1.
- Must work when the app is closed. On opening, also check for messages missed since the last run.
- Drop duplicates: same reference number, or same amount, account and direction within a few minutes. When unsure, ask instead of dropping.

### Personal money
- Accounts: bank, cash, credit card, wallet.
- Expense, income and transfer. Quick manual entry for cash.
- Default categories: Food, Groceries, Travel, Shopping, Bills, Fun. The user can add, rename and archive.
- Search, and filter by date, category and account.

### Budgets
- One monthly total, plus an optional limit per category. Calendar month.
- Alert once at 80% and once at 100% for each budget each month.
- **Safe to spend today** = (monthly budget - user's share spent so far) / days left including today. Round down to a rupee. Never below zero.
- Payments not sorted yet are left out of the totals. Home shows how many are waiting.
- Edit budget sets the monthly total, category limits and account amounts. An empty category means no limit. Next month starts with this month's amounts.

**Accounts** (a separate check, on the Budgets tab)
- For each account the user can set an amount for the month and how much of it to keep aside. Free = amount - kept aside - used.
- Used is everything that left the account: the full amount of split bills, transfers and card bill payments, sorted or not. Money in, refunds and messages set aside are left out (see `docs/database.md`).
- It does not change the monthly total, category budgets or Safe to spend today.
- An account without an amount is not tracked. It shows on Edit budget only.
- Alert once a month when only the kept-aside money is left.

### Splitting
- Friends and groups. Split equally, by amount, by percent or by shares.
- Any member can be the payer.
- Show who owes whom, simplify debts inside a group, and record settlements.
- "Pay by UPI" opens a UPI app with the amount filled in. The user confirms that it went through; the app never assumes it did.
- "Remind" opens WhatsApp with a ready message.

### Reports and safety
- Month by category, and month-by-month trend.
- PIN or fingerprint lock.
- Encrypted backup to the user's own Google Drive, and restore.
- Export to Excel.

## Later
Reading notifications as a second source next to SMS (bank alerts sent as RCS in Google Messages, and GPay, PhonePe, Paytm and bank-app notifications), because some banks send fewer SMS. Push notifications (FCM), own server, recurring bills, savings goals, EMIs, receipt scanning, family budget, iPhone.

## Not designed yet
Add cash expense, new group, accounts, reports, app lock, backup, sign-in, settings, empty states, dark mode.
Follow `docs/design.md` and ask the user before building these.
