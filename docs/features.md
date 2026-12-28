# Features

## Version 1

### SMS capture
- Detect bank, UPI and card messages. Ignore OTPs, promotions, balance alerts and payment requests.
- Extract amount, debit or credit, merchant, last digits of the account, date and reference number.
- Notify: "₹450 at Swiggy. Which category?" with up to three buttons: the suggested category, Split, More.
- "More" opens the Sort screen. Unanswered messages wait on the Sort tab, which lists them with "Start sorting" and the recently sorted ones below (design 24). "Test a message" is behind the button at the top right (design 25). Arrows move between them without sorting, and "Ignore" sets one aside after asking what it is (own transfer, card bill, or something else), so it never counts as spending (design 23).
- "Always use Food for Swiggy" saves a merchant rule. A rule suggests a category; it does not skip the question in version 1.
- Must work when the app is closed. On opening, and each time the app comes back to the front, it also reads bank SMS that arrived since the last check, adds the payments that were missed to Sort and shows one notification for them. The time of the last check is kept on the phone. The first check starts from the update or install, so old messages are not added.
- Drop duplicates: same reference number, or same amount, account and direction within a few minutes. When unsure, ask instead of dropping.

### Personal money
- **App notifications** (Settings › Where payments come from, designs 46 to 48): off until the user gives Android's Notification access. Reads only the chosen apps: Axis Bank, HDFC Bank and slice start on; Google Pay, PhonePe and Gmail start off. From the Gmail app only payment alerts whose sender name is one of the three banks are used, read from the subject and the start of the email (`lib/sms/mail_notification.dart`); this needs no Google permission. Only notifications about a payment are kept, on the phone. Notifications from before it was turned on are not added.
- **Gmail** (Settings › Where payments come from, designs 50 to 52): off until turned on. Read-only access through the signed-in Google account. Asks Gmail only for mail from known bank addresses (`lib/sms/bank_email.dart`: Axis Bank cards and slice UPI so far), straight to the phone, each time the app opens. One line about the payment is kept, never the email. Mail from before it was turned on is not added.
- **Counted once** (design 49): a message from another place (SMS, another app, or email) with the same amount and direction within 10 minutes is the same payment, unless the account or reference number differs. It adds a missing shop or account. The payment shows each message, with Undo, which gives the second one its own payment in Sort. Two messages from the same place still ask "Same payment?".
- **Accounts** (Settings › Accounts, design 42): bank, cash, credit card, wallet. Banks and cards also appear by themselves from SMS. Add, rename and archive; a name is used once, and so are the last digits within a type. An archived account is not offered and leaves the budget page, but keeps its old payments and still takes its own SMS. The last active account cannot be archived.
- **Add payment** (Home, design 43): an expense, money in or a transfer, with its account. Only an expense is spending. A transfer to a credit card is a card bill.
- **"Same payment?"** When a bank SMS has the same amount and direction as a payment typed in within a day, and the account fits (or it was left on Cash), the app asks. Yes keeps the typed payment with its category, gives it the bank's account, and counts it once. A typed transfer covers both of its messages. It also asks the other way round: typing in a payment that a sorted bank SMS or a group bill already covers asks before adding a second one. Changing a typed payment's amount, account or date asks too; Yes removes the typed one and keeps the other. A bill I paid and added in a group without picking its payment is matched too, with a bank SMS or a typed payment of the same amount within a day: the payment is kept and becomes the bill's, so only my share counts.
- Default categories: Food, Groceries, Travel, Shopping, Bills, Fun. The user can add, rename and archive any of them, including the starting six (Settings › Categories, design 31), and add one from the "+ New" tile in any category grid. Renaming says how many payments it changes; archiving keeps old payments as they are.
- Tap a payment in Recent or Recently sorted to change it. A payment from SMS (design 29): category, a note, Split it, or Ignore; its amount stays as the bank sent it. A payment typed in (designs 30 and 43): amount, account, what for, date and category, or delete it.
- **All payments** (Home › See all payments, designs 44 and 45). Home shows the five newest. The list shows every sorted payment by day, with a search over the shop and my note, and filters by date, category and account. A transfer is found under both its accounts. The top line counts the payments shown and adds up my spending in them. Payments still waiting are on the Sort tab only.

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
- Sign in with Google to split. Anyone can sign up; people only see a group once they join it, by accepting a request or with its code (valid 7 days). Budgets and sorting work without signing in.
- **Someone not on PaisaPal** can be added to a group by name, with an optional email. They pay and owe like anyone else, and everyone in the group sees their records. If they later sign in with that email, they get a request; accepting it makes their records theirs. (Joining with the group's code instead asks "Is this you?".)
- **One-to-one with a friend, no group needed** (designs 17–20). "Add friend" on the Split tab looks for their Google email; "Use a friend code instead" and "Add by name only" open the name and code screen. A friend code (7 days, one person) joins as that friend directly. The friend page shows the total between you two across every group, where it comes from, and what you split just between you; recording a payment there settles the one-to-one part. "Split it" offers friends first, then groups.
- **Find a friend by email** (designs 37–41). Type the exact Google email. If they use PaisaPal you see the name they chose and they get a request; if not, add them by name and the request waits for the day they sign in with that email. Bills can be added straight away and carry over. The request sits at the top of their Split tab with your name, email and the number of bills waiting: **Accept** joins, **Not now** hides it for good (a code still works). No email is ever sent. "Add people" in a group offers your friends, the same search, or a name only. Adding a friend you already have opens them instead of making a second one.
- **Friends can find me** (Settings › Privacy, on at first). Only someone signed in who types your exact email sees your name. Off removes you at once.
- **Edit a bill** by tapping it on a group or friend page: what for, amount, who paid and the split, or delete it. Everyone in the group sees the change. A bill split from my own bank SMS keeps its amount and payer.
- **Archive** a group or a friend from its page once you are even (designs 26–27). It is hidden only for you, comes back by itself when someone adds a new bill, and can be unarchived from "Archived" at the bottom of the Split tab. Nothing is ever deleted.
- A friend's expense with a share for you waits on the Sort screen until you give it a category.
- A bank SMS for a settle-up is matched to it and never counted as spending.

### Getting around
- Android back steps back inside a tab first. At the start of Sort, Budgets or Split it goes to Home, and on Home it closes the app.
- Settings has an About section with the logo, the version from the installed app, and what happens to your data (design 28).

### Backup
- Encrypted backup of everything on the phone to the user's own Google Drive, once a day while the app is used, and on demand. Restore is offered when signing in on a phone with no data. The key is kept in the user's account, so Google sign-in is all a restore needs.
- Without signing in: export a password-protected backup file, and import it.
- Groups, shared expenses, settle-ups and guests are in Firestore anyway, so they come back with sign-in.

### Reports and safety
- **Reports** from the Budgets tab (designs 32–34): a month's total with the month before, each category with its share, the last six months, and a category's payments. Only my share counts; transfers, card bills, settle-ups and payments set aside are left out, and refunds take money off.
- **App lock** (designs 35–36): the phone's own fingerprint, face or PIN, when the app opens and after 1 minute away. Off until turned on in Settings › Privacy, and only turned on after the phone confirms the owner. PaisaPal stores no PIN.
- **Export to Excel** (design 36): this month, last month, this year or picked dates, as an .xlsx file through the share sheet. One row per payment (date, what, category, amount, my share, account by its last digits, type, note) and a sheet of category totals. Bank message text is never in the file.
- Release builds are signed with PaisaPal's own key; see `docs/release.md`.

## Later
Bank alerts sent as RCS in Google Messages. Push notifications (FCM), own server, recurring bills, savings goals, EMIs, receipt scanning, family budget, iPhone.

## Not designed yet
Dark mode. Small states (loading, error, empty) follow point 4 of "When something is not designed" in `docs/design.md`.
Ask the user before building anything else that is not in `design/`.
