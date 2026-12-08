# 008 — Diary Page (d): Templates (Carousel) & Image Export

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & tests via CI |
| Requirement | FR-11.1 (template mode), FR-11.7 (export), FR-11.8 (templates via carousel) |

## Goal
Help users start decorating a page quickly with ready-made layouts, and save/share the diary page as an image.

## Scope
**Included:** 6 templates, a carousel picker with real previews, photo slots & placeholder text, replace photo, full PNG export, save to gallery, share sheet.

**Not included:** user-made templates, PDF export, per-screen split export (proposal in FR-11.7).

## Functionality

### Templates
- Opened from the **Choose template** button on an empty page, or the **Template** toolbar button at any time.
- Carousel sheet: swipe left-right, the center card slightly larger, the template name below; tap a card or **Use this template**.
- Empty page → the template is placed at the top. Page with content → the template is **added below** the existing content (does not overwrite) and the page automatically scrolls there.
- List:
  | Template | Contents |
  |---|---|
  | One photo + story | 1 large photo slot, title, story |
  | 3-photo collage | 1 wide photo + 2 tilted square photos, note |
  | Polaroid | 1 tilted photo + red tape + caption |
  | Side by side | 2 portrait photos, note |
  | Photo + checklist | 1 photo, title, 3 checklist items |
  | Text only | Large title + writing area |
- **Photo slots** (photos without media) are shown in gray with a "Tap to choose a photo" icon → tap → choose a moment photo → the slot is filled, the slot shape stays (photo cropped to cover).
- **Placeholder text** is shown faded → tap → empty editor; once filled it becomes normal text. If left empty, the placeholder remains.
- All template elements remain free elements: they can be moved, rotated, deleted, etc. (template = starting point, not a locked mode).
- A filled photo can be replaced: select the photo → **Replace photo** toolbar button.

### Export
- The **Export** icon (app bar) is enabled when the page is not empty.
- Selection & draw mode are closed first, then the entire paper (not just the visible part) is rendered to **one long PNG**:
  - width 1440 px (max. 4× screen width),
  - height capped at 12,000 px (scale reduced for very long pages).
- Export sheet: preview + **Save** (gallery, album "moments") + **Share** (system share sheet).
- File name: `moments-<moment-name>.png`.

## Technical design
| File | Contents |
|---|---|
| `lib/features/diary/templates.dart` | `PageTemplate`, 6 templates (element builder functions with new ids) |
| `lib/features/diary/template_sheet.dart` | `PageView` carousel (viewportFraction 0.68) with previews using `PageElementView` |
| `lib/features/diary/page_export.dart` | `renderPagePng` (`RepaintBoundary.toImage`), Save/Share sheet |
| `lib/features/diary/page_model.dart` | `placeholder` field (`ph` in JSON), `contentBottom()` |
| `lib/features/diary/page_elements.dart` | Empty photo slot, faded placeholder text |
| `lib/features/diary/diary_page_screen.dart` | Template/Export/Replace photo buttons, slot filling, `RepaintBoundary` around the paper |
| `android/app/src/main/AndroidManifest.xml` | `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="29"` (Android 8–10 only) |

### New dependencies
| Package | Function |
|---|---|
| `gal` ^3.0.1 | Save images to the gallery (MediaStore; no permission on Android 11+) |
| `share_plus` ^13.3.1 | System share sheet |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Template = ordinary starting elements | Meets FR-11.1 (a template can become free) without two separate editor modes |
| Templates added below, not overwriting | No user content is lost |
| Carousel preview uses the same renderer | What you see = what you get |
| PNG 1440 px wide, max. 12,000 px tall | Sharp for sharing, safe from memory/texture size limits |
| Paper stays light | Consistent export results in light/dark mode |

## How to verify
- CI: `test/templates_test.dart` (6 templates, new ids on every build, slots without media, placeholder round-trip, `contentBottom`).
- Manual:
  1. Empty page → Choose template → swipe the carousel → Polaroid → Use.
  2. Tap a photo slot → choose a photo → filled. Tap "Photo caption" → write → normal text.
  3. Template toolbar → 3-photo collage → added below, the page scrolls automatically.
  4. Select a photo → Replace photo → the photo changes, the shape stays.
  5. Export → full preview without selection lines → Save → it is in the gallery album "moments" → Share → the share sheet appears.

## Fix history
| Date | Problem | Fix |
|---|---|---|
| 2026-12-08 | CI release build failed in `:app:processReleaseMainManifest`: the app declares `WRITE_EXTERNAL_STORAGE` with `maxSdkVersion="29"`, `camera_android_camerax` declares it with `28` → manifest merger conflict | `tools:replace="android:maxSdkVersion"` on the app's permission (keeps 29 so saving to the gallery works on Android 10) |
