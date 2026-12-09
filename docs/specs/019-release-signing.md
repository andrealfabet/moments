# 019 — Release Signing Key

| Item | Value |
|---|---|
| Date | 2026-12-09 |
| Status | Done (config); active once the GitHub Secrets are set |
| Requirement | F-27 decision 4 (signing key before backup) |
| Feedback | F-27 |

## Goal
Every APK is signed with the **same release key**, so a new build installs over the previous one and **keeps all data**. Until now CI signed with a fresh debug key on every run: a new APK could not update the old one, the app had to be uninstalled first, and all moments were lost.

## Scope
**Included:** release signing config in Gradle, CI step that reads the key from GitHub Secrets, fallback to the debug key when no key is configured.
**Not included:** Play Store upload key / Play App Signing (later, with the AAB release).

## Technical design
| Item | Detail |
|---|---|
| `android/app/build.gradle.kts` | `signingConfigs.release` from environment variables `MOMENTS_KEYSTORE_PATH`, `MOMENTS_KEYSTORE_PASSWORD`, `MOMENTS_KEY_ALIAS`, `MOMENTS_KEY_PASSWORD`, or from `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) for a local build. No key → debug key + a build warning |
| `.github/workflows/android.yml` | "Set up release signing key" decodes secret `MOMENTS_KEYSTORE_BASE64` into `$RUNNER_TEMP/release.jks`; the build step gets the passwords from secrets; the file is removed afterwards (`if: always()`). Missing secret → warning, debug key |
| GitHub Secrets | `MOMENTS_KEYSTORE_BASE64`, `MOMENTS_KEYSTORE_PASSWORD`, `MOMENTS_KEY_ALIAS` (`moments`), `MOMENTS_KEY_PASSWORD` |
| Key | RSA 4096, PKCS12, alias `moments`, valid 10,000 days; kept outside the repository by the owner |
| Git | `key.properties`, `*.jks`, `*.keystore` are ignored (`android/.gitignore`) |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Key in GitHub Secrets, never in the repo | The key proves the app's identity; anyone holding it could ship an "update" |
| Fallback to the debug key | Pull requests from forks have no secrets; the build must still pass |
| Same key forever | Android only installs an update signed with the same key. **Losing the key = no more updates** without uninstalling; keep a copy of the keystore and its password somewhere safe (password manager) |

## How to verify
1. Set the four secrets, push → the CI log has no "debug key" warning.
2. Install the APK → create a moment → install the next CI APK over it → the moment is still there.
3. One-time: the first release-signed APK cannot update an APK signed with the old debug key — uninstall the old one once.
