# Releasing the Android app

Google Play accepts only a bundle signed with your own key. The key and its
password stay on your computer: git ignores `key.properties`, `*.jks` and
`*.keystore`, and this repository is public, so never add them by force.

## 1. Make the key, once

In PowerShell:

```powershell
keytool -genkeypair -v -keystore "$env:USERPROFILE\scoutly-upload.jks" -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

It asks for a password and for your name and organization. If `keytool` is not
found, use the one in the `bin` folder of the Java that `flutter doctor -v`
names.

Keep a copy of the file and its password in two safe places. Every update of
the app has to be signed with this key. With Play App Signing, which Google
turns on for new apps, a lost key can be replaced through the Play Console;
without it the app can never be updated again.

## 2. Tell the build where it is, once

Copy `android/key.properties.example` to `android/key.properties` and fill in
the path of the key and its password.

## 3. Build the bundle

```powershell
flutter build appbundle --release --dart-define=SCOUTLY_API_URL=https://<your server>/api
```

The address must be public and start with `https`; without it the app looks for
the server on a developer's computer. The bundle is
`build/app/outputs/bundle/release/app-release.aab`. For a file to try on a
phone, build `apk` instead of `appbundle`.

Raise the number after `+` of `version` in `pubspec.yaml` for every upload:
Google Play refuses a number it has seen.

## 4. Check the signature

```powershell
keytool -printcert -jarfile build\app\outputs\bundle\release\app-release.aab
```

It must show the name you gave in step 1, not `CN=Android Debug`.

Without `android/key.properties` the bundle is not built, and
`flutter run --release` and `flutter build apk` use the debug key. Android does
not install an app over one that was signed with another key: remove the old one
from the phone first.
