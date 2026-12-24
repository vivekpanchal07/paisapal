# PaisaPal

Android app for personal expenses, budgets and splitting bills with friends.
It reads bank SMS on the phone and asks which category each payment belongs to.
For private use, installed as an APK.

- Set up a laptop: [SETUP.md](SETUP.md)
- What the app does: [docs/features.md](docs/features.md)
- Data and money rules: [docs/database.md](docs/database.md)
- Design: [docs/design.md](docs/design.md) and `design/screens/`
- Order of work: [docs/build-plan.md](docs/build-plan.md)

## Everyday commands
```
flutter run                          # on a phone connected by USB
dart run build_runner build          # after changing lib/data/tables.dart
dart format . ; flutter analyze ; flutter test
flutter build apk --release          # APK to install from a file
```
