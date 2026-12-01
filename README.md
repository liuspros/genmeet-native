# GenMeet app (Flutter, Android first)

Native app for GenMeet. It uses the same Firebase project and the same Vercel server as the web app.

## Easiest way: no installs at all (GitHub builds the APK)
See `NO_INSTALL.md`.

## One-time setup on your own computer (optional)
1. Install Flutter (https://docs.flutter.dev/get-started/install) and Android Studio (for the Android SDK).
2. In this folder create the Android project (it keeps the existing `lib/` and `pubspec.yaml`):
   `flutter create --org com.genmeet --project-name genmeet_app --platforms android .`
3. Connect Firebase (registers the Android app and writes `lib/firebase_options.dart` and `android/app/google-services.json`):
   `dart pub global activate flutterfire_cli`
   `flutterfire configure --project=genmeet --platforms=android --android-package-name=com.genmeet.genmeet_app`
4. Copy `native/AndroidManifest.xml` over `android/app/src/main/AndroidManifest.xml`, copy `native/MainActivity.kt` over `android/app/src/main/kotlin/com/genmeet/genmeet_app/MainActivity.kt`, then run `python3 tools/patch_android.py`.
5. Google sign-in needs your phone build's fingerprint in Firebase: run `cd android && ./gradlew signingReport`, copy the SHA-1 of the `debug` variant, add it in Firebase, Project settings, your Android app, Add fingerprint. Then run `flutterfire configure` again to refresh `google-services.json`.
6. `flutter pub get` then `flutter run` with a phone connected.
7. Release APK: `flutter build apk --release`. The file is `build/app/outputs/flutter-apk/app-release.apk`. (The default release build is signed with the debug key, which is fine for sharing with testers.)

## Automatic APK builds
After steps 2 to 4, commit everything (including `android/`) to GitHub. The workflow in `.github/workflows/build-apk.yml` builds the APK on every push. Download it from the Actions page.

## Server settings (Vercel)
For class-starting alerts the server needs a scheduler (QStash): set `QSTASH_TOKEN`, `QSTASH_CURRENT_SIGNING_KEY`, `QSTASH_NEXT_SIGNING_KEY` and `APP_URL` (for example https://thegenmeet.vercel.app). See the web app's README.

## What it does
Same screens as the web app: sign in and sign up, classes with countdown, chat per course, courses, roster, create meeting, Me. Lecturers create meetings with the Google account on the phone (no repeated sign-in). A "class is starting" push opens a full-screen screen with a Join button. If the app is open it counts down and joins by itself.

## Limits
- A class alert rings like a call and shows full screen, even on the lock screen. Tapping Join asks for the phone PIN, then opens Meet. Meet's own join screen still needs a tap.
- On Android 14 and later, allow full-screen alerts on the Me screen.
- The Meet icon is a simple stand-in. Use Google's official asset before publishing.
