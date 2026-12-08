# 000 — Flutter Project Scaffold

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done |
| Requirement | Section 11 (Platform & Technology), NFR-11 |

## Goal
Set up the Flutter project for Android (primary) and iOS (prepared), with a lightweight build configuration.

## Scope
- Included: `flutter create`, base dependencies, Gradle configuration, font, git.
- Not included: app features.

## Technical design
- Command: `flutter create --org com.momentsdiary --project-name moments --platforms android,ios --empty .`
- Dependencies added: `camera`, `image_picker`, `sqflite`, `path_provider`, `path`, `video_player`, `intl` (details in [TECH_STACK.md](../TECH_STACK.md)).
- `android/app/build.gradle.kts`:
  - `minSdk = 26`
  - release: `isMinifyEnabled = true`, `isShrinkResources = true`
- Font: `assets/fonts/SpaceGrotesk-Variable.ttf` (+ OFL license) from the Google Fonts repository.
- Git: `main`, remote `origin` from `.env.local` (`REPO`). `.gitignore` adds `.env`, `.env.*`, `*.local`.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| `--empty` template | Does not bring in unused sample code |
| minSdk 26 | Full vector icon, no legacy PNGs → smaller APK |
| Only Space Grotesk bundled | Body text uses the system font → saves size |

## How to verify
- `flutter pub get` succeeds.
- `git check-ignore .env.local` returns the path (file is ignored).
