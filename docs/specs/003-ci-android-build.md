# 003 — CI: Android Build on GitHub Actions

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (active after being pushed to GitHub) |
| Requirement | TECH_STACK section 11 (environment constraints), NFR-11 |

## Goal
Endpoint security (App Control) on the developer's laptop blocks the Flutter engine executables, so `flutter build` and `flutter test` cannot run locally. Builds, tests, and APKs are produced on GitHub's servers.

## Functionality
- The `.github/workflows/android.yml` workflow runs on:
  - push to `main`
  - pull request
  - manual (`workflow_dispatch`, the **Run workflow** button in the Actions tab)
- Steps: `flutter pub get` → `flutter analyze` → `flutter test` → `flutter build apk --release --split-per-abi` → show APK sizes → upload artifact.
- The `moments-apk-<run number>` artifact contains:
  - `app-arm64-v8a-release.apk` — for almost all modern Android phones
  - `app-armeabi-v7a-release.apk` — for old 32-bit phones
- Artifacts are kept for 14 days.
- Older runs on the same branch are cancelled automatically when there is a new push.

## Technical design
| Item | Value |
|---|---|
| Runner | `ubuntu-latest` |
| Java | Temurin 21 (Gradle cache) — Android Gradle Plugin lint needs JDK 21 (`List.removeLast`) |
| Flutter | 3.50.2 stable via `subosito/flutter-action` v2.23.0 (cache enabled) |
| Actions | `checkout` v7.0.1, `setup-java` v6.3.0, `upload-artifact` v7.0.2 — all Node 24 runtime; **pinned to commit SHAs** (version comment next to them) |
| Token permissions | `permissions: contents: read` (least privilege) |
| Signing | Release uses the debug key (see `build.gradle.kts`) — can be installed directly, **not yet** for the Play Store |

## How to use
1. Push to GitHub (done by the repo owner).
2. Open the repo → **Actions** tab → the latest "Android build" run.
3. Once green, download the artifact at the bottom of the run page → extract the ZIP.
4. Send `app-arm64-v8a-release.apk` to the phone → open it → allow "Install unknown apps" → install.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Release APK, not debug | Realistic size (minify + shrink), production-like performance |
| Split per ABI | Smaller APKs; only the arm64 one needs downloading |
| Temporary debug signing | No release keystore yet; the keystore will later be stored in GitHub Secrets, not in the repo |

## How to verify
- The workflow run is green; the "APK sizes" step log shows the APK sizes.
- The APK installs and opens on the phone.

## Follow-up
- Release keystore via GitHub Secrets + `.aab` build for the Play Store.
- iOS job (macOS runner) when the iOS phase starts.

## Fix history
| Date | Problem | Fix |
|---|---|---|
| 2026-12-08 | The first run failed at `lintVitalAnalyzeRelease` (`image_picker_android`, `camera_android_camerax`): `NoSuchMethodError: java.util.List.removeLast()` — lint ran on JDK 17, while that method only exists from Java 21 | CI uses Temurin **JDK 21** (same as the dev machine) |
| 2026-12-08 | Warning: Node.js 20 deprecated (`checkout@v4`, `setup-java@v4`, `upload-artifact@v4`), `setup-java v4` no longer updated | Upgraded to the latest versions (Node 24), pinned to commit SHAs so tags cannot be silently replaced (supply-chain), `permissions: contents: read` |
