# 006 — Diary Page (b): Stickers & Doodles

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & tests via CI |
| Requirement | FR-11.2 (stickers, doodles), FR-11.4 (self-made stickers — manual cutout) |

## Goal
Make the diary page more expressive: add stickers (built-in or self-made from photos) and doodle with a finger.

## Scope
**Included**
- 14 built-in stickers, drawn in code.
- Self-made stickers: cut an object out of a photo with a lasso (manual), white outline option, saved in the "Mine" collection.
- Doodle mode: 6 colors, 3 thicknesses, remove the last stroke; the result becomes one element that can be moved/rotated/resized.

**Not included**
- **Automatic** cutout (object detection) — waiting on the Open Question 25 decision (ML Kit needs a model download via Play Services vs a bundled model that increases app size).
- Flaticon sticker packs — the mechanism is ready (see Follow-up), assets & attribution not yet chosen.
- Per-point eraser; deleting self-made stickers from the collection via the UI.

## Functionality

### Stickers
- Page toolbar → **Sticker** → sheet:
  - **Mine**: self-made stickers (newest first).
  - **Built-in**: heart, star, sun, cloud, sparkle, flower, smile, check, arrow, circle, speech bubble, red tape, blue tape, dotted tape.
  - **Cut out from photo** → choose a moment photo → cutout screen.
- The sticker is pasted in the center of the visible screen (30 % width, tape 50 %), and can then be manipulated like other elements (move, size, rotate, layer, duplicate, delete).

### Make a sticker from a photo (`sticker_cutout_screen.dart`)
1. The photo is shown in full (decoded at a maximum of 1024 px to stay light).
2. Circle the object with a single finger stroke → the area outside the selection is darkened.
3. **White outline** (on by default) adds a white edge like a real sticker.
4. **Save** → a transparent PNG is created with `dart:ui` (offline), saved in `stickers/`, and pasted onto the page right away. **Redo** to draw again.

### Doodles
- Toolbar → **Draw** → drawing mode (scrolling & selection paused).
- Color row (6) + **Thin/Medium/Thick** + **Undo stroke** (last stroke) + **Cancel** + **Done**.
- Strokes are smoothed with quadratic curves; points that are too close together (< 1.5 px) are skipped to keep the data small.
- **Done** → all strokes from that session become **one doodle element** sized to its drawing area; it can be moved/rotated/resized and the stroke thickness scales along with it.

## Technical design

### Data
| Place | Change |
|---|---|
| SQLite **v2** | New table `stickers (id, path, created_at)`; `onUpgrade` migration from v1 |
| Files | New folder `<app documents>/stickers/` containing PNGs |
| `PageElement` | New types `sticker` (`sticker`: `b:<id>` built-in / `c:<id>` self-made, `aspect`) and `drawing` (`aspect`, `strokes`) |
| `DrawStroke` | `c` (color), `w` (thickness relative to element width), `p` (flat x,y array relative to element width, rounded to 4 decimals) |

Example:
```json
{"type":"sticker","sticker":"b:heart","aspect":1,"x":0.3,"y":0.5,"w":0.3,"rot":0.1}
{"type":"drawing","aspect":0.42,"x":0.5,"y":1.1,"w":0.6,"rot":0,
 "strokes":[{"c":"red","w":0.03,"p":[0.05,0.1,0.2,0.15,0.4,0.3]}]}
```
- Unknown element types are read as text (no crash) — safe for older app versions.

### Files
| File | Contents |
|---|---|
| `lib/features/diary/stickers.dart` | Built-in sticker pack (`BuiltinSticker`, `BuiltinStickerPainter`) |
| `lib/features/diary/sticker_cutout_screen.dart` | Lasso cutout screen + PNG rendering |
| `lib/features/diary/diary_sheets.dart` | `showStickerSheet`, `StickerChoice` |
| `lib/features/diary/page_elements.dart` | Sticker & doodle rendering, `DrawingPainter` |
| `lib/features/diary/page_model.dart` | New types & fields, `DrawStroke` |
| `lib/features/diary/diary_page_screen.dart` | Sticker/Draw buttons, drawing mode, `_DrawToolbar` |
| `lib/data/database.dart`, `repository.dart`, `models.dart` | Schema v2, `customStickers`, `addSticker`, `deleteSticker`, `CustomSticker` |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Built-in stickers drawn in code | 0 KB of assets, sharp at every size, colors match the brand palette (NFR-11) |
| Manual cutout first | 100 % offline with no extra dependencies/models; automatic waits on the size vs internet decision |
| Doodle = one element per session | Can be moved/rotated like a pasted item; simple per-session undo |
| Doodle coordinates relative to element width | Thickness & shape scale when the element is resized |

## How to verify
- CI: `test/page_model_test.dart` (sticker & doodle round-trip, size, unknown type).
- Manual:
  1. Diary page → Sticker → Heart → appears, rotate & enlarge.
  2. Sticker → Blue tape → stick it on a photo's corner.
  3. Sticker → Cut out from photo → choose a photo → circle a face → Save → the sticker appears; open the sheet again → it is in "Mine".
  4. Draw → choose red, Thick → draw a circle → Undo stroke → draw again → Done → drag the doodle, enlarge it.
  5. Close & reopen the page → everything is saved.

## Follow-up
- Flaticon sticker pack: add PNG/SVG to `assets/stickers/<pack>/`, register them as `a:<pack>/<file>` references, and add a credits page (attribution required).
- Automatic cutout (after Open Question 25 is decided).
