# Woxelo Desktop

A native desktop client for Woxelo, written in Flutter for Windows, macOS and Linux. It is a
rewrite of the Weviy web dashboard (`Netsprin/weviy`, Next.js). It talks to the same Laravel API
(`https://api.woxelo.com/api/woxelo-userend`) with the same Bearer-token auth.

## Prerequisites

| Platform | Needs |
|---|---|
| All | Flutter 3.47+ (Dart 3.13+) |
| Windows | Visual Studio 2022 with the **Desktop development with C++** workload, plus **Developer Mode** on (Settings → System → For developers) so Flutter can symlink plugins |
| macOS | Xcode. Build on a Mac. |
| Linux | `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev` |

## Run

```sh
flutter pub get
flutter run -d windows        # or -d macos / -d linux
flutter test
```

To point a build at another backend:

```sh
flutter run -d windows --dart-define=API_BASE_URL=https://staging.example.com/api/woxelo-userend \
                       --dart-define=WEB_APP_URL=https://staging-app.example.com
```

## Trying it against the real backend

`integration_test/click_through_test.dart` launches the real app (saved session, live API) and
opens every ported screen read-only: it never creates, deletes or buys anything. On Windows,
set `SHOT_DIR` and `SHOT_SCRIPT=tool/window_shot.ps1` to save a PNG of the window per step.

```sh
flutter test integration_test/click_through_test.dart -d windows
```

## Layout

```
lib/
  core/        config, API client (Dio), keychain session store, theme, router, shared widgets
  features/
    auth/      login, signup + email code, three-step password reset
    shell/     sidebar, top bar, nav registry, "not on desktop yet" screen
    home/      greeting, quick start, recent projects, template gallery
    projects/  React sites, apps, funnels and converted apps (4 backends, one list)
    settings/  tabbed Settings: profile, password, appearance, notifications, resell, plans & billing, danger zone
    content/   courses, blog posts, real estate, products and their categories
    gallery/   media library
    tools/     live chat, website audit, email marketing, ADA compliance, integrations
    templates/ /templates page, Template Builder pages, template details dialog
    support/   tutorial videos, community & support, help center, documentation (full-window)
    resell/    resell accounts
    autopilot/ Autopilot home, All Autopilots, chat, the sidebar Autopilot view and its settings flyouts
    analytics/ Website Statistics (native charts)
    workspace/ workspace settings (members, invites, allocation, integrations) and invite links
    legal/     published legal documents (/legal/<slug>)
    chat/      shared chat kit: markdown replies, attachments, copy, quota card, connect links
```

These match the web app:

- **Session.** With "Keep me signed in" checked, the token is stored in the OS keychain
  (Credential Manager, Keychain or libsecret). Unchecked, it is kept in memory only and is
  gone when the app quits. This is the desktop version of the web `rememberMe` behaviour.
- **Errors.** Laravel 422 field errors are joined into one message, as in the web
  `formatValidationErrors`. A 401 on any signed-in request signs the user out.
- **Projects.** The status rules follow `projectStatus()`. Each backend loads on its own, so
  one failing doesn't hide the others. The list refreshes every 5 seconds while a project
  is building.
- **Sidebar.** It mirrors `Sidebar.jsx`. Template Builder only appears when `GET /package`
  returns `create_template: "Yes"`.

## Porting status

Every sidebar and profile-menu entry is native; `pendingScreens` in
[lib/features/shell/nav_registry.dart](lib/features/shell/nav_registry.dart) is empty, but the
placeholder mechanism stays for new web screens. Links to screens that only exist on the web open
in the browser through `AppLinks.open`.

**Embedded web content** uses Edge WebView2 (`webview_windows`) on Windows; other platforms fall
back to opening the page in the browser. Tests override `previewSurfaceProvider` /
`hostedSurfaceProvider` with plain widgets.

