# Set up PaisaPal on your laptop

Written for Windows. On a Mac, use Cmd instead of Ctrl, and get Git by running `xcode-select --install`.

## Quick way: the setup script
In a PowerShell window:
```
cd "D:\RD Tech Enterprise\Projects\paisapal"
powershell -ExecutionPolicy Bypass -File .\setup-tools.ps1
```
It checks what you have, then asks before each change. It installs Flutter, Java 17 and the Android SDK into `D:\dev` without Android Studio, and creates the app. When it finishes, go to part 5. Parts 1 to 4 below are the manual way.

## 1. Install
1. **Git**: https://git-scm.com
2. **VS Code**: https://code.visualstudio.com
3. **Android Studio**: https://developer.android.com/studio. Open it once and finish the setup wizard. Then open **SDK Manager > SDK Tools** and tick:
   - Android SDK Build-Tools
   - Android SDK Command-line Tools
   - Android SDK Platform-Tools
   - Android Emulator
   - CMake
   - NDK (Side by side)

## 2. Flutter, from VS Code
1. In VS Code, open **Extensions** (Ctrl+Shift+X) and install **Flutter**.
2. Press Ctrl+Shift+P, type `flutter` and choose **Flutter: New Project**.
3. When it cannot find the SDK, choose **Download SDK**. Pick a simple folder such as `D:\dev`, not Program Files.
4. When it finishes, choose **Add SDK to PATH**.
5. When it asks for a template, press **Esc**. The project is created in part 4.
6. Close VS Code completely and open it again.

## 3. Check
In the VS Code terminal:
```
flutter doctor --android-licenses
flutter doctor
```
Accept the licences with `y`. **Flutter** and **Android toolchain** need a green tick. Ignore Visual Studio and Chrome; they are for Windows and web apps.

## 4. Create the app in this folder
Open this `paisapal` folder in VS Code (**File > Open Folder**), then run:
```
flutter create --platforms=android --org com.paisapal --project-name paisapal .
git init
git add .
git commit -m "Project start with designs, icons and docs"
```
Keep the dot at the end of the first line. It adds the Flutter files here, next to the designs and docs.

## 5. Run it on your phone
1. On the phone: **Settings > About phone**, tap **Build number** seven times. On Xiaomi, tap the OS or MIUI version instead.
2. In **Developer options**, turn on **USB debugging**. Xiaomi phones also need **Install via USB**.
3. Connect the cable and accept the prompt on the phone.
4. Run `flutter devices`, then `flutter run`. The first build is slow. You should see Flutter's counter app.

## 6. Start Claude Code
1. In Extensions, install **Claude Code** by Anthropic and sign in.
2. Open it, switch to **Plan mode** and paste:

> Read CLAUDE.md and everything in docs/. Look at the images in design/screens. Then plan step 0 only. Do not write code until I approve the plan.

Review the plan, approve it, check the changes, run the app, commit. Then ask for step 1.
