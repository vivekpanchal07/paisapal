# Design

Match `design/screens/`. Open `design/html/*.html` in a browser for exact sizes (390 px wide, 1 px = 1 dp).
Names and amounts in the designs are samples, not defaults.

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

## Tabs
Home, Sort (badge with the number waiting), Budgets, Split.
