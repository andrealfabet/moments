# 011 — Dark Theme "Dim"

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | Design guideline 7 (light & dark mode), Open Question 27 (approved) |
| Feedback | F-07, F-08 (docs/FEEDBACK.md) |
| Design | Canvas page **Dark theme** |

## Goal
Make dark mode comfortable and readable: not near-black, every sticker visible, sticky notes readable.

## Problems (from device testing)
1. The app felt too dark (#121212 background).
2. Ink-colored stickers (sparkle, arrow, cloud outline, speech bubble) disappeared on the dark sticker sheet.
3. Dark sticky notes (#3A3420 …) sank into the background; the light bullet looked out of place.

## Functionality
- **Dim palette** for dark mode (light mode unchanged):

  | Token | Before | Dim |
  |---|---|---|
  | Background | #121212 | **#1C1B19** |
  | Surface (sheets, cards) | #1C1B1A | **#262522** |
  | Raised surface | — | **#302E2B** |
  | Text | #F3F2EE | **#F0EDE7** |
  | Muted text | #A19D95 | **#ABA69D** |
  | Line | #2C2A27 | **#3A3835** |
  | Accent | #FF4D2E | #FF4D2E |

- **Sticker picker**: every sticker (built-in and custom) sits on a paper tile (#FCFBF8, radius 12) in both themes, so all stickers are visible on any background.
- **Sticky-note list** in dark mode: notes stay **paper** — dimmed pastels #EFE3A6 / #EFD2D8 / #CDDAF0 / #CDE3D4 — with ink text (#141414), muted #5E5A53 and an ink bullet; same shadow as light mode.
- **Diary editor** desk color in dark mode = Dim background (#1C1B19) instead of #0D0D0D. The paper itself stays #FCFBF8.

## Technical design
| File | Change |
|---|---|
| `lib/theme.dart` | New dark tokens (`darkBackground`, `darkSurface`, `darkRaised`, `darkText`, `darkMuted`, `darkLine`), `pagePaper`, `lightDesk`; `surfaceContainerHigh` uses the raised color in dark |
| `lib/features/home/home_screen.dart` | Dark note colors → dimmed paper; ink text/bullet in both themes |
| `lib/features/diary/diary_sheets.dart` | Sticker cells on paper tiles |
| `lib/features/diary/diary_page_screen.dart` | Desk colors from theme tokens |
| `lib/features/diary/page_elements.dart` | `pagePaper` from theme |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Warm charcoal instead of near-black | Less harsh, surfaces and edges stay visible (owner feedback) |
| Paper tiles for stickers | Stickers are designed for paper; tiles guarantee contrast in any theme |
| Sticky notes stay paper in dark | Same metaphor as the diary page; ink text is always readable |

## How to verify
1. Phone in dark mode → Home: background is warm charcoal, not black.
2. Moments → list layout: notes are pastel paper with dark text and a dark bullet.
3. Diary page → Sticker: every sticker visible on its paper tile (check sparkle, arrow, cloud, speech bubble).
4. Diary page: the area around the paper matches the app background.
5. Light mode: unchanged except sticker tiles.
