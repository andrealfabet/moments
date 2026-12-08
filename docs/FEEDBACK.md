# Feedback Log — moments

Every piece of feedback is recorded here (docs/WORKFLOW.md, step 0): what was said, what we decided, and where it landed.

| Status | Meaning |
|---|---|
| Open | Recorded, not yet designed |
| Proposed | Design proposal on the canvas, waiting for approval |
| Approved | Approved, being implemented |
| Done | Shipped in code, docs and canvas updated |
| Declined | Not doing it (reason in the row) |

| ID | Date | Feedback (summary) | Source | Decision / outcome | Status | Links |
|---|---|---|---|---|---|---|
| F-01 | 2026-12-08 | Likes logo directions A and C, but wants a clear philosophy | Chat | Three A + C variants with stated meaning | Done | Canvas: Brand |
| F-02 | 2026-12-08 | Option 2 is good but does not read as a book | Chat | Book variants; final logo **Book 1 — diary with a ribbon** | Done | Spec 001, Canvas: Brand |
| F-03 | 2026-12-08 | Moments list should offer grid (thumbnails) or list (simple sticky-note bullets) | Test build | Layout toggle, remembered | Done | Spec 009 |
| F-04 | 2026-12-08 | Switch app and all docs to English | Chat | App UI, docs, specs, comments in English | Done | Commit 489aacd |
| F-05 | 2026-12-08 | Iterate on design instead of code + waiting for builds | Chat | Design canvas with app screens; design-first workflow | Done | docs/WORKFLOW.md, Canvas: App screens |
| F-06 | 2026-12-08 | Show color palette, stickers and frames in the design | Chat | Design system page (colors & type, stickers, elements, templates) | Done | Canvas: Design system |
| F-07 | 2026-12-08 | Dark mode: some stickers invisible, sticky-note bullet looks bad, app too dark | Device | Dark theme **"Dim"**: warm charcoal palette, stickers on paper tiles, sticky notes stay paper | Done | Spec 011, Canvas: Dark theme |
| F-08 | 2026-12-08 | Dark sticky notes on the device sink into the background — not as designed | Device screenshot | Fixed by F-07 (paper notes with ink text and bullet) | Done | Spec 011 |
| F-09 | 2026-12-08 | Small stickers are hard to rotate; rotate with two fingers anywhere on the canvas while an item is active | Device | Page-wide two-finger rotate/scale for the selected item | Done | Spec 012 |
| F-10 | 2026-12-08 | Add mirror duplicate for stickers and drawings | Chat | **Mirror** and **Mirror copy** | Done | Spec 012 |
| F-11 | 2026-12-08 | Richer color palette, not always the same few colors | Chat | 30-color palette + 6 recent colors for text and pen | Done | Spec 012 |
| F-12 | 2026-12-08 | CI warnings: Node.js 20 actions deprecated | CI log | Upgraded actions, pinned to SHAs, read-only token | Done | Spec 003 |
| F-13 | 2026-12-08 | Record all feedback; every design/function change updates docs and the canvas; remove outdated boards so the canvas shows the latest version only | Chat | This log + WORKFLOW rules; canvas cleaned up | Done | docs/WORKFLOW.md |
| F-14 | 2026-12-08 | Take all sticker assets from flaticon.com/stickers into the app | Chat | Bulk download is not allowed (Flaticon terms forbid scraping/redistribution; free assets need per-asset attribution; many are Premium). Options: (1) owner picks free stickers manually + in-app Credits page, (2) Flaticon Premium/API license, (3) open-licensed packs (e.g. OpenMoji CC BY-SA, Noto Emoji Apache 2.0). App support for asset sticker packs can be built once a source is chosen | Open | Spec 006 (follow-up) |
