# 002 — Capture Flow (Flow A), Draft, Group by Moment & Tag

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); `flutter test` & build pending — Flutter engine executables blocked by endpoint security |
| Requirement | FR-01, FR-02, FR-03, FR-04, FR-05, FR-07 (partial), FR-08, 5.1 Flow A, 5.3 Draft, NFR-01, NFR-13 |

## Goal
The first core feature: users can take photos/videos repeatedly, give tags and a moment once for the whole batch, then browse the results per moment and per tag. All offline.

## Scope
**Included**
- SQLite database (schema v1) + repository.
- Screens: Home, Capture, Tag step, Moment step, Moment detail, Tag detail, Photo/video viewer.
- A capture session draft that survives the app being closed.
- Delete media and delete moment.

**Not included (next tasks)**
- Flow B (Moment-first) and adding media to an existing moment.
- Non-media file attachments (PDF, documents) → needs `file_picker`.
- Notes / diary page (FR-11), search (FR-06), backup (FR-09/10).
- Edit moment name/date, choose cover, reorder, edit tags per media item.

## Functionality

### Home (`features/home/home_screen.dart`)
- Header: logo + "moments" wordmark.
- Text tabs **Moments | Tags** (underline indicator).
- **Moments:** list of cards — 4:3 cover, name, "date · n items"; sorted by newest moment date.
- **Tags:** 2-column grid — thumbnail, tag name, item count; sorted by most recently used tag.
- **Draft banner** if there is a draft: "n items not saved yet" + **Resume** / **Discard** buttons (with confirmation).
- Round record button at the bottom center (thumb zone) → Capture screen.
- Simple text empty state.

### Capture (`features/capture/capture_screen.dart`)
> Superseded by [spec 018](018-phone-camera-capture.md): the in-app camera below was replaced by the phone's camera app (feedback F-26).

- Back camera, `ResolutionPreset.high`, preview fills the area (crop cover).
- **PHOTO / VIDEO** modes. Photo: tap the shutter. Video: tap to start/stop; red indicator + timer.
- **Repeated capture:** every result is immediately moved to app storage and recorded as a draft (`is_draft = 1`).
- Gallery button: pick multiple photos/videos (Photo Picker, no permission) → copied as drafts.
- Draft thumbnail strip (newest on the right) with a delete button per item.
- **Done (n)** → Tag step. The close button (X) returns to Home; the draft remains.
- Lifecycle: the camera is released when the app is inactive and reopened on return.
- Camera permission denied → message + gallery still usable.

### Tag step (`features/capture/tag_step_screen.dart`)
- Input is normalized **while typing**: lowercase, space → `-`, only `a-z0-9-`.
- Enter or tapping a suggestion → becomes a chip. Chips can be removed.
- Suggestions: empty query = recently used tags; with text = prefix match first, then contains, sorted by most frequently used.
- "Create tag "x"" appears if it doesn't exist yet.
- **Next** is enabled with at least 1 tag (text not yet entered is added too).

### Moment step (`features/capture/moment_step_screen.dart`)
- Free-text moment name input.
- Suggestions of existing moments, always with the date (subtitle "12 Dec 2026"); empty = recent moments.
- Picking a suggestion = the batch goes into that moment (check mark).
- New name → option "Create moment "x"" with the date defaulting to today, can **Change date**.
- Name + date the same as an existing moment → that moment is used automatically (no duplicate).
- **Save** → `commitDraft` transaction → back to Home + snackbar "n items saved to "x"".

### Moment detail (`features/moment/moment_detail_screen.dart`)
- Name, "date · n items", tag chips (tap → tag detail), 3-column grid.
- Menu: **Delete moment** (confirmation) — deletes the moment, media, files, and orphan tags.

### Tag detail (`features/tag/tag_detail_screen.dart`)
- Tag name, "n items · m moments".
- Media grouped by source moment (moment header is tappable).

### Viewer (`features/media/media_viewer_screen.dart`)
- Swipe left/right between items; photos can be zoomed (decoded at 2× screen width).
- Video: the player is created only when the video page is opened, tap to play/pause, the progress bar can be scrubbed.
- Delete item (confirmation); the moment cover is re-selected automatically.

## Technical design

### Files
| File | Contents |
|---|---|
| `lib/main.dart` | Init `en` date locale, lock portrait orientation |
| `lib/app.dart` | `MaterialApp`, light/dark theme, `showAppMessage` |
| `lib/theme.dart` | Palette & typography (Space Grotesk for headings) |
| `lib/core/tag_normalizer.dart` | `normalizeTag`, `normalizeTagWhileTyping` |
| `lib/core/dates.dart` | Date format `yyyy-MM-dd` ↔ "12 Dec 2026" |
| `lib/data/database.dart` | SQLite schema v1 |
| `lib/data/models.dart` | `Moment`, `MediaItem`, `MediaType`, `MomentSummary`, `TagSummary`, `MomentGroup` |
| `lib/data/repository.dart` | `MomentsRepository` (singleton) |
| `lib/widgets/brand_mark.dart` | Book 1 logo via `CustomPainter` |
| `lib/widgets/media_thumb.dart`, `media_grid.dart` | Memory-efficient thumbnails & grid |

### Repository API
| Method | Function |
|---|---|
| `addDraft(path, {type, move, originalName})` | Move/copy file to `media/`, insert `is_draft = 1` |
| `draftItems()`, `removeDraftItem()`, `discardDraft()` | Manage the draft |
| `commitDraft({tags, existingMomentId \| newMomentName + newMomentDate})` | One transaction: find/create moment, upsert tags, move the draft into the moment, tag relations, set cover |
| `suggestTags(query)`, `suggestMoments(query)` | Autocomplete suggestions |
| `momentSummaries()`, `tagSummaries()` | Home data |
| `moment()`, `mediaOfMoment()`, `tagsOfMoment()`, `mediaByTag()` | Detail data |
| `deleteMedia()`, `deleteMoment()` | Delete + clean up orphan tags + files |
| `revision` | `ValueNotifier<int>`, incremented on every change → screens reload |

### Data rules
- Moments are unique per `(name_key, moment_date)`; `name_key` = lowercased name.
- Cover = the moment's first photo (fallback: first media item); re-selected when the cover is deleted.
- Tags without media are deleted automatically.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| No state management library | Lightweight; `ValueNotifier` is enough at this scale |
| Plain SQL (`sqflite`) | No code generation, fast startup |
| Camera files **moved**, gallery files **copied** | Draft is safe; original gallery files are not modified |
| Video thumbnail = placeholder | Avoid frame decoding / an extra thumbnail package (NFR-13) |
| `ResolutionPreset.high` | Good enough quality, smaller files & memory than `max` |
| Portrait orientation | Focus on one layout, simpler |

## How to verify
- `flutter analyze` → no issues.
- `flutter test` → tag normalization tests pass.
- Manually on an Android phone:
  1. Record → take 3 photos + 1 video → close the app → open it again → the draft banner "4 items" appears.
  2. Resume → Done (4) → type `Bali Trip` → becomes `bali-trip` → Next.
  3. Name "Kuta Beach" → Save → the card appears on Home.
  4. Repeat with tag `bali-trip` → the tag suggestion appears; pick the moment "Kuta Beach" from the suggestions.
  5. Tags tab → `bali-trip` → media grouped per moment.
  6. Delete an item in the viewer, delete the moment from the menu.

## Follow-up
- Task 004: Flow B + add media to an existing moment + edit moment.
- Next task: Diary page (FR-11).
