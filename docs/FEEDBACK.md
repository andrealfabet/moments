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
| F-14 | 2026-12-08 | Take all sticker assets from flaticon.com/stickers into the app → owner chose **OpenMoji** (openmoji.org/library) instead, the whole library | Chat | Flaticon not possible (terms forbid bulk download/redistribution). **OpenMoji 17.0.0**, CC BY-SA 4.0: all 4,495 color SVGs (2,465 base + 2,030 skin-tone variants; +~5 MB app size), categories, search, long-press skin tones, Credits screen | Done | Spec 013, Canvas: App screens row 5, Dark theme |
| F-15 | 2026-12-08 | Home sticky notes: bullet should be vertically centered on the note | Chat | Center bullet vertically | Done | Spec 014, Canvas: App screens rows 6–8 |
| F-16 | 2026-12-08 | Long-press a sticky note to choose its color | Chat | Per-moment note color (8 paper colors + Auto) | Done | Spec 014, Canvas: App screens rows 6–8 |
| F-17 | 2026-12-08 | Swipe a sticky note left/right to reveal Delete and Lock | Chat | Swipe actions on notes (list layout) | Done | Spec 014, Canvas: App screens rows 6–8 |
| F-18 | 2026-12-08 | Delete removes only the moment; photos and tags stay; show a confirmation | Chat | Confirmation dialog; media kept under "No moment" in Tags | Done | Spec 014, Canvas: App screens rows 6–8 |
| F-19 | 2026-12-08 | Lock a moment with a 6-digit PIN; show a lock icon | Chat | Per-moment PIN (stored hashed), lock icon on note/tile | Done | Spec 015, Canvas: App screens rows 6–8 |
| F-20 | 2026-12-08 | Wrong PIN 3× within 1 minute → growing wait (30 s, 45 s, 1 min…) until the locked moment is deleted automatically with a notice | Chat | Lockout 30 s → 45 s → 60 s, then automatic deletion incl. photos; locked photos hidden from Tags/Search | Done | Spec 015, Canvas: App screens rows 6–8 |
| F-21 | 2026-12-08 | Moment detail: tapping tags filters the photos; none selected = all | Chat | Multi-select tag filter (any of the selected tags) | Done | Spec 016, Canvas: App screens rows 6–8 |
| F-22 | 2026-12-08 | Long-press photo/file/video → checkboxes to delete several | Chat | Selection mode with checkboxes + delete | Done | Spec 016, Canvas: App screens rows 6–8 |
| F-23 | 2026-12-08 | Delete animation: the screen is sucked into a black hole at the top-right corner, like cloth being pulled | Chat | Black-hole warp animation (GPU shader) on delete | Done | Spec 017, Canvas: App screens rows 6–8 |
| F-24 | 2026-12-08 | Capture button like the Chrome logo: transparent center, ring with a gradient in the moments logo colors | Chat | Option C chosen: red / ink / sand ring | Done | Spec 014 (option C), Canvas: App screens rows 6–8 |
| F-25 | 2026-12-08 | The ring capture button looks bad — use the OpenMoji "camera" emoji instead | Chat | OpenMoji camera (1F4F7) on a 72 px paper circle with a soft shadow; ring removed | Done | Spec 014, Canvas: App screens |
| F-26 | 2026-12-09 | Use the phone's own camera app (e.g. Infinix Note 50 Pro AI camera) instead of only the in-app camera | Chat | Option A chosen: the in-app camera is removed; Photo / Video open the phone's camera app, one shot per launch, collected in the draft | Done | Spec 018, Canvas: App screens "Capture", Dark theme "Dark — Capture" |
| F-27 | 2026-12-09 | Backup so that after uninstalling and reinstalling, a restore brings back all moments, tags and photos; Google Sign-In backup postponed | Chat | Offline encrypted backup file (database + media) saved where the user chooses; restore on a fresh install; decided: password always required, Merge or Replace when data exists, reminder after 14 days, release signing key first (separate task) | Done | Specs 019, 020; Canvas: App screens "Backup" boards, Dark theme backup boards |
| F-28 | 2026-12-09 | Deleting a moment that has items moves them into one "Unsorted" moment (created once, reused after); deleting that moment deletes its items and only the tags no other item uses | Chat | Owner accepted all recommendations: "Unsorted" is a system moment pinned first on Home (grey paper, no date; no rename, lock, diary page or capture target), removed when empty; a moment without items is deleted outright; automatic PIN-lockout deletion still deletes everything; existing "No moment" items move into Unsorted on upgrade; Merge restore joins Unsorted | Done | Spec 021; Canvas: App screens "Unsorted" boards, Dark theme Unsorted boards |