**The React builders** (`/react-site-builder`, `/react-app-builder`, `/react-funnel-builder`)
are native in [lib/features/react_builder/](lib/features/react_builder/): chat, the backend's
preview build in WebView2, a native code editor and console, every Quick Actions panel, and the
publish dialog. Click-to-edit is the web's own code, bundled into
`assets/visual_editor` by `node tool/visual_editor/build.mjs` (run it again when
`react-site/live` changes on the web) and hosted by `visual_edit_view.dart`. The website, mobile and email
editors (`/website-editor`, `/mobile-editor`, `/email-visual-editor`) are the web's hosted HTML editors loaded in WebView2 ([lib/features/editors/](lib/features/editors/)).

**The App Converter** (`/react-app-converter`) is in [lib/features/app_converter/](lib/features/app_converter/).
The backend's `shell.js` draws the tab bar, splash and offline screens inside the preview, but only
talks to a parent frame, so the preview gives the page a stand-in `window.parent`. **The legal page
builder** (`/legal-page-builder`) is in [lib/features/legal_builder/](lib/features/legal_builder/).

**The older HTML website builder** (`/website-builder-mode?type=&slug=`) is in
[lib/features/website_builder/](lib/features/website_builder/), with Site Settings in `settings/`. It
autosaves real sites while editing: a save goes out only for a page that was read whole, drawn and
then changed by the person. Keep those guards.

Real-app checks (run one at a time, on the signed-in account):

- `flutter test integration_test/builders_test.dart -d windows`: the React builders, read-only.
- `flutter test integration_test/converter_legal_test.dart -d windows`: the converter, legal builder
  and hosted editors. It refuses every request the app makes that isn't a GET. Never open a real
  project in the website editor from a test: it autosaves every 15 s.
- `flutter test integration_test/website_builder_live_test.dart -d windows`: the HTML website builder on
  real sites, with writes refused.
- `flutter test integration_test/website_editing_test.dart -d windows`: its in-page editing, fake API.
- `flutter test integration_test/legal_editing_test.dart -d windows`: in-page editing in the real
  WebView2 against a fake API.

To port a screen:

1. Search `lib/` for the web file's name first (e.g. `ReactTemplateGallery`). Ports are
   commented with the web file they come from, and shared pieces often exist already.
2. Build it under `lib/features/<area>/`.
3. Remove its entry from `pendingScreens` and add its title to `nativeScreens`
   (or `nativeSubScreens` for paths that end in an id).
4. Register its `GoRoute` in [lib/core/router/app_router.dart](lib/core/router/app_router.dart).

Nothing is left to port. **Language switching** (Settings → Appearance) ships real translations instead of
the web's Google Translate widget: English, Spanish, French and Arabic so far (Arabic lays the app out
right to left). Every visible string is wrapped as `'English text'.tr`; see
[tool/i18n/README.md](tool/i18n/README.md) for the rules and for adding a language
(`translatedLanguageCodes` in [lib/core/i18n/i18n.dart](lib/core/i18n/i18n.dart) decides what the picker offers).
Text from the server, and anything written into the user's own pages, stays as it is.

Not being ported: the older mobile app builder (`ai-mobile-app-builder`), which the React app builder
replaces. Old projects made with it still open in the browser.

## Windows installer

```
powershell -ExecutionPolicy Bypass -File tool/installer/build.ps1
```

makes `build/installer/Woxelo-Setup-<version>.exe` (per-user, no administrator). Raise `version:` in
pubspec.yaml for every release. `tool/installer/check.ps1` installs it to a throwaway folder, opens it and
uninstalls. The installer isn't signed yet, so Windows SmartScreen warns about it.

## Tests that write to the real account

`integration_test/live_crud_*_test.dart` create, change and delete test items on the signed-in account, all
named "ZZ Desktop Test", and put back any setting they touch. Run them one at a time:

- `live_crud_content_test.dart`: blog, products, courses, real estate
- `live_crud_tools_test.dart`: live chat, accessibility, email, autopilots, gallery, integrations, profile, workspaces
- `live_crud_builders_test.dart`: every builder, on copies of free templates. `--dart-define=ONLY=site,app` picks
  parts, and `--dart-define=AI=1` also sends one AI message, which spends tokens.
- `live_cleanup_test.dart`: removes leftovers of a run that died half way

They never buy, invite, email a real person or delete anything they didn't make. Problems on the server's
side are listed in [docs/server-issues.md](docs/server-issues.md).
