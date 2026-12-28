# Database

## Money
- Whole paise in an `int`. ₹600 is `60000`.
- Uneven splits: round each share down, then give the leftover paise one at a time in member order. Shares must always add up to the total.

## On the phone (Drift / SQLite)
Ids are UUID text. Times are stored in UTC and shown in local time.

| Table | Columns |
|---|---|
| `accounts` | id, name, type (bank, cash, card, wallet), last_digits, opening_balance_paise, archived |
| `categories` | id, name, icon, sort_order, archived |
| `transactions` | id, type (expense, income, transfer), status (pending, sorted, ignored), account_id?, to_account_id?, amount_paise, my_share_paise, category_id?, merchant, note, occurred_at, source (sms, manual, split, settlement), reference_no?, sms_id?, refund_of_id?, shared_group_id?, shared_expense_id?, created_at, updated_at |
| `sms_messages` | id, sender, body, received_at, parse_status (parsed, not_transaction, failed), content_hash (unique), source (sms, notification, email), app? (package name of the app that showed the notification), merged_into? (the payment this message was joined to). The last three were added in version 3; older rows are `sms`. A message with both `merged_into` and a payment of its own was taken apart with Undo. A payment read from a notification also has `transactions.source = sms`, meaning "from a bank message". |
| `merchant_rules` | id, merchant_key (unique), category_id, updated_at |
| `budgets` | id, month (YYYY-MM), category_id? (empty = total), limit_paise |
| `budget_alerts` | budget_id, threshold (80, 100), sent_at |
| `account_budgets` | id, month (YYYY-MM), account_id, amount_paise, keep_aside_paise, alerted_at? — unique (month, account_id). Added in version 2. |

`amount_paise` is what left or entered the account. `my_share_paise` is what counts as spending. **Budgets always sum `my_share_paise`.**

**Account budgets are the exception:** they track money leaving one account, so they sum `amount_paise` of expenses and transfers out of it (card bills included), sorted or still waiting. Set-aside rows (`status = ignored`), money in and refunds are left out. Free to spend = amount − keep aside − that sum.

A month with no budgets copies the most recent earlier month's limits the first time it is opened.

| Case | amount_paise | my_share_paise |
|---|---|---|
| Own expense of ₹450 | 45000 | 45000 |
| I paid ₹2,400 for four | 240000 | 60000 |
| A friend paid, my share is ₹600 (source = split, no account) | 0 | 60000 |
| Friend pays me back ₹600 (source = settlement) | 60000 | 0 |
| Transfer or card bill payment | amount | 0 |
| Money in (`account_id` is where it arrived) | amount | 0 |
| Refund (`refund_of_id` set) | amount | negative of my part |

**A typed payment and its bank SMS.** On "Same payment" the typed row (source `manual`) keeps everything the user entered and takes the message's `sms_id`, `reference_no` and, unless it is a transfer, `account_id`. The row made from the SMS is set aside (`ignored`). A transfer's second message stays on its own ignored row.

**A group bill and its payment.** On "Same payment" the payment (source `sms` or `manual`) takes the bill's `shared_group_id`, `shared_expense_id` and my share. The row the sync made (source `split`) loses them and is set aside. A typed payment's amount then follows the bill until a bank SMS is matched to it.

Indexes: `occurred_at`, `(category_id, occurred_at)`, `status`, `reference_no`.

