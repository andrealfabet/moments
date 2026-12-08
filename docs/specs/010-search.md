# 010 — Search

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | FR-06 (search by moment name, tag and text), NFR-01 (offline), NFR-07 (instant results) |

## Goal
Find any moment quickly by its name, by a tag, or by something written on its diary page — fully offline.

## Scope
**In:** search screen, moment-name + diary-text search, tag search, match highlighting, text snippet.

**Out:** search by date range or location, recent searches, full-text ranking (FTS).

## Functionality
- Home header → **search icon** → search screen with the keyboard open.
- Typing searches after a 200 ms pause; Enter searches immediately; **Clear** (×) resets.
- Results:
  - **Tags** — chips "name · count" for tags containing the query (the query is normalized like a tag, e.g. "Bali Trip" → `bali-trip`). Tap → tag detail.
  - **Moments** — moments whose **name** or **diary-page text** contains the query (case-insensitive), newest first. Each row: cover thumbnail, name, "date · n items", and — when the match is in the diary text — a two-line snippet around the match. Matches are shown in **bold**. Tap → moment detail.
- Empty query → short hint; no results → `No results for "…"`.

## Technical design

### Data
| Change | Detail |
|---|---|
| SQLite **v5** | `ALTER TABLE moments ADD COLUMN notes_text TEXT` |
| Backfill | On upgrade from v4, `notes_text` is computed for every moment that has a diary page |
| Maintenance | `saveNotes()` and `mergeMoments()` update `notes_text` together with `notes` |
| `notesPlainText(json)` | `lib/data/notes_text.dart` — joins the text of text elements, skips template placeholders and other element types; `null` when there is no text |

### Queries
- `momentSummaries(search:)` — `WHERE name_key LIKE ? OR lower(notes_text) LIKE ?` (both `%query%`).
- `tagSummaries(search:)` — `WHERE t.name LIKE ?` with the normalized tag.
- User input is escaped (`escapeLike`: `%`, `_`, `\`) and passed as SQL parameters with `ESCAPE '\'` — no SQL injection, no accidental wildcards.

### Files
| File | Content |
|---|---|
| `lib/features/search/search_screen.dart` | Search UI, `textSnippet`, `highlight` |
| `lib/features/home/home_screen.dart` | Search icon in the header |
| `lib/data/repository.dart` | `search` parameter on summaries, `escapeLike`, `notes_text` updates |
| `lib/data/database.dart` | Schema v5 + backfill |
| `lib/data/notes_text.dart` | Plain-text extraction from diary-page JSON |
| `lib/data/models.dart` | `Moment.notesText` |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Plain-text column instead of searching the JSON | The JSON contains keys and coordinates; searching it would give false matches |
| `LIKE` instead of FTS5 | Simple, enough for thousands of moments, no extra build complexity |
| Placeholders excluded | Template hints ("Moment title") are not user content |

## How to verify
- CI: `test/search_test.dart` (plain-text extraction, LIKE escaping, snippet, highlight).
- Manual:
  1. Write "sunset at the beach" on a diary page → Home → Search → type "beach" → the moment appears with a snippet, "beach" in bold.
  2. Type part of a moment name → it appears even without diary text.
  3. Type "bali trip" → tag `bali-trip` appears as a chip.
  4. Type "%" or "_" → no crash, only literal matches.
  5. Upgrade from a previous build with existing diary pages → their text is searchable right away (backfill).
