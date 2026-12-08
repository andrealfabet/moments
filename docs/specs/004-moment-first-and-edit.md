# 004 — Flow B (Moment-first), Add Media to a Moment, Edit Moment

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & tests via CI |
| Requirement | 5.2 Flow B, 5.4 Adding media to a moment, FR-02 (tags per media item), FR-03 (edit moment, cover, merge) |

## Goal
Complete the ways of creating and managing moments: create a moment first, add media to an existing moment, change the name/date (with a merge option), choose a cover, and change tags per media item.

## Scope
**Included**
- Flow B from Home ("New moment").
- "Add media" in moment detail.
- Edit moment name + date; merge when it clashes with another moment.
- Set as cover; edit tags per media item (from the viewer).
- A `TagEditor` component reused in every tag input.

**Not included**
- Reordering media, moving media to another moment, splitting a moment.
- Non-media file attachments.

## Functionality

### Flow B — New moment (`features/moment/new_moment_screen.dart`)
1. Home → **New moment** button (top right).
2. Form: **Moment name** (required), **Moment date** (default today, date picker), **Tags** (required, min. 1).
3. If the name + date already exist → info: media will be added to that moment.
4. **Continue to camera** → Capture screen (the form is replaced by Capture). Label "To: Name — date" at the top.
5. Repeated capture/gallery → **Done** → saved immediately (no tag/moment step) → Home, then the moment detail opens + snackbar.
- The new moment is created **when the media is saved**, so a cancelled form does not leave an empty moment behind.

### Add media to an existing moment (5.4)
1. Moment detail → **Add media** → Capture with the label "To: Name — date".
2. **Done** → Tag step, **pre-filled with the tags of the moment's most recent media item** (can be changed).
3. **Save** → back to moment detail + snackbar "n items added".

### Existing draft when starting Flow B / Add media
Dialog "You have an unsaved draft": **Cancel** | **Discard** | **Include** (the old draft also goes into the target moment).

### Edit moment (`features/moment/edit_moment_screen.dart`)
- Moment detail menu → **Edit moment**: change the name and date. The Save button is only enabled when something has changed.
- If the new name + date are already used by another moment → **Merge** dialog: all media is moved to that moment, this moment is deleted, then the target moment's detail is opened.

### Viewer (`features/media/media_viewer_screen.dart`)
- **Tag** icon → bottom sheet to edit this item's tags (min. 1 tag).
- Menu: **Set as cover** (photos only), **Delete**.

## Technical design
| File | Change |
|---|---|
| `lib/widgets/tag_editor.dart` | New: `TagEditor` + `TagEditorController` (chips, normalized input, suggestions, "Create tag") |
| `lib/features/capture/capture_flow.dart` | New: `CaptureTarget` (null / existing / newMoment), `openCapture`, `finishCaptureFlow`, draft dialog |
| `lib/features/capture/capture_screen.dart` | `target` parameter; Done logic per target type; destination label in the top bar |
| `lib/features/capture/tag_step_screen.dart` | Uses `TagEditor`; `initialTags`; saves directly when `targetMomentId` is set |
| `lib/features/capture/moment_step_screen.dart` | Uses `finishCaptureFlow` |
| `lib/features/moment/new_moment_screen.dart` | New: Flow B form |
| `lib/features/moment/edit_moment_screen.dart` | New: edit + merge |
| `lib/features/media/media_tags_sheet.dart` | New: per-media tag bottom sheet |
| `lib/features/moment/moment_detail_screen.dart` | Add media button, Edit moment menu |
| `lib/features/home/home_screen.dart` | New moment button |

### Repository (new)
| Method | Function |
|---|---|
| `findMoment(name, date)` | Find a moment by name (case-insensitive) + date |
| `lastTagsOfMoment(id)` | Tags of the most recent media item in the moment |
| `tagsOfMedia(id)` / `setMediaTags(id, tags)` | Read / replace one media item's tags; orphan tags are cleaned up |
| `updateMoment(id, name, date)` | Change name/date; throws `MomentConflict` on a clash |
| `mergeMoments(fromId, intoId)` | Move all media, delete the source moment, keep the cover |
| `setCover(momentId, mediaId)` | Set the cover |

### Navigation
- The Capture route is named `capture`. `finishCaptureFlow` closes all screens above it including Capture, so the user returns to the screen they came from (Home or Moment detail); for Flow B the new moment's detail is opened.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Flow B moment created on save | No empty moment if the user cancels |
| One active draft, with a dialog on conflict | Matches decision 5.3; prevents an old draft from being silently saved to the wrong moment |
| Name + date clash → offer merge | Moment identity = name + date; two identical moments must not exist |
| Default tags = tags of the most recent media item | Matches 5.4; saves input |

## How to verify
1. Home → New moment → "Dinner", tag `food` → camera → 2 photos → Done → moment detail opens, 2 items.
2. Detail → Add media → 1 photo → Done → tags pre-filled with `food` → Save → 3 items.
3. Edit moment → change the name to another moment's name on the same date → Merge → the target moment's detail contains all media.
4. Viewer → Tag → add `family` → the Tags tab shows `family`.
5. Viewer → Set as cover → the card on Home uses that photo.
6. Take a photo via the record button then close (draft) → New moment → the draft dialog appears.