## Shared (Cloud Firestore, from step 5)
```
users/{uid}                          name, photoUrl?, upiId?, backupKey, archived? {groupId: when}, findable? (absent = true)
groups/{groupId}                     name, type (group, direct), memberIds[], createdBy, createdAt,
                                     memberInfo {uid: {name, upiId?}},
                                     guests {guestId: {name, email?, uid?}}, claims {guestId: uid},
                                     lastJoinCode?, lastClaim? (which code or guest the last join or claim used; the rules check them)
groups/{groupId}/expenses/{id}       title, amountPaise, date, paidBy, shares {personId: paise}, splitMode, createdBy, updatedAt, deleted
groups/{groupId}/settlements/{id}    from, to, amountPaise, date, method (upi, cash), createdBy, deleted
invites/{code}                       groupId, groupName, createdBy, createdByName, expiresAt, guestId? (friend codes only)
directory/{emailKey}                 uid, name
requests/{uid or emailKey}/from/{groupId}
                                     groupName, type, guestId, fromUid, fromName, fromEmail, bills, dismissed
```
- **People.** A person in a group is a member (`uid`, signed in) or a guest (`g_…`, someone not on PaisaPal, added by name, with an optional email). `paidBy`, `shares`, `from` and `to` hold person ids, so a guest can pay and owe like anyone else.
- **A guest joins later.** When someone signs in with a verified Google email that matches a guest's `email`, joins the group with a code and says "Yes, it's me", `claims[guestId]` is set to their `uid`. Everything recorded for the guest then counts as theirs. Old records keep the guest id; the app reads it through `claims`, so nothing has to be rewritten. (Claims are their own map so the rules can check that only the matching verified email claims a guest.)
- **Invites.** A 6-character code, valid for 7 days. Anyone signed in can read one invite by its code (never list them) to see the group's name and join.
- **Directory.** `emailKey` is the SHA-256 of the lowercase email. Anyone signed in can read one entry by its exact key, never list them. Only the owner of that verified email writes or deletes it. The app keeps it right on opening and when details change; "Friends can find me" off deletes it.
- **Requests.** Adding someone by email or from the directory makes them a guest (with their `uid` if found) and files a request in their box: under their `uid`, or their `emailKey` when they have no account yet. Only a member of the group can send one, only to someone who is a guest there, and only with their own real email in it. Only the person it is for can list it. Accepting adds them to `memberIds` and sets `claims[guestId]` in one write; the rules allow it because the guest carries their uid or verified email, so no code is involved. "Not now" sets `dismissed`, which the sender cannot undo. `bills` is a count only, never amounts or titles.
- **memberInfo** keeps names and UPI ids inside the group, so only the group's members see them. Each member can change only their own entry.
- **users/{uid}** is private to that user. `backupKey` is the key of their encrypted Drive backup (option A: restoring needs only Google sign-in).
- **One-to-one splits.** Two friends without a group use a `direct` group. It is made with exactly one guest, the friend, and its `name` is the friend's name as the maker typed it; the app shows each side the other person's name. Its invite is a *friend code*: it carries `guestId`, and joining with it adds the friend as the second and last member and, in the same write, sets `claims[guestId]`, so no email match is needed. No guest can be added to a direct group later. On the Split tab direct groups are listed as friends, not groups.
- **Archive.** Groups are never deleted. A user can archive a group or a one-to-one split once their own balance there is zero: `users/{uid}.archived[groupId]` holds when. It is private to that user, and the group itself is unchanged. A bill or settle-up dated after that time brings it back; Unarchive removes the entry.
- Balances are calculated from expenses and settlements, never stored.
- Security rules, tested on the Firestore emulator (`firebase/`): anyone can sign up, but only people in `memberIds` can read or write a group and what is under it. Joining needs a valid, unexpired invite, or being the guest a member added by account or verified email, and adds only yourself. A guest can be claimed only by the user whose verified email matches. A user can read and write only their own `users` document. Payers and shares must be people of the group. Nothing is deleted; expenses and settlements are marked `deleted`.
- Never store: SMS text, account digits, personal transactions, budgets.

## Backup (from step 5)
- The whole local database is copied, compressed and encrypted (AES-256-GCM) on the phone, then uploaded to the user's own Google Drive, in the app's private folder (`appDataFolder`). It never goes to Firebase.
- Automatic once a day while the app is used, and from Settings on demand. Restore is offered after signing in on a phone with no data.
- Without signing in: Settings can export a backup file locked with a password the user types, and import it again.

## Linking the two
When an expense is split, the local transaction stores `shared_group_id` and `shared_expense_id`. If the shared expense changes, update the local `my_share_paise`.

An expense a friend paid with a share for you becomes a local **pending** transaction (source `split`, amount 0, `my_share_paise` = your share), so you give it your own category before it counts in your budget. If the friend changes or deletes it, the local row follows. A settlement becomes a local transaction with source `settlement` and `my_share_paise` 0. A bank SMS for the same settle-up is matched to it, so it is never counted as spending (rule 4).

## Moving to our own server later
Only the classes in `data/` that implement the repository interfaces should change. Do not let Firestore types such as `Timestamp` or `DocumentSnapshot` leave `data/`.
