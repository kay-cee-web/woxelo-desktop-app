# Android release guide (Google Play)

How to build, sign, test and publish the Woxelo Android app. Read this before
touching anything Android-related.

- **App ID:** `com.woxelo.app` (permanent once uploaded to Play; never change it)
- **Name on device:** Woxelo
- **Min / target SDK:** Flutter defaults (`android/app/build.gradle.kts`)
- **Upload key:** `android/keys/woxelo-upload-keystore.jks` + `android/key.properties` (see [`android/keys/README.md`](../android/keys/README.md))

---

## 1. Build a release for Play

1. **Bump the version** in `pubspec.yaml`:
   ```yaml
   version: 1.1.1+4   # name+versionCode. The +number MUST go up on every Play upload.
   ```
   Last built: `1.1.0+3` (22 December 2026), which adds Delete Account. Update this line after
   each build, and note here once it is uploaded to Play.
2. **Check the code:** `flutter analyze` and `flutter test` must both be clean.
3. **Build the bundle:**
   ```
   flutter build appbundle --release
   ```
   Output: `build/app/outputs/bundle/release/app-release.aab` (~77 MB: every CPU
   architecture plus debug symbols; Play serves users about 20 MB).
4. **Confirm it is signed with the upload key, not the debug key:**
   ```
   "C:\Program Files\Android\Android Studio\jbr\bin\jarsigner.exe" -verify -verbose -certs build\app\outputs\bundle\release\app-release.aab
   ```
   Must show `CN=Woxelo, O=Woxelo`. If it shows `CN=Android Debug`, `android/key.properties`
   is missing or wrong and Play will reject the upload.

Signing is automatic: `android/app/build.gradle.kts` loads `android/key.properties`.

## 2. Test on a real phone first

1. On the phone: Settings → About phone → tap the OS version 7 times. Then Developer options →
   **USB debugging** ON (Xiaomi/Redmi: also **Install via USB**). Plug in and tap **Allow**.
2. `adb devices` should list it as `device` (not `unauthorized`).
3. Release APK for testing (same code as the AAB):
   ```
   flutter build apk --release
   adb install -r build\app\outputs\flutter-apk\app-release.apk
   ```
   - A debug build and a release build are signed differently: switching between them needs
     `adb uninstall com.woxelo.app` first (this signs the user out).
   - Xiaomi shows an "Install?" prompt on the phone for fresh installs; someone has to tap it.
4. Check: sign in (Keep me signed in is ticked by default on phones), bottom tabs, menu,
   Android back button, a create dialog, then close and reopen the app (should stay signed in).
5. Fast iteration while developing: `flutter run` with the phone plugged in.

Adb lives at `C:\Users\HomePC\AppData\Local\Android\Sdk\platform-tools\adb.exe`.

## 3. What to upload / fill in on Google Play Console

play.google.com/console → **Create app** (first time only): name *Woxelo*, type *App*, *Free*.

### Release (the AAB)
- Start with **Test and release → Testing → Internal testing** (instant, up to 100 testers),
  then Closed testing, then Production.
- **Create new release** → upload `app-release.aab` → add release notes → Save → Review → Roll out.
- First upload: accept **Play App Signing** (Google keeps the app signing key; our file is only
  the *upload* key, which can be reset if lost).
- **New personal developer accounts:** Production is locked until a **closed test runs with at
  least 12 testers for 14 days** in a row.

### Store listing (Grow users → Store presence → Main store listing)
| Item | Requirement | Status |
|---|---|---|
| App name | max 30 chars | `Woxelo` |
| Short description | max 80 chars | to write |
| Full description | max 4000 chars | to write |
| App icon | 512 × 512 PNG, 32-bit | **needed**: a sharp logo (only a 180 px one exists in the repo) |
| Feature graphic | 1024 × 500 PNG/JPG | **needed** |
| Phone screenshots | 2–8, 16:9 or 9:16, 320–3840 px per side | capture from a phone (`adb exec-out screencap -p > shot.png`) |

### App content (Policy → App content); all of these are required before release
- **Privacy policy URL:** `https://www.woxelo.com/privacy-policy`
- **App access:** the app needs a login, so give reviewers a **working test account**
  (email + password) or the review is rejected.
- **Ads:** No ads.
- **Content rating:** fill the questionnaire (business / productivity tool).
- **Target audience:** 18+ (not designed for children).
- **Data safety:** declare what the app collects and sends to the Woxelo API:
  - Personal info: name, email address (account management)
  - Photos/files the user uploads (gallery, products, blog images)
  - Messages: live chat messages, AI prompts (app functionality)
  - Data is encrypted in transit (HTTPS); users can delete their account in the app
    (Settings → Delete Account)
- **Account deletion URL:** Data safety also asks for a web link. Use the landing site's
  `/delete-account` page.
- **News app / Government / Financial features / Health:** No.

## 4. App icon

Launcher icons are plain PNGs in `android/app/src/main/res/mipmap-*` plus the adaptive icon
`mipmap-anydpi-v26/ic_launcher.xml` (white background `@color/ic_launcher_background`,
foreground `ic_launcher_foreground.png`). Source images: `assets/icon/launcher.png` and
`assets/icon/foreground.png`, made from the clean 180 px logo
(`Woxelo-Landing/public/apple-touch-icon.png`).

To replace them with a sharper logo, render a 1024 px square version and regenerate each size
(mdpi 48/108, hdpi 72/162, xhdpi 96/216, xxhdpi 144/324, xxxhdpi 192/432 for icon/foreground;
keep the logo inside the middle ~60% of the foreground). **Don't add `flutter_launcher_icons`**:
its current version downgrades `vector_graphics_compiler`, `xml` and others the app depends on.
`Woxelo-Landing/app/favicon.svg` is an auto-trace with defects; don't use it for icons.

## 5. How the app adapts to phones (code map)

Desktop behaviour is unchanged; everything below only applies below 1024 px wide or on Android.

| What | Where |
|---|---|
| Slide-in sidebar, bottom tabs (Home, Projects, Autopilot, Live Chat, Menu), Android back handling | `lib/features/shell/app_shell.dart` |
| Page gutter 16/24/32 px, `isPhone()`, `PhoneStack` (Row on desktop, Column on phones) | `lib/core/widgets/tw_breakpoints.dart` |
| `kTouchUi`: hover-only buttons always visible on Android/iOS | `lib/core/widgets/hoverable.dart` |
| Dropdowns kept on screen, scrollable, closed by back | `lib/core/widgets/popover.dart` |
| Every dialog wrapped in `SafeArea` | the `showGeneralDialog` helpers |
| Offline at launch keeps the saved login (splash with *Try again*) | `lib/core/router/app_router.dart`, `lib/features/shell/splash_screen.dart` |
| Phone-size layout tests (393 dp and 360 dp) | `test/app_smoke_test.dart`, `test/offline_launch_test.dart` |

Not supported on Android: WebView2 editors (they open in the browser), file drag-and-drop
(drop zones open the file picker instead), Google/Facebook sign-in (email + password only,
same as desktop).
