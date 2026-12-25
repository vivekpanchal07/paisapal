# Release builds

PaisaPal is shared as an APK file, not through the Play Store.

## The release key
- Key file: `C:\Users\<you>\.paisapal\paisapal-release.jks` (alias `paisapal`).
- Its password is only in `android/key.properties`. Git ignores both files (rule 6); never commit or share them.
- **Back up both files** somewhere safe, such as a password manager or a USB drive. Without them no update can ever install over the copies on people's phones.
- On another PC: put the key file anywhere outside the project and write `android/key.properties`:
  ```
  storeFile=C:/path/to/paisapal-release.jks
  storePassword=…
  keyPassword=…
  keyAlias=paisapal
  ```
  Without `key.properties` a release build is signed with the debug key instead.

## Google sign-in
Google sign-in only works for keys Firebase knows. The release key's fingerprints are added to the Android app in the Firebase console (Project settings › Your apps › Add fingerprint):
- SHA-1 `A4:0D:F8:95:E8:C2:80:05:27:D0:AA:D3:57:29:F0:46:FB:39:70:6C`
- SHA-256 `1A:C4:2A:E8:1E:09:59:53:3E:97:72:97:0C:A6:09:00:74:25:B9:AF:40:5D:3D:01:09:4F:6D:F5:9C:9F:62:4A`

Then refresh `android/app/google-services.json` with `flutterfire configure`. The debug fingerprints stay, so debug builds keep working.

## Making a release
1. Raise `version` in `pubspec.yaml` (for example `1.1.0+2` → `1.1.1+3`). The number after `+` must go up every time.
2. `dart format .`, `flutter analyze`, `flutter test`.
3. `flutter build apk --release`. The file is `build/app/outputs/flutter-apk/app-release.apk`.
4. Share that file. It installs over any earlier release.

## Moving from the debug key (once, in version 1.1.0)
Builds before 1.1.0 were signed with the debug key. Android will not update an app signed with another key, so each phone does this once:
1. In PaisaPal: Settings › **Back up now** (signed in), or **Export file** with a password.
2. Uninstall PaisaPal.
3. Install the 1.1.0 release APK.
4. Sign in and tap **Restore** (or Settings › **Import file**).
