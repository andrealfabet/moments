# 014 — Sticky Notes: Color, Swipe Actions, Delete Keeps Media; Capture Button

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-04, FR-07, Open Question 30 (approved) |
| Feedback | F-15, F-16, F-17, F-18, F-24, F-25 |
| Design | Canvas: App screens row 6 (+ dark note color sheet on Dark theme), capture button (OpenMoji camera) |

## Functionality
- **Centered bullet** on sticky notes.
- **Note color**: long-press a note → sheet "Note color" with 8 paper colors (Yellow, Pink, Blue, Green, Lilac, Peach, Mint, Paper) and **Reset to automatic** (cycling yellow → pink → blue → green). Dark mode uses dimmed paper versions; text and bullet stay ink.
- **Swipe a note left or right** → **Lock** (or **Unlock**) and **Delete** buttons on the revealed side; snaps open past 60 px; one note open at a time; tap to close.
> Superseded by [spec 021](021-unsorted-moment.md): a deleted moment's items now move into the **Unsorted** moment on Home instead of a "No moment" group in Tags (feedback F-28).

- **Delete moment** (swipe, or the moment detail menu): confirmation "Delete moment?"; only the moment and its diary page are deleted — its photos, videos, files and tags **stay** and appear in **Tags** under **"No moment"**. Plays the black-hole animation (spec 017), then "Moment deleted · photos kept in Tags".
- **Locked moments** (spec 015): note shows a lock icon and "<date> · Locked"; grid tile hides the cover behind a lock placeholder.
- **Capture button**: the OpenMoji **camera** emoji (U+1F4F7) on a 72 px paper circle (#FCFBF8) with a soft shadow; same in light and dark theme. (Replaced the option C ring after feedback F-25.)

| Note color | Light | Dark |
|---|---|---|
| Yellow | #FFF1B8 | #EFE3A6 |
| Pink | #FFE1E6 | #EFD2D8 |
| Blue | #DCE8FF | #CDDAF0 |
| Green | #DDF3E4 | #CDE3D4 |
| Lilac | #E9E1FF | #DAD2F0 |
| Peach | #FFE4CC | #F0D6BF |
| Mint | #D7F5EC | #C9E6DD |
| Paper | #F3F2EE | #E4E2DC |

## Technical design
| File | Change |
|---|---|
| `lib/data/database.dart` | Schema **v6**: `moments.note_color` + PIN lock columns (spec 015) |
| `lib/data/models.dart` | `Moment.noteColor`, `Moment.locked` |
| `lib/data/repository.dart` | `setNoteColor`, `deleteMomentKeepMedia` (media → `moment_id NULL`), `mediaByTag` groups moment-less media as "No moment" (`noMomentId = -1`) |
| `lib/features/home/home_screen.dart` | Centered bullet, swipe actions, delete flow, lock display, `openMoment` |
| `lib/features/home/note_colors.dart`, `note_color_sheet.dart` | Note palette + picker |
| `lib/widgets/capture_button.dart` | Capture button with the OpenMoji camera |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Deleted moment's media become "No moment" | Owner wants photos and tags kept (F-18); Tags is where they stay findable |
| Swipe actions on the list layout only | Sticky notes are the list layout; grid tiles keep tap-to-open |
| OpenMoji camera on a paper circle | Owner preferred the friendly camera emoji over the ring (F-25); the paper circle keeps a clear 72 px tap target |

## How to verify
1. List layout: bullets centered. Long-press a note → pick Lilac → note turns lilac; Reset → automatic color.
2. Swipe a note left (and right) → Lock / Delete appear; tap the note → closes.
3. Delete → dialog → confirm → animation → note gone; Tags → the photos are under "No moment".
4. Dark mode: note colors dimmed, text readable; camera button on its paper circle.

## Fix history
| Date | Change | Reason |
|---|---|---|
| 2026-12-08 | Capture button: Chrome-style ring (option C) → OpenMoji camera on a paper circle | Owner feedback F-25: the ring looked bad |
