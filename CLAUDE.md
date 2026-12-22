# Woxelo app (Flutter: desktop and Android)

Read first:
- `README.md`: layout, how to run and test, Windows installer.
- `docs/ANDROID_RELEASE.md`: Play bundle steps, Play Console answers, last version built.
- `docs/server-issues.md`: known backend problems.

## Current status (22 December 2026)

- `1.1.0+3` bundle built with in-app account deletion (Settings → Delete Account, emailed code),
  ported from `Netsprin/weviy`. Not yet tried on a phone or against the live server.
- The work is committed and pushed on branch `android-app`; not merged into `main`.
- Play's account deletion link is `https://www.woxelo.com/delete-account` (use `www`). The page
  is live (`Netsprin/Woxelo-Landing`).
- Still to do: try deletion on a phone with a throwaway account, then upload the bundle to Play.
- `android/key.properties` and the upload keystore are committed on purpose: keep the repo private.

Keep this section current when a release is built or one of these items changes.
