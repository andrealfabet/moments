# 005 — Diary Page (a): Free Canvas with Photos & Text

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & tests via CI |
| Requirement | FR-11.1 (free mode), FR-11.2 (photos, text), FR-11.3 (manipulation, undo/redo, autosave), FR-11.6 (storage, extending page) |

## Goal
Every moment has one **diary page**: a blank, screen-wide canvas that extends downward, where the user pastes photos from that moment and writes text at any position.

## Scope
**Included:** photo & text elements, select/move/resize/rotate, layer order, duplicate, delete, undo/redo, autosave, extending page.

**Not included (next parts)**
- (b) Stickers (built-in + cutout) and freehand doodles.
- (c) Voice notes.
- (d) Templates (carousel) and image export.
- Per-word rich text (bold/color mid-sentence) — styles currently apply per text box.
- Video on the page; auto-scroll when dragging an element to the screen edge.
- Page text search (FR-06) — `DiaryPageData.plainText` is already prepared.

## Functionality

### Entry
Moment detail → **Diary page** card ("Still empty…" or "n elements").

### Canvas
- Light paper `#FCFBF8` with a thin shadow on a "desk" background; stays light in dark mode (like real paper).
- Width = screen width − 32 px. Height = max(1.4 × width, screen height, lowest element + ½ width) → **extends automatically** when an element is dragged downward.
- Elements beyond the paper edge are clipped (like a book page).

### Adding elements (bottom toolbar, no selection)
- **Photo** → sheet with this moment's photos → tap one → pasted in the center of the visible screen, 62 % width, with a white frame.
- **Text** → write-text sheet → pasted in the center of the screen, 80 % width.

### Selection & manipulation
- Tap an element → selected (red outline + handle at the bottom-right corner). Tap empty paper / **Done** → deselect.
- While an element is selected, page scrolling is paused so gestures don't conflict.
- 1-finger drag = move. 2 fingers = resize + rotate. Corner handle (1 finger) = resize + rotate around the center point.
- Rotation "snaps" to 0°/90°/180°/270° when within ±3°.
- Text size grows/shrinks along with the box width.
- Tap already-selected text → edit its content. Content cleared → element deleted.

### Contextual toolbar
| Element | Actions |
|---|---|
| Text | Edit, Size (S/M/L/XL cycling), Color (6 colors), Bold, Align (left/center/right), Font (Regular/Heading) |
| Photo | Frame (on/off) |
| All | Front, Back, Duplicate, Delete |

### Undo / redo & autosave
- **Undo** / **Redo** icons in the app bar; maximum 50 steps. One gesture = one step.
- Every change is saved automatically 0.5 seconds after it stops; unsaved changes are flushed when the screen is closed.

## Technical design

### Files
| File | Contents |
|---|---|
| `lib/features/diary/page_model.dart` | `DiaryPageData`, `PageElement`, color palette, size presets, `elementSize`, `pageHeight` |
| `lib/features/diary/page_elements.dart` | `PageElementView` (renders photo/text), `imageAspect` |
| `lib/features/diary/diary_sheets.dart` | Write-text, choose-photo, choose-color sheets |
| `lib/features/diary/diary_page_screen.dart` | Canvas editor, gestures, toolbar, history, autosave |
| `lib/features/moment/moment_detail_screen.dart` | "Diary page" card |
| `lib/data/models.dart`, `repository.dart` | `Moment.notes`, `saveNotes()` |

### Storage format (`moments.notes`, JSON)
```json
{
  "v": 1,
  "elements": [
    {"id":"…","type":"photo","x":0.5,"y":0.4,"w":0.62,"rot":0,"mediaId":12,"aspect":1.33,"frame":true},
    {"id":"…","type":"text","x":0.5,"y":0.9,"w":0.8,"rot":0.05,"text":"…","size":0.05,"color":"ink","bold":false,"align":"left","font":"sans"}
  ]
}
```
- All coordinates & sizes are in **page-width units** (x 0–1, y 0–∞) → identical layout on every screen size.
- Array order = layer order (last = frontmost).
- An empty page is stored as `NULL`.
- Photos whose media has been deleted are dropped when the page is opened.

### Size & performance
- Text is measured with `TextPainter` using the same style as rendering and `TextScaler.noScaling` (the page is not changed by the system font size setting).
- Photo aspect ratio is read by decoding a 32 px version (`ResizeImage`) — cheap.
- Photos on the canvas are decoded at their display size, rounded to multiples of 160 px so they aren't re-decoded every frame while being resized (NFR-13).

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Store in the `moments.notes` column, not a separate `NotePage` table | One page per moment (user decision); no schema migration; deleted together with the moment |
| Units relative to page width | The page looks exactly the same on different phones & is ready for export |
| Text style per box (not yet per word) | Enough for writing & decorating; full rich text can follow without changing the format (new fields) |
| Scroll paused while something is selected | Element drag/zoom gestures don't conflict with scrolling |
| Corner handle as a separate overlay | No gesture conflict with the element; reachable with 1 finger (44 px target) |
| Paper stays light in dark mode | Paper metaphor; consistent text colors for future export |

## How to verify
- CI: `flutter analyze`, `flutter test` (`test/page_model_test.dart`: JSON round-trip, photo size, page height).
- Manual:
  1. Moment detail → Diary page → Photo → choose → a framed photo appears.
  2. Drag, pinch-rotate with 2 fingers, pull the corner handle.
  3. Text → "First day" → Size, Color red, Heading, Align center.
  4. Drag the photo far down → the page extends; Done → scroll down.
  5. Undo a few times then Redo.
  6. Go back and open again → everything is saved; the card shows the element count.
  7. Delete a photo used on the page from the viewer → open the page → that photo element is gone.
