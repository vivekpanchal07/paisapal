# Design

Match `design/screens/`. Open `design/html/*.html` in a browser for exact sizes (390 px wide, 1 px = 1 dp).
Names and amounts in the designs are samples, not defaults.

The live design is the user's "PaisaPal app design" canvas: https://claude.ai/artifact/K1KirDnn2NKZDor91UGuKj
It is private to the user. `design/` is an exported copy of screens 0 to 6 and 37 to 45; 7 to 36 are only on the canvas. Sample emails are changed to `example.com` in the copy. If you can open the canvas and it differs from `design/`, ask which one is right.

## Agreed screens
| File | Screen |
|---|---|
| `1-home` | Home |
| `2-sort-message` | Sort a message |
| `3-split-bill` | Split the bill |
| `4-budgets` | Budgets tab, with Accounts (updated 24 Dec 2026) |
| `5-friends-groups` | Friends and groups |
| `6-edit-budget` | Edit budget, opened from Edit on the Budgets tab (added 24 Dec 2026) |
| `37-find-friend` | Add a friend: found by email |
| `38-find-friend-not-found` | Add a friend: not on PaisaPal |
| `39-friend-requests` | Split tab with friend requests |
| `40-add-people` | New group: add people |
| `41-who-can-find-you` | Settings: Friends can find me |
| `42-accounts` | Accounts: add, rename, archive |
| `43-add-payment` | Add payment: expense, money in, transfer |
| `44-home-see-all` | Home: See all payments under Recent (the app shows five rows) |
| `45-all-payments` | All payments: search and filters |

Screens 37 to 45 were approved in December 2026. The "Same payment?" sheet on Add payment has no design; it reuses the Delete sheet's style.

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
