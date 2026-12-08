# 018 — Capture with the Phone's Camera App

| Item | Value |
|---|---|
| Date | 2026-12-09 |
| Status | Done (code, `flutter analyze` clean); build and tests via CI |
| Requirement | FR-01, 5.1 Step 2, 5.3 |
| Feedback | F-26 (option A) |
| Design | Canvas: App screens "Capture" + "Capture, empty draft"; Dark theme "Dark — Capture" |

## Goal
Use the phone's own camera app (for example the Infinix Note 50 Pro AI Camera) instead of the built-in camera preview, so the owner gets the phone's camera features, AI modes and image processing.

## Scope
**Included:** new Capture screen without a camera preview; Photo / Video open the phone's camera app; gallery pick; draft grid; recovery of a shot when Android stops the app while the camera app is open; `camera` package removed.
**Not included:** batch shooting inside the camera app (Android returns one shot per launch); iOS permission texts (`NSCameraUsageDescription`, still open in TECH_STACK §8).

## Functionality
- Capture screen follows the app theme (light / dark), no longer black.
- Header: close (X) — the draft is kept; title **Capture**; subtitle "To: Name — date" (Flow B / existing moment) or "Opens your phone's camera app."
- Draft grid, 3 columns, oldest first; each item has a remove (×) badge.
- Empty draft: hint text "Take photos and videos with your phone's camera app, or pick them from your gallery. They collect here until you tap Done."
- Three OpenMoji buttons on paper circles, with labels:
  - **Gallery** (🖼 U+1F5BC, 56 px) — Photo Picker, multi-select, files copied into the draft.
  - **Photo** (📷 U+1F4F7, 72 px, same as the Home button) — opens the camera app for one photo.
  - **Video** (📹 U+1F4F9, 56 px) — opens the camera app for one video.
- After the camera app returns a shot it is moved into app storage as a draft item. Cancelled in the camera app → nothing is added.
- Buttons fade and are inactive while the camera app or picker is open.
- **Done (n)** (full-width filled button) → Tag step, or saved directly in Flow B — unchanged from specs 002 / 004.
- No camera app on the phone → message "No camera app found on this phone."; other failures → "The camera app could not be opened."
- **Recovery:** if Android stops moments while the camera app is open (low memory), the next start of Home collects the shot into the draft and shows "1 item from the camera added to your draft"; the draft banner offers Resume.

## Technical design
| Item | Detail |
|---|---|
| `lib/features/capture/capture_screen.dart` | Rewritten: `ImagePicker.pickImage/pickVideo(source: ImageSource.camera)` (Android `ACTION_IMAGE_CAPTURE` / `ACTION_VIDEO_CAPTURE`), `pickMultipleMedia()` for the gallery; draft grid; no lifecycle observer |
| `lib/features/capture/capture_flow.dart` | `recoverLostCaptures()` — `ImagePicker.retrieveLostData()` (Android only), adds the files as drafts (moved) |
| `lib/features/home/home_screen.dart` | Calls `recoverLostCaptures()` once in `initState`, shows a message when items were recovered |
| `lib/widgets/capture_button.dart` | New `EmojiCircleButton` (OpenMoji on a paper circle, faded when inactive); `CaptureButton` uses it |
| `android/app/src/main/AndroidManifest.xml` | `<queries>` for `IMAGE_CAPTURE` and `VIDEO_CAPTURE` (Android 11+ package visibility) |
| `pubspec.yaml` | `camera` removed (and its transitive `camera_*`, `stream_transform`) |
| Permissions | `CAMERA` no longer declared — the camera app holds it. `RECORD_AUDIO` stays for voice notes (`record`) |
| Quality | No `imageQuality` / `maxWidth`: the camera app's file is kept as is |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Option A: replace the in-app camera (not both, not a setting) | Owner's choice; one way to capture, smaller app, one permission fewer |
| `image_picker` camera source instead of a custom intent | Already a dependency; handles the FileProvider output file, camera availability and lost-data recovery |
| One shot per launch | Android's capture intents return a single result; the draft grid makes repeated shots quick enough |
| Recover lost shots on Home | After Android stops the process the app restarts on Home, not on Capture |

## How to verify
1. Home → camera button → Capture (empty hint, Done inactive).
2. Photo → the phone's camera app opens (Infinix: AI Camera) → shoot → ✓ → back in moments, 1 item in the grid.
3. Video → record → ✓ → a video tile with a play icon.
4. Gallery → pick 2 → 4 items; remove one with × → 3.
5. Done (3) → Tag step → Moment step → saved.
6. Flow B (New moment → Continue to camera) → Photo → Done → saved directly.
7. Dark mode: screen uses the dark theme; buttons stay on paper circles.
8. Note: some phones limit modes when their camera app is opened by another app — check which AI features the Infinix camera keeps.

## Fix history
| Date | Problem | Fix |
|---|---|---|
| — | — | — |
