# 009 — Moments Tab: Grid or Sticky-Note List

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-04 (Group by Moment view) — user feedback after the first test build |

## Goal
Let the user choose how moments are listed on Home:
- **Grid** — a visual overview with cover thumbnails.
- **List** — a calm, text-only list of simple sticky-note bullets, no images.

## Scope
**In:** layout toggle on the Moments tab, grid tiles, sticky-note list, the choice is remembered.

**Out:** sorting/grouping options (e.g. by month), layout choice for the Tags tab.

## Functionality
- An icon button on the right of the **Moments | Tags** switcher (only on the Moments tab):
  - in grid mode it shows a list icon — tooltip "Show as list";
  - in list mode it shows a grid icon — tooltip "Show as grid".
- **Grid (default):** 2 columns; each tile = cover thumbnail (rounded 12), moment name (1 line), "12 Dec 2026 · 3 items".
- **List:** each moment is a small sticky note:
  - pastel background cycling yellow → pink → blue → green (muted versions in dark mode),
  - slightly larger bottom-right corner radius (a hint of a peeled note), light shadow in light mode,
  - a round ink bullet, the moment name, and "date · n items" below it,
  - no images.
- Tapping a tile or note opens the moment detail.
- The chosen layout is saved and restored on the next app start.

## Technical design
| File | Change |
|---|---|
| `lib/data/database.dart` | Schema **v4**: table `settings (key TEXT PRIMARY KEY, value TEXT)` + migration |
| `lib/data/repository.dart` | `setting(key)`, `setSetting(key, value)` |
| `lib/features/home/home_screen.dart` | `MomentLayout { grid, list }`, toggle in `_ViewSwitcher` (`trailing`), `_MomentTile` (grid), `_MomentNote` (sticky note); the previous large single-column cards are replaced by the grid |

- Setting key: `home.moment_layout` = `grid` | `list`.
- Grid thumbnails keep using `MediaThumb`, which decodes images at tile size (NFR-13).

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Small `settings` table instead of a preferences package | No new dependency (NFR-11); reusable for future preferences |
| Grid as default | Photos are the hero of the app |
| Sticky-note list without images | User request: quick, text-first scanning; also the lightest view to render |

## How to verify
1. Home → Moments → grid with thumbnails.
2. Tap the list icon → sticky notes with bullets, colors cycle, no images.
3. Close and reopen the app → list layout is kept.
4. Switch to Tags → the toggle disappears.
5. Toggle dark mode → notes use muted colors and stay readable.
