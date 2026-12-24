# SMS samples

One file per bank. **The messages here are made up** in the style of each bank.
Add real ones from your own phone, but change the names, account digits,
reference numbers and balances first. Never commit a real message unchanged.

## Format
Messages are separated by a line with `---`. Each message starts with one
`# expect:` line, then the message text (it may run over several lines).

```
# expect: debit 2400.00 | merchant: Spice Court | digits: 4821 | ref: 634512345678 | date: 2026-12-22 | channel: upi
Rs 2,400.00 debited from A/c XX4821 to SPICE COURT via UPI on 22-12-26.
---
# expect: ignored otp
123456 is your OTP. Do not share it.
```

- First comes `debit <amount>`, `credit <amount>` or `ignored <reason>`.
  Reasons: `otp`, `paymentRequest`, `upcoming`, `failed`, `promotion`, `notTransaction`.
- The other fields are optional. A field you leave out is not checked.
  Write `none` to check that a field is empty, such as `merchant: none`.
- Channels: `upi`, `card`, `atm`, `netBanking`.
- Hints: `none`, `cardBill` (paying a credit card bill), `refund`.
