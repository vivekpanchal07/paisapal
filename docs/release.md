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
2. Add the version to `CHANGELOG.md`, and update **Install** and **Releases** in `README.md` and **What's new** in the user guide.
3. `dart format .`, `flutter analyze`, `flutter test`.
4. `flutter build apk --release`. The file is `build/app/outputs/flutter-apk/app-release.apk`.
5. In `site/index.html`, change the version, date, size, What's new and both download links.
6. Commit, then tag that commit and push both: `git tag -a v1.1.1 -m "PaisaPal 1.1.1"`, then `git push origin v1.1.1`. Leave `master` for step 8.
7. On GitHub, open Releases › Draft a new release, choose the tag, attach the APK named `PaisaPal-1.1.1.apk`, and publish. It installs over any release from 1.1.0 on.
8. `git push origin master`. This publishes the website, so its download link works from the first minute.

The download links need exactly that tag and file name.

## Making a beta
A beta lets friends test before a release. It has the same steps, with these differences:
- Version `1.5.0-beta.1+11`, tag `v1.5.0-beta.1`, file `PaisaPal-1.5.0-beta.1.apk`. The number after `+` still goes up every time.
- On GitHub, tick **Set as a pre-release**, so the last full release stays "Latest".
- On the website and in the README, change only the beta section. The main download button stays on the last full release.
- Each full release needs a higher number after `+` than its betas, so it installs over them.

## The website
`site/` is the user guide with a download button, at https://vivekpanchal07.github.io/paisapal/. `.github/workflows/pages.yml` publishes it each time a change to it is pushed to `master`. The APK is not kept in git; it is attached to the GitHub release.

## Moving from the debug key (once, in version 1.1.0)
Builds before 1.1.0 were signed with the debug key. Android will not update an app signed with another key, so each phone does this once:
1. In PaisaPal: Settings › **Back up now** (signed in), or **Export file** with a password.
2. Uninstall PaisaPal.
3. Install the 1.1.0 release APK.
4. Sign in and tap **Restore** (or Settings › **Import file**).
