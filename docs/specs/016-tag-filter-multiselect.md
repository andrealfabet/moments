# 016 — Moment Detail: Tag Filter and Multi-Select Delete

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-03, FR-07, Open Question 30 (approved) |
| Feedback | F-21, F-22 |
| Design | Canvas: App screens row 7 (tag filter, multi-select) |

## Functionality
- **Tag filter**: tap tags in the moment detail to filter the media. Several tags = items with **any** of them. No tag selected = all items. Subtitle "<date> · 5 of 8 items · filtered". Long-press a tag → tag detail.
- **Multi-select**: long-press a photo, video or file → selection mode; tap to toggle; red check circles and outlines; top bar "<n> selected" with close and **Delete**. Delete → confirmation "Delete <n items>?" → black-hole animation (spec 017) → "<n items> deleted".
- **Moment menu**: Edit moment · Lock moment / Remove lock (spec 015) · Delete moment (keeps media, spec 014).

## Technical design
| File | Change |
|---|---|
| `lib/data/repository.dart` | `tagsByMediaOfMoment`, `deleteMediaItems` |
| `lib/features/moment/moment_detail_screen.dart` | Filter chips, selection mode, new menu |
| `lib/widgets/media_grid.dart` | Optional selection support (tap/long-press callbacks, check overlay); plain usage unchanged |

## How to verify
1. Moment with tags `bali-trip`, `beach` → tap `beach` → only beach items, subtitle shows "x of y"; tap again → all.
2. Long-press a photo → selection; select 3 → Delete → confirm → animation → items gone.
3. Back button in selection mode leaves selection, not the screen.
