# Tech Specs

One document per work task. Numbered sequentially.

| No | Task | Status |
|---|---|---|
| [000](000-project-scaffold.md) | Flutter project scaffold | Done |
| [001](001-android-app-icon.md) | Android app icon & splash | Done (build not yet verified) |
| [002](002-capture-flow-and-browsing.md) | Capture flow, draft, Group by Moment & Tag | Done (build & tests not yet verified) |
| [003](003-ci-android-build.md) | Android CI build on GitHub Actions | Done (active after push) |
| [004](004-moment-first-and-edit.md) | Flow B, add media to a moment, edit moment | Done (build & tests via CI) |
| [005](005-diary-page-canvas.md) | Diary page (a): free canvas, photos & text | Done (build & tests via CI) |
| [006](006-diary-stickers-drawing.md) | Diary page (b): stickers & doodles | Done (build & tests via CI) |
| [007](007-diary-voice-note.md) | Diary page (c): voice note | Done (build & tests via CI) |
| [008](008-diary-templates-export.md) | Diary page (d): template carousel & export | Done (build & tests via CI) |
| [009](009-moment-list-layouts.md) | Moments tab: grid or sticky-note list | Done (build & tests via CI) |
| [010](010-search.md) | Search: moments, tags, diary text | Done (build & tests via CI) |
| [011](011-dark-theme-dim.md) | Dark theme "Dim", sticker tiles, paper sticky notes | Done (build & tests via CI) |
| [012](012-diary-rotate-mirror-colors.md) | Diary: two-finger rotate anywhere, mirror, 30-color palette | Done (build & tests via CI) |
| [013](013-openmoji-stickers.md) | OpenMoji sticker library: picker, search, skin tones, credits | Done (build & tests via CI) |
| [014](014-sticky-notes-delete-capture.md) | Sticky notes: color, swipe, delete keeps media; capture button | Done (build & tests via CI) |
| [015](015-moment-lock-pin.md) | Lock a moment with a 6-digit PIN, lockout, auto-delete | Done (build & tests via CI) |
| [016](016-tag-filter-multiselect.md) | Moment detail: tag filter, multi-select delete | Done (build & tests via CI) |
| [017](017-black-hole-animation.md) | Black-hole delete animation | Done (build & tests via CI) |
| [018](018-phone-camera-capture.md) | Capture with the phone's camera app (in-app camera removed) | Done (build & tests via CI) |
| [019](019-release-signing.md) | Release signing key (updates keep the data) | Done (active once secrets are set) |
| [020](020-offline-backup-restore.md) | Offline backup & restore (encrypted file), Settings, reminder | Done (build & tests via CI) |
| [021](021-unsorted-moment.md) | Unsorted moment: deleted moments' items, delete with unused tags | Superseded by 022 (code still active until 022 ships) |
| [022](022-gallery-references-and-tagging.md) | Gallery references (no copies), Gallery tab with tagging & search; Unsorted and Tags tab removed | Design approved, docs done — code not started |

## Template
```markdown
# NNN — Task Title

| Item | Value |
|---|---|
| Date | yyyy-mm-dd |
| Status | Done / In progress |
| Requirement | FR-xx, NFR-xx |

## Goal
## Scope (included / not included)
## Functionality (detailed behavior)
## Technical design (files, data, flow)
## Decisions & rationale
## How to verify
## Notes / follow-up work
```
