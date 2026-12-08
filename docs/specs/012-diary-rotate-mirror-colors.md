# 012 — Diary: Two-Finger Rotate Anywhere, Mirror, Richer Colors

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-11.2, FR-11.3, Open Question 28 (approved) |
| Feedback | F-09, F-10, F-11 (docs/FEEDBACK.md) |
| Design | Canvas page **App screens**, row 4 |

## Goal
Make editing small items easy and give more creative freedom with mirroring and a wider color choice.

## Functionality

### Two-finger rotate & resize anywhere
- While an item is selected, a two-finger pinch/twist **anywhere on the page** rotates and resizes that item — no need to touch the item itself (tiny stickers were hard to grab).
- A gesture that starts **on** the item still moves it with one finger and rotates/resizes it with two.
- Adding or lifting a finger mid-gesture re-anchors the gesture, so the item no longer jumps when the second finger lands.
- Rotation still snaps to 0° / 90° / 180° / 270° within ±3°. Tap on empty paper still deselects. The page does not scroll while something is selected.

### Mirror
- For **stickers** and **drawings**, the toolbar adds:
  - **Mirror** — flips the item horizontally (highlighted when flipped).
  - **Mirror copy** — inserts a flipped copy right next to the item (to the left if there is no room on the right) and selects it.
- Exports include mirrored items exactly as shown.

### Richer colors
- **Color** sheet (text color and pen color share it):
  - **Recent** — the 6 most recently used colors.
  - **All colors** — 30 colors in 5 rows: neutrals · reds/pinks · oranges/yellows/browns · greens · blues/purples.
- **Draw mode** toolbar shows the 6 recent colors and a rainbow **More colors** button that opens the sheet.
- Picking a color moves it to the front of the recent list; the list is remembered across sessions.

| Row | Colors |
|---|---|
| Neutrals | Ink #141414, Charcoal #4A4743, Grey #6B6862, Stone #A8A39A, Sand #D9D5CC, White #FFFFFF |
| Reds / pinks | Rec red #FF4D2E, Red #E53935, Berry #C2185B, Rose #F06292, Blush #F4A6B7, Petal #FFD1DC |
| Oranges / yellows / browns | Orange #FB8C00, Amber #FFB300, Sun #FDD835, Butter #FFF1A8, Cocoa #8D6E63, Coffee #5D4037 |
| Greens | Forest #2E7D5B, Green #43A047, Lime #7CB342, Mint #A5D6A7, Teal #00897B, Aqua #4DB6AC |
| Blues / purples | Cobalt #2F4BFF, Blue #1E88E5, Sky #4FC3F7, Indigo #3949AB, Violet #7E57C2, Lilac #B39DDB |

## Technical design
| File | Change |
|---|---|
| `lib/features/diary/page_model.dart` | `colorPalette` (30 `PaletteColor`), `defaultRecentColors`, `colorFromKey()` (hex or legacy name), `pushRecentColor()`, `PageElement.flipX` (`fx` in JSON) |
| `lib/features/diary/page_elements.dart` | Stroke color via `colorFromKey` |
| `lib/features/diary/diary_sheets.dart` | New `showColorSheet(current:, recent:)` with Recent + All colors |
| `lib/features/diary/diary_page_screen.dart` | Page-level two-finger scale/rotate for the selected item, pointer-count re-anchoring, `_mirror`, `_mirrorCopy`, `Transform.flip` rendering, recent colors (`settings` key `diary.recent_colors`), draw toolbar with recent colors + More colors |

### Data compatibility
- Colors are now stored as `#RRGGBB`. Pages saved before still use names (`ink`, `red`, …) and render the same through `colorFromKey`.
- `fx` is written only when an item is mirrored; older pages load unchanged.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Page-wide gesture only rotates/scales (no move) | Moving from far away would feel detached; moving stays a direct drag on the item |
| Mirror only for stickers and drawings | Requested scope; mirrored photos/text are rarely wanted |
| Curated 30 colors instead of a free color wheel | Richer choice while keeping the minimal, coherent look; no extra dependency |
| Shared recent list for text and pen | One mental model; fast access to the colors in use |

## How to verify
- CI: `test/palette_mirror_test.dart` (palette size/uniqueness, hex + legacy colors, recent list, `fx` round-trip).
- Manual:
  1. Add a small heart sticker → select it → put two fingers on an empty part of the page → twist and pinch → the heart rotates and resizes.
  2. Start a two-finger gesture on the heart → it moves and rotates without jumping when the second finger lands.
  3. Select an arrow sticker → **Mirror** → flipped; **Mirror copy** → flipped copy appears beside it, selected.
  4. Draw something → select the drawing → **Mirror copy** → symmetric doodle.
  5. Select text → **Color** → sheet shows Recent + 30 colors → pick Teal → text turns teal; Teal is first in Recent.
  6. **Draw** → toolbar shows recent colors incl. Teal; rainbow button opens the sheet.
  7. Open an older page with red text → still red.
