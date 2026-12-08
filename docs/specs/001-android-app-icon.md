# 001 — Android App Icon & Splash

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code); build verification pending — Flutter engine executables blocked by endpoint security |
| Requirement | Section 11.1 (Brand & Icon Assets), Decision Log: final logo Book 1 |

## Goal
Install the final logo **"Book 1 — diary with a ribbon"** as the Android launcher icon and splash screen.

## Scope
- Included: adaptive icon (background, foreground, monochrome), splash for Android 8–11 and 12+.
- Not included: 512 px Play Store icon, feature graphic, notification icon, iOS icon (separate task).

## Technical design
| File | Contents |
|---|---|
| `res/mipmap-anydpi/ic_launcher.xml` | `<adaptive-icon>` with background, foreground, monochrome |
| `res/values/colors.xml` | `ic_launcher_background` & `ink` = `#141414`, `paper` = `#FAFAF8` |
| `res/drawable/ic_launcher_foreground.xml` | 108dp vector: stack of pages, red ribbon `#FF4D2E`, cover `#F3F2EE`, book spine, letter m |
| `res/drawable/ic_launcher_monochrome.xml` | Single-color line version for the Android 13+ themed icon |
| `res/drawable(-v21)/launch_background.xml` | Android 8–11 splash: ink background + centered foreground |
| `res/values(-night)-v31/styles.xml` | Android 12+ splash: `windowSplashScreenBackground` + `windowSplashScreenAnimatedIcon` |

- Logo coordinates were designed on a 0–100 canvas, then scaled by `0.72` and shifted (`translateX 15.19`, `translateY 18`) so the whole logo fits in the **66dp safe zone** of the 108dp canvas — not clipped by the launcher's circle/squircle mask.
- The `mipmap-*dpi` folders (Flutter's default PNGs) were removed because minSdk 26 uses the adaptive icon.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Full vector, no PNG | Sharp at every density, file size < 3 KB |
| Ink (dark) icon background | High contrast; the red ribbon stands out most on a dark background |
| Monochrome as lines | The themed icon system only uses alpha; a filled cover would hide the letter m |

## How to verify
- `flutter build apk --debug` succeeds.
- Install on a phone/emulator: the icon shows in the launcher (circle/squircle shape), the themed icon is active when "Themed icons" is turned on (Android 13+), the splash has a dark background with the logo.

## Notes / follow-up
- The 512 × 512 Play Store icon and the iOS icon need PNGs → made during release preparation.
