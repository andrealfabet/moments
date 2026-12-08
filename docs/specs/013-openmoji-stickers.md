# 013 — OpenMoji Sticker Library

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-11.2 (stickers), Open Question 29 (approved) |
| Feedback | F-14 (docs/FEEDBACK.md) |
| Design | Canvas: App screens row 5 (picker, skin tones, credits), Dark theme (dark picker) |

## Goal
Offer the full **OpenMoji** library (open-source emoji, CC BY-SA 4.0) as diary stickers, easy to browse and search, with proper attribution.

## Scope
**In:** all OpenMoji 17.0.0 color SVGs bundled offline, new sticker picker (search, categories, recent), long-press skin tones, Credits screen, licenses page entries, repeatable import script.

**Out:** downloading new OpenMoji versions inside the app (the library ships with the app), black-line OpenMoji style, animated stickers.

## Functionality

### Sticker picker (diary page → Sticker)
- Tall sheet (86 % of the screen):
  - Header **Sticker** + **Cut out from photo**.
  - Search field "Search 4,486 stickers" — matches the start of words in the emoji name and tags ("cat" → cat face, not "intoxicated"); all typed words must match. Built-in stickers match by name. Max 240 results.
  - Category chips: **Recent · Mine · Built-in · Smileys · People · Animals · Food · Travel · Activities · Objects · Symbols · Flags · Extras**. Opens on **Recent** when there are recent stickers, otherwise **Smileys**.
  - 5-column grid; every sticker on a paper tile (#FCFBF8), so stickers stay visible in dark mode (spec 011).
  - Footer: "Emoji by OpenMoji · CC BY-SA 4.0 — Credits" → Credits screen.
- **Recent**: the last 24 stickers used (any source), remembered.
- **Skin tones**: the grid shows each emoji once (2,456 base emoji). Long-press a people emoji → a popover with the default and its skin-tone variants (5 for single people, more for couples/groups) → tap to paste.
- OpenMoji stickers are square and paste at 30 % of the page width; they behave like every other element (move, two-finger rotate, mirror, layers, export).

### Credits
- Credits screen: OpenMoji (CC BY-SA 4.0, openmoji.org), Space Grotesk (SIL OFL 1.1), built-in stickers & logo, and **View licenses** (Flutter license page).
- The license page also lists OpenMoji and Space Grotesk (registered at startup from bundled license files).

## Technical design

### Assets
| Path | Content |
|---|---|
| `assets/openmoji/<HEXCODE>.svg` | 4,495 OpenMoji color SVGs (whitespace/comments stripped): 14 MB raw, ~4.7 MB compressed in the APK |
| `assets/openmoji/index.json` | 244 KB: version, group ids, base items `[hexcode, annotation, group, tags]`, skin-tone `variants` per base |
| `assets/openmoji/LICENSE.txt` | Attribution + CC BY-SA 4.0 |

- Groups: OpenMoji `extras-openmoji` + `extras-unicode` → **Extras**; `component` (9 skin-tone swatches/hair parts) is not offered as stickers (files still bundled).
- Counts: 2,456 base emoji in the picker + 2,030 skin-tone variants = 4,486 stickers.

### Import tool
`python -I tool/openmoji_import.py <openmoji.json> <svg-color-dir> <version>` (from an OpenMoji GitHub release) regenerates the folder. Used with **17.0.0**.

### Code
| File | Change |
|---|---|
| `lib/features/diary/openmoji.dart` | `OpenMojiIndex` (load once from the bundle, groups, variants, word-prefix search), `openMojiAsset()`, group labels/titles |
| `lib/features/diary/diary_sheets.dart` | New sticker picker (`showStickerSheet(custom:, recent:)`), skin-tone popover, credits link |
| `lib/features/diary/page_elements.dart` | Renders `o:<hexcode>` stickers with `SvgPicture.asset` |
| `lib/features/diary/diary_page_screen.dart` | Recent stickers (`settings` key `diary.recent_stickers`, max 24), OpenMoji aspect 1 |
| `lib/features/about/credits_screen.dart` | Credits screen |
| `lib/main.dart` | Registers OpenMoji + Space Grotesk licenses |
| `pubspec.yaml` | `flutter_svg` ^2.5.1; assets `assets/openmoji/`, `assets/fonts/SpaceGrotesk-OFL.txt` |

Sticker reference formats: `b:<id>` built-in, `c:<id>` custom cutout, **`o:<HEXCODE>` OpenMoji**.

## Decisions & rationale
| Decision | Rationale |
|---|---|
| OpenMoji instead of Flaticon | Open license allows bundling; Flaticon terms forbid bulk download/redistribution (F-14) |
| Color SVG, bundled | Sharp at any size, works offline, ~4.7 MB vs 47 MB for 618 px PNGs |
| Skin tones behind long-press | Grid stays browsable (2,456 instead of 4,486 tiles) while every variant is available |
| Word-prefix search | Relevant results; substring search matched unrelated words |
| Credits screen + license page | Required by CC BY-SA 4.0; also expected by app stores |

## How to verify
- CI: `test/openmoji_test.dart` (index version and counts, every item/variant has an SVG, groups have labels, variants belong to base items, search behavior, license bundled).
- Manual:
  1. Diary page → Sticker → Smileys grid shows OpenMoji on paper tiles; scroll through categories.
  2. Search "cat" → cat stickers; "birthday cake" → 🎂.
  3. People → long-press 👋 → six tones → pick one → pasted on the page.
  4. Paste a few stickers → reopen picker → **Recent** shows them first.
  5. Rotate/resize an OpenMoji sticker with two fingers; Mirror; Export → sticker visible in the PNG.
  6. Footer → Credits → View licenses → OpenMoji and Space Grotesk listed.
  7. Dark mode: picker readable, stickers on paper tiles.
