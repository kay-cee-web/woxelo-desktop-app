# Woxelo Play upload key

`woxelo-upload-keystore.jks` is the **upload key** that signs every Woxelo
Android release sent to Google Play.

| | |
|---|---|
| Keystore | `android/keys/woxelo-upload-keystore.jks` (binary file, don't edit it) |
| Alias | `upload` |
| Password | in `android/key.properties` (`storePassword` / `keyPassword`) |
| Created | 2026-12-18, RSA 2048, valid 10,000 days, `CN=Woxelo, O=Woxelo` |
| App ID | `com.woxelo.app` |

`android/app/build.gradle.kts` reads `android/key.properties` and signs release
builds with this key automatically. Nothing to do by hand: just run
`flutter build appbundle --release`.

## Rules

- **Every** Play update must be signed with this exact key. Don't delete or regenerate it.
- Keep this repo **private**. Anyone holding the `.jks` and the password can sign builds as Woxelo.
- Keep a second copy outside git (originals: `C:\Users\HomePC\.android-keys\`, plus a password manager or Drive).
- If the key is ever lost or leaked: Play Console → *Test and release → App integrity → App signing* →
  **Request upload key reset**. Google holds the real app signing key (Play App Signing), so the app itself is safe;
  only uploads are blocked until a new upload key is approved.

Full release steps and what to upload to Play Console: [`docs/ANDROID_RELEASE.md`](../../docs/ANDROID_RELEASE.md).
