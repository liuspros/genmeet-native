# Build the APK without installing anything

Everything happens in your browser. GitHub builds the app for you.

1. **Firebase:** open the genmeet project, Project settings, Your apps, Add app, Android.
   - Package name: `com.genmeet.genmeet_app`
   - Debug signing certificate SHA-1: `BE:8F:85:7F:B1:95:E3:83:4B:45:5D:37:85:8F:44:8D:51:1A:DC:E1`
   - Register the app, then download `google-services.json`. Download it after the SHA-1 is added.
2. **GitHub:** create a new private repository. Upload every file from this folder with "Add file, Upload files". Then upload `google-services.json` into the `native` folder.
3. **Signing key:** in the repository, Settings, Secrets and variables, Actions, New repository secret. Name it `DEBUG_KEYSTORE_BASE64` and paste the whole contents of `debug-keystore.base64.txt`. Keep that file private.
4. **Build:** open the Actions tab, choose "Build APK", then Run workflow. After a few minutes, open the finished run and download `genmeet-apk`. Unzip it and install `app-release.apk` on the phone.
5. Every later push to `main` builds a new APK.

Notes
- The fixed signing key matters: Google sign-in only works for the key whose fingerprint is registered in Firebase. Without the secret, each build uses a new key and Google sign-in will fail.
- Android asks you to allow installs from your browser or file manager the first time.
