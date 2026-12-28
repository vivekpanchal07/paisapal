# Design

Match `design/screens/`. Open `design/html/*.html` in a browser for exact sizes (390 px wide, 1 px = 1 dp).
Names and amounts in the designs are samples, not defaults.

The live design is the user's "PaisaPal app design" canvas: https://claude.ai/artifact/K1KirDnn2NKZDor91UGuKj
It is private to the user. `design/` is an exported copy of screens 0 to 52. Sample names, emails and UPI IDs may be changed in the copy, because the repository is public. If you can open the canvas and it differs from `design/`, ask which one is right.

## Agreed screens
| File | Screen |
|---|---|
| `1-home` | Home |
| `2-sort-message` | Sort a message (replaced by 23) |
| `3-split-bill` | Split the bill |
| `4-budgets` | Budgets tab, with Accounts (updated 24 Dec 2026) |
| `5-friends-groups` | Friends and groups |
| `6-edit-budget` | Edit budget, opened from Edit on the Budgets tab (added 24 Dec 2026) |
| `7-sign-in` | Sign in |
| `8-your-details` | Your details |
| `9-new-group` | New group (40 adds "Add people") |
| `10-add-person` | Someone not on PaisaPal |
| `11-join-with-code` | Join with a code |
| `12-group` | Group page |
| `13-settle-up` | Settle up |
| `14-settings` | Settings (28, 36, 41 and 42 add to it) |
| `15-restore-backup` | Restore backup |
| `16-home-settings` | Home header with Settings |
| `17-split-tab-add-friend` | Split tab with Add friend (replaced by 21) |
| `18-add-friend` | Add a friend (replaced by 22) |
| `19-friend` | Friend page |
| `20-split-with-friend` | Split it with one friend |
| `21-split-tab-enter-code` | Split tab with Enter code |
| `22-add-friend-code` | Add a friend with Enter their code |
| `23-sort-arrows-ignore` | Sort with arrows and Ignore |
| `24-sort-list` | Sort tab: waiting list |
| `25-test-a-message` | Test a message |
| `26-archive-group` | Archive a group |
| `27-archived` | Archived groups and friends |
| `28-settings-about` | Settings with About |
| `29-edit-sms-payment` | Edit a payment from SMS |
| `30-edit-cash-expense` | Edit a cash expense (43 has the newer form) |
| `31-categories` | Categories: add, rename, archive |
| `32-budgets-reports` | Budgets header with Reports |
| `33-reports` | Reports |
| `34-report-category` | One category in a month |
| `35-app-lock` | App lock |
| `36-settings-privacy-excel` | Settings: App lock and Excel export |
| `37-find-friend` | Add a friend: found by email |
| `38-find-friend-not-found` | Add a friend: not on PaisaPal |
| `39-friend-requests` | Split tab with friend requests |
| `40-add-people` | New group: add people |
| `41-who-can-find-you` | Settings: Friends can find me |
| `42-accounts` | Accounts: add, rename, archive |
| `43-add-payment` | Add payment: expense, money in, transfer |
| `44-home-see-all` | Home: See all payments under Recent (the app shows five rows) |
| `45-all-payments` | All payments: search and filters |
| `46-settings-sources` | Settings: where payments come from (50 adds Gmail) |
| `47-app-notifications-turn-on` | App notifications: turn on |
| `48-app-notifications-choose` | App notifications: choose apps |
| `49-counted-once` | Payment counted once, with Undo |
| `50-settings-gmail` | Settings: Gmail row |
| `51-gmail-turn-on` | Gmail: turn on |
| `52-gmail-on` | Gmail: on |

Screens 37 to 52 were approved in December 2026. The "Same payment?" sheet on Add payment has no design; it reuses the Delete sheet's style.

## When something is not designed
1. Check `design/`, this file and `docs/features.md` first.
2. If it is not there, stop and ask the user. List what is missing in one short message.
3. The user gets it designed on the canvas, and the new files are added to `design/`. Do not start a separate design unless the user asks for one.
4. Small states (loading, error, empty) may reuse existing colours, type and components. Mention them in the plan.

## Colours
| Name | Hex | Use |
|---|---|---|
| Ink | #211C4E | Text, Home header, main dark button |
| Marigold | #FFB31A | Main action, selected category, headline amount |
| Shared | #FF7A45 | Split actions, budgets over 80% (as a fill, not text) |
| Pal | #BDB8FF | Friends header, money owed to you on dark |
| Ground | #F4F3FA | Screen background |
| Card | #FFFFFF | Cards, tab bar |
| Soft | #E4E2F4 | SMS bubble, quiet buttons, segmented control |
| Line | #DCD9EE | Dividers, empty part of a bar |
| Muted text | #5F5A85 | Secondary text on Ground or Card |
| Indigo | #3730A3 | Links, "owes you", normal budget bars |
| Rust | #B93A0B | "You owe", over budget |
| Tab highlight | #FFE3A8 | Current tab |

Never show owe or owed by colour alone. Always keep the words.

## Type
- **Baloo 2** (600 to 800): amounts and headings. Large amounts use 800.
- **Mukta** (400 to 700): everything else. Body 16, small text no smaller than 14.
- Both are in `assets/fonts/` and bundled with the app. Do not load them from the internet.

Add to `pubspec.yaml`:
```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/icon/
  fonts:
    - family: Baloo 2
      fonts:
        - asset: assets/fonts/Baloo2.ttf
    - family: Mukta
      fonts:
        - asset: assets/fonts/Mukta-Regular.ttf
        - asset: assets/fonts/Mukta-Medium.ttf
          weight: 500
        - asset: assets/fonts/Mukta-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/Mukta-Bold.ttf
          weight: 700
```
Baloo 2 is a variable font. If a weight looks wrong, set it with `fontVariations: [FontVariation('wght', 800)]`.

## Shape and spacing
- Side padding 20. Cards radius 20, headers 32, buttons 16 to 18.
- Touch targets at least 48 dp. No shadows; separate things with colour.
- Respect the system text size. Layouts must survive 1.3x without clipping.

## Icon files (`assets/icon/`)
| File | Use |
|---|---|
| `icon.png` | Older Android versions |
| `icon_foreground.png` | Adaptive icon, on Ink |
| `icon_monochrome.png` | Android themed icons |
| `notification.png` | Source for the small notification icon: white on transparent, goes in `android/app/src/main/res/drawable*` |

SVG versions sit next to each PNG. `flutter_launcher_icons.yaml` is already set up.

## Budgets screens
- Order on the tab: over limit first, then most used first. Categories with no limit come last, without a bar.
- Bar colours: Indigo is normal, Shared from 80%, Rust when over the limit.
- Account bar: used is Indigo on the left, kept aside is Pal on the right, free is Line in between. When nothing free is left, used turns Rust and the text says "Only the kept-aside ₹1,000 is left".
- The tab scrolls as one page above the tab bar. Edit budget scrolls too.

## Tabs
Home, Sort (badge with the number waiting), Budgets, Split.
