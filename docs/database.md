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
| `sms_messages` | id, sender, body, received_at, parse_status (parsed, not_transaction, failed), content_hash (unique) |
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
| Refund (`refund_of_id` set) | amount | negative of my part |

Indexes: `occurred_at`, `(category_id, occurred_at)`, `status`, `reference_no`.

## Shared (Cloud Firestore, from step 5)
```
users/{uid}                          name, photoUrl, upiId?
groups/{groupId}                     name, type (group, direct), memberIds[], createdBy
groups/{groupId}/expenses/{id}       title, amountPaise, date, paidBy, shares {uid: paise}, splitMode, createdBy, updatedAt, deleted
groups/{groupId}/settlements/{id}    from, to, amountPaise, date, createdBy
```
- Two friends without a group use a `direct` group with two members.
- Balances are calculated from expenses and settlements, never stored.
- Security rules: only people in `memberIds` can read or write a group and what is under it. A user can write only their own `users` document. Test the rules.
- Never store: SMS text, account digits, personal transactions, budgets.

## Linking the two
When an expense is split, the local transaction stores `shared_group_id` and `shared_expense_id`. If the shared expense changes, update the local `my_share_paise`.

## Moving to our own server later
Only the classes in `data/` that implement the repository interfaces should change. Do not let Firestore types such as `Timestamp` or `DocumentSnapshot` leave `data/`.
