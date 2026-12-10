# Requirement Document — moments

| Item | Value |
|---|---|
| Status | Draft v2.5 — under discussion |
| Created | 2026-12-08 |
| Last updated | 2026-12-09 |
| Owner | (fill in the product owner's name) |

> This document will keep being updated. The **Open Questions** and **Decision Log** sections are used to record what has / has not been decided.

---

## 1. Product Summary

**moments** is a **diary** app for capturing every moment we live through. When users come across something they want to preserve, they can take a photo/video straight from the camera or upload a file, then write what happened at that time in expressive **notes**.

The concept is like a **diary + photo album**: every moment keeps the story/context of what happened, not just the picture. Notes are a canvas-style diary page: users can paste photos anywhere, write, add stickers, doodle, and insert voice notes — like decorating a real diary book (see FR-11).

**Main differentiator from the smartphone's built-in gallery:** the built-in gallery shows photos as one flat timeline by date. This app groups media in **two ways**, and makes the whole gallery searchable by tag:

1. **Group by Moment** — a group defined by the user from the moment the picture is taken (e.g. "Mom's Birthday — 12 Dec 2026").
2. **Group by Tag** — a dynamic group formed automatically from the tags given to media (e.g. all media tagged `food`, across moments).
3. **Tag the whole phone gallery** — the default gallery only has albums and date order. In the **Gallery** tab every photo/video on the phone can be tagged and found again by tag; **search is the flagship feature** and stays simple. Nothing is copied: photos stay in the phone's gallery, moments keeps only references and tags (FR-12, spec 022).

## 2. Core Principles

1. **Offline-first** — all core features work without an internet connection.
2. **Data stored locally** on the user's device.
3. **Internet only for backup** — the only reason the app connects to the internet is the backup/restore feature (Google and/or Telegram). No analytics, ads, or third-party tracking.
4. **User privacy** — the data belongs to the user and is not sent to the app's own servers.
5. **Fast capture** — from opening the app to the moment being saved must be as short as possible.
6. **Minimalist design, expressive content** — the app UI is calm and minimalist; expression lives in the user's content (photos, videos, notes with stickers). Details in section 8.

## 3. Scope

### 3.1 In Scope (MVP — proposal)
- Moment capture: photos, videos, and files (camera + upload).
- Tags on media, with autocomplete from existing tags.
- Moments with name + date, with suggestions of existing moments.
- Group by Moment and Group by Tag views.
- **Gallery** tab (FR-12): tag every photo/video on the phone (one or many at once), search by tag/moment/album/date, group by Days, Months, Tags or Albums.
- Photos/videos are **references** to the phone's gallery, not copies (F-29). Gallery v1 = photos + videos only.
- Moment notes: a canvas-style diary page (template / free) containing photos, text, stickers, doodles, voice notes.
- Local storage (database + gallery references; app folder only for voice notes, stickers and legacy files).
- Offline backup & restore with an encrypted backup file (FR-09a, spec 020; format v2 in spec 022).

### 3.2 Next Phase Candidates
- Documents (PDF etc.) in Gallery via folder access (SAF) (F-29).
- On-device auto-tag suggestions (e.g. ML Kit) (F-29).
- Backup & restore via Google Sign-In (postponed — F-27).
- Backup to Telegram (needs discussion — see section 7.2).
- Additional features not yet mentioned (to be added).

### 3.3 Out of Scope
- Social features (public sharing, feed, likes, comments).
- An app-owned backend server.

---

## 4. Concepts & Data Structure

```
Moment (name + date)                Phone gallery (MediaStore)
 ├── Notes (rich text + sticker)          │ reference (no copy)
 ├── Metadata                             ▼
 └── Moment item (media) ──────────► Asset (photo / video)
      many-to-many via moment items       │  many-to-many
                                          ▼
                                     Tag (lowercase, unique)
```

| Entity | Main attributes | Rules |
|---|---|---|
| **Moment** | id, name, moment date, notes (rich text document, stored as JSON), cover media, created_at, updated_at | Unique identity = **name + date**. Same name with a different date = a different moment. Moment date defaults to `created_at` and can be changed by the user. Moments are **open-ended**: not limited to a time range, media can be added at any time. |
| **Asset** | id, source (gallery / app), gallery id, type (photo/video/file), file name, album, taken time, size, fingerprint, missing since | A **reference** to a photo/video in the phone's gallery (local index, metadata only, no pixels). Legacy `file` items stay app-owned. An asset deleted from the gallery shows as **Missing** in its moments (FR-12). |
| **Moment item** (`media`) | id, moment_id, asset_id, draft flag, order, caption (optional) | Links a moment to an asset. One asset can be in **several** moments (once per moment). Removing a moment item never deletes the gallery file (FR-07). |
| **Tag** | id, name | Always **lowercase**, trimmed, spaces replaced with `-` (dash). Tag names are unique. Every item saved through capture **must** have at least 1 tag; gallery photos may be untagged. A tag that no asset uses is deleted. |
| **AssetTag** | asset_id, tag_id | Tags belong to the **asset** (the photo), not to a moment item: the same tags everywhere. One asset can have many tags; one tag can be used by many assets. |
| **NotePage** | Stored as JSON in the `moments.notes` column (not a separate table): mode, template_id, elements | **One per moment.** Each element: type, x, y, width, height, rotation, layer order (z), data (text / media_id / sticker_id / stroke / audio). |
| **Sticker** | id, source (built-in / self-made), pack, name, asset path | Built-in stickers ship with the app; self-made stickers from cutouts are stored locally and can be reused. |
| **VoiceNote** | id, moment_id, audio path, duration, waveform | Stored locally, included in backup. |

**Two ways of grouping:**
- **Group by Moment** — static, set by the user at capture time. Suited to "events".
- **Group by Tag** — dynamic, across moments and the whole phone gallery (Gallery › Tags). Suited to "themes" (e.g. `family`, `food`, `cat`).

---

## 5. Main Flows

There are two entry points:
- **Flow A — Capture-first:** take the photo/video/file first, then set tags + moment.
- **Flow B — Moment-first:** create the moment first, then choose/take photos to put in it.

In both flows, **tags and a moment are required** before media is saved.

### 5.1 Flow A — Capture-first

```
[1] Open the app
      │
[2] Capture moment ── photo / video (camera) / choose file
      │            repeated capture: keep shooting until done
      │            all items go into one session (batch)
      │
      ▼  press "Done"
[3] Enter tags (REQUIRED) ── type manually, auto-lowercase, space → dash
      │                       suggestions of existing tags appear
      │                       more than one tag allowed
      │
[4] Choose / create moment (REQUIRED) ── type a new name, or
      │                            pick a suggestion of an existing moment
      │                            (always shown as "Name — Date")
      │
[5] Save ── tags + moment applied to ALL items in the batch at once
```

Goal: the user only has to enter tags and a moment **once** for all the photos/videos taken repeatedly in one session.

#### Step details (Flow A)

**Step 1 — Open the app**
- *(Proposal)* The app opens straight to the camera screen / a big capture button, so no moment is missed.

**Step 2 — Capture moment**
- Source: photo camera, video camera, or choose a file from the device.
- **Repeated capture:** the user can keep shooting/recording without being interrupted by any input. All results go into this session's batch.
- Show a small counter (e.g. "12 items") and a **Done** button to move on to the tag step.
- *(Proposal)* Before moving on, the user can review the batch and discard unwanted items.
- Shots are saved in the phone's gallery (`DCIM/Camera`); moments keeps only a reference, nothing is copied (FR-01, spec 022).

**Step 3 — Tags (required)**
- Manual text input.
- While typing, the app searches existing tags (prefix / contains match) and shows suggestions.
- Automatic normalization:
  - lowercase: `Food` → `food`
  - trim spaces at the start/end
  - spaces in the middle replaced with a dash: `Bali Trip` → `bali-trip`
  - *(Proposal)* consecutive spaces/dashes merged into one dash: `bali  trip` → `bali-trip`
  - allowed characters are **only** `a-z`, `0-9`, and `-`; other characters are rejected while typing (they do not enter the input)
  - *(Proposal)* leading/trailing dashes removed: `-food-` → `food`
- At least **1 tag**; the next button is disabled until there is a tag.
- New tags are created automatically if they don't exist yet.
- More than one tag can be entered (shown as chips).
- Tags entered here are applied to **all media in the capture session**; they can be changed per media item later.
- *(Proposal)* Show recently/most frequently used tags as quick picks.

**Step 4 — Moment (required)**
- The moment name is typed freely by the user.
- While typing, suggestions of existing moments appear, **always with the date**, for example:
  - `Bali Trip — 12 Dec 2026`
  - `Bali Trip — 3 Mar 2025`
- The date shown in a suggestion = **moment date**: by default the creation date (`created_at`), or the user-defined date if it has been changed.
- Picking a suggestion = all items in the batch are added to that moment.
- Typing a new name = a new moment is created, with the moment date defaulting to **today** (can be changed right then or later).
- If the name + date exactly match an existing moment, the app uses the existing moment (no duplicate is created).
- *(Proposal)* Before typing, show a few recent moments as quick picks.

**Step 5 — Save**
- Tags and moment are applied to **all items in the batch** at once.
- Data is stored locally, without internet.
- The moment's description/story can be added now or later from the moment detail page (so capture stays fast).

### 5.2 Flow B — Moment-first

```
[1] Home → "New moment"
      │
[2] Fill in moment name (REQUIRED) + date (default today, can be changed)
      │   + description/story (optional)
      │
[3] Fill in tags (REQUIRED) ── same rules as Flow A
      │
[4] Add media ── choose photos/videos/files from the gallery (multi-select)
      │              or open the camera (repeated capture)
      │
[5] Save ── tags applied to all added media
```

### 5.3 Capture Session Draft

- Every captured item is immediately saved locally as part of a **draft batch**, before tags and moment are filled in.
- If the app is closed, crashes, or the phone dies mid-session, the draft remains.
- When the app is opened again, the user is given a choice: **resume the draft** (continue capturing or fill in tags + moment) or **discard the draft**.
- Media in the draft does not appear in Group by Moment / Group by Tag until tags and moment are filled in.
- *(Proposal)* Only one active draft at a time.

### 5.4 Adding Media to an Existing Moment

- An existing moment can also be opened and have new media added (camera or gallery); the user is still asked for tags for that new batch of media (default: the last tags used in that moment, can be changed).

---

## 6. Functional Requirements

### FR-01 — Capture Media
- Take photos and record videos with the phone's own camera app (one shot per launch, collected in the draft — spec 018).
- Camera shots are saved in the phone's gallery under `DCIM/Camera` (like the phone's camera); the draft keeps a reference, not a copy (spec 022). Capture shows "Shots are saved in your phone's gallery (DCIM/Camera)."
- Choose photos/videos from the gallery with the **in-app picker** (same grid as the Gallery tab, album switch, numbered multi-select, **Add (n)**); it replaces the system Photo Picker, which only returns temporary copies, not gallery ids (spec 022). Needs gallery read permission (section 9).
- Discarding a capture draft removes only the draft links; photos already taken stay in the phone's gallery.
- Many items per capture session.
- *(Needs confirmation)* Record audio/voice notes?
- *(Needs confirmation)* Supported file types and size limit.

### FR-02 — Tagging
- As in Step 3 above.
- Tags belong to the **photo/video** (the gallery asset), not to a moment item: the same tags show everywhere, in every moment the photo is in and in Gallery (spec 022).
- Add/remove tags per item after saving, also in the photo viewer ("Tags" chips with × and **Add tag**).
- **Tag many at once**: bulk tagging sheet for a selection ("Tag 4 items"): tag on all = filled chip with ✓, on some = dashed chip ("family 2 of 4"); tap a tag = put it on all selected, tap a filled tag = take it off all (FR-12).
- Capture still requires ≥ 1 tag; photos tagged only in Gallery may stay untagged.
- *(Proposal)* Tag management page: rename, merge two tags, delete tag.

### FR-03 — Moments
- As in Step 4 above.
- Edit the moment's name, date, and notes (FR-11).
- Choose the cover photo and the order of media within the moment.
- *(Proposal)* Move media to another moment, merge two moments, split one moment.
- *(Proposal)* Caption per media item in addition to the moment's main story.

### FR-04 — Group by Moment View
- Home has **two tabs: Moments · Gallery** (spec 022). The Tags tab is removed (FR-05).
- Two layouts, toggled from the Moments tab and remembered (spec 009):
  - **Grid** (default): 2 columns of cover thumbnails with name and "date · n items".
  - **List**: simple sticky-note bullets (pastel notes, no images) with name and "date · n items".
- Sorted by moment date (newest on top).
- Moment detail page: all media + story + the tags used within it.

### FR-05 — Group by Tag View
- Now **Gallery › group by Tags** (spec 022); the separate Tags tab is removed.
- An "Untagged" card first (count + **Tag now**), then each tag as an "album": 2×2 mosaic of the latest 4 items, tag name, count.
- Opening a tag = **Tag detail**: "n items · m moments", items grouped by the (unlocked) moment they are in, and a last group **Gallery — Not in a moment** for tagged photos in no moment.
- Combining tags is done with Gallery search (each word narrows — FR-06).

### FR-06 — Search
- Search by moment name, tag, and text in notes.
- Implemented (spec 010): search screen from the Home header; case-insensitive "contains" match on moment names and diary-page text (snippet with highlighted match) and on tags. This header search stays on the **Moments** tab only.
- **Gallery search** (spec 022, the flagship): a big search field on the Gallery tab ("Search tags, moments, dates").
  - Words are split on spaces; each word matches by **prefix**, case-insensitive, against tag names, unlocked moment names, album names, month names ("dec", "december") and 4-digit years.
  - Words combine with **AND** (each word narrows the results); recognized words become typed tokens (tag / date / moment / album) with ×.
  - Start screen: recent searches (max 8) with counts, "Your tags" chips, shortcuts Untagged, Videos, This month.
  - Suggestions for the word being typed, grouped by Dates, Moments, Tags, Albums (up to 3 each, ranked by item count).
  - Results grouped by month with item count and sort; **Narrow down** chips = the top tags/moments that co-occur in the current result.
  - A locked moment's name, notes and diary text never appear in Gallery search or suggestions.

### FR-07 — Delete
Rewritten for spec 022 (F-29): moments works on **references only** and **never deletes a file from the phone's gallery**.
- **Remove from moment** (moment detail, multi-select): removes only the links. Dialog "Remove 3 items from this moment?" / "They stay in Gallery with their tags, and in your phone's gallery." / "Only this moment changes." — **Cancel** / **Remove**.
- **Delete moment**: deletes the moment, its diary page and voice notes; its photos stay in Gallery with their tags (and in the phone's gallery). Dialog: "\"Concert night\" and its diary page will be deleted. Its 4 photos stay in Gallery with their tags, and in your phone's gallery."
- The **Unsorted** moment (spec 021) is removed; the upgrade dissolves an existing Unsorted moment (its item links are removed; assets and tags stay).
- Gallery selection has no delete (Tag / Add to moment only).
- **Deleted in the phone's gallery** (detected by sync, FR-12): the photo is removed from all its tags at once; a tag no other item uses is deleted; in a moment it shows as a **Missing** item (dashed tile, "Missing"; subtitle "8 items · 2 missing"); a snackbar names the count and the removed tags. Missing item sheet: **Remove from moment** / **Keep as missing**.
- A photo moved to the gallery's **trash** counts as deleted (Missing). Restored from the trash, it comes back in its moments by itself, **without its tags**.
- The automatic deletion after too many wrong PINs (spec 015) deletes the moment and its links only; the photos stay in the phone's gallery.
- *(Proposal)* "Recently Deleted" / temporary trash.

### FR-08 — Local Storage
- Local database (SQLite) for Moment, Moment item, Asset, Tag, AssetTag.
- Photos and videos stay in the **phone's gallery**; the database keeps a local index of the gallery (metadata only, no pixels) and references to it — no duplicate copies (spec 022).
- The app's private folder holds only voice notes, custom stickers and legacy `file` items.
- One-time upgrade: existing app copies of photos/videos are **moved** (not copied) into the gallery album `Pictures/moments`; each app copy is deleted after the move is verified. Resumable if the app closes ("Moving photos to your gallery" screen).
- Data remains available without internet.

### FR-09a — Offline Backup File (spec 020)
- Settings → **Back up now**: one file `moments-backup-<date>.moments` with all moments, tags, diary pages, custom stickers, voice notes, note colors, settings and PINs, plus a **link** to each photo and video (with a fingerprint).
- **Backup format v2** (spec 022): photos and videos are **not** in the file; they stay in the phone's gallery and are protected by the gallery's own cloud backup (e.g. Google Photos). On restore, moments **re-matches** each link in the phone's gallery (same gallery id + file name + size, else file name + size + taken time, else file name + size); not found = **Missing**, keeping its tags. Result screen: "Found in your gallery 212 of 220"; missing items are found on a later start once restored to the gallery. A **Replace** restore keeps the phone's gallery index (it is not moments' data).
- Backup format v1 files (with media) can still be restored: their photos/videos are written into the gallery album `Pictures/moments`.
- Encrypted with a **backup password** (required, at least 8 characters, cannot be recovered): AES-256-GCM, key from PBKDF2-HMAC-SHA256.
- The user chooses where it is saved (Android file picker: Download, SD card, a cloud drive app). Files outside the app survive uninstalling.
- **Restore** from Settings or from the empty Home after a reinstall: pick the file, enter the password; the file is fully checked before anything changes.
- When the phone already has data: **Merge** (same name + date joined, identical files kept once) or **Replace** (everything on the phone is deleted first).
- Reminder on Home when the last backup is older than 14 days (Later = 7 days; can be turned off).
- No internet permission needed. Android Auto Backup is turned off.

### FR-09 — Backup & Restore via Google Sign-In (postponed)
- Google login is optional, not required to use the app.
- Back up database + media to the user's own Google Drive.
- Restore to a new device / after reinstalling.
- Details in section 7.1.

### FR-10 — Backup via Telegram (Draft, needs discussion)
- Details in section 7.2.

### FR-11 — Notes: Diary Page (Canvas)
Notes are the **diary page** of a moment — like sticking photos into a book and then doodling on and decorating it. **One notes page per moment.**

#### FR-11.1 Two page modes
| Mode | Description |
|---|---|
| **Template** | Ready-made layout: photo slots + text areas already arranged (e.g. 1 large photo + story, 3-photo collage, polaroid + caption). The user just fills in the slots. |
| **Free (Free Canvas)** | **Blank canvas** — the user can freely add anything and place it anywhere: photos, text, stickers, doodles, voice notes. |

- *(Proposal)* A template page can be converted to free mode (all elements become movable), but not the other way round.

#### FR-11.2 Elements that can be added to the page
| Element | Detail |
|---|---|
| **Photo / video** | Taken from that moment's media. Shown like a photo stuck into a book (optional: polaroid frame, tape/washi tape). |
| **Text** | Text box with rich text: bold, italic, underline, strikethrough, heading, list, checklist, quote, highlight / text color (30-color palette + 6 recent colors, shared with the pen — spec 012). |
| **Sticker** | From a built-in pack (offline) or a **self-made sticker** (FR-11.4). |
| **Doodle (drawing)** | Freehand drawing with finger/stylus: several pen types, colors, thicknesses, eraser. |
| **Voice note** | A voice recording shown as a **widget** (play button, duration, waveform) that can be played directly on the page (FR-11.5). |
| *(Proposal)* Diary elements | Timestamp, mood, weather, location. |

#### FR-11.3 Element manipulation (free mode)
- Drag, resize (pinch), and rotate every element. While an element is selected, a **two-finger pinch/twist anywhere on the page** rotates and resizes it (spec 012).
- **Mirror** and **Mirror copy** for stickers and drawings (spec 012).
- Set layer order: bring to front / send to back.
- Duplicate, delete, lock an element's position.
- Undo / redo.
- **Autosave** on every change; there is no save button.

#### FR-11.4 Self-made stickers (cutout)
- Users can make stickers by **cutting an object out of a photo** (e.g. a cat's face, food).
- Ways to cut out:
  - **Automatic** — detect the main object (subject segmentation) with a single tap.
  - **Manual** — lasso / draw a line around the object, as a fallback.
- Cutout results are saved to the personal sticker collection and can be reused in other moments.
- *(Proposal)* White outline option so it looks like a real sticker.
- **Technical note (offline):** automatic cutout must work **without internet**.
  - iOS: the system's built-in Vision / VisionKit (subject lifting), on-device.
  - Android: ML Kit Subject Segmentation uses a model that is **downloaded via Google Play Services** (needs internet once, and is not always available). Alternative: **bundle a segmentation model** in the app (e.g. TFLite) so it stays offline. Needs evaluation.

#### FR-11.5 Voice note
- Record voice directly from the notes page.
- The recording is shown as a widget that can be played directly (play/pause, duration, waveform), and can be moved like other elements.
- Audio files are stored locally alongside the moment's media and are included in backups.

#### FR-11.6 Page storage
- The page has a **fixed width** and **unlimited height**: the page extends downward to fit its content.
- Element position & size are stored **relative to the page width** (width unit = 1), not in pixels, so the layout is the same on phones of different sizes.
- Off-screen elements are not rendered (virtualization) so long pages stay light.

#### FR-11.7 Page export
- The diary page can be exported as an image (PNG/JPEG) to save to the gallery or share manually via the system share sheet.
- Long pages are exported whole as one long image. *(Proposal: option to split per screen.)*

#### FR-11.8 Templates
- Template choices are shown as a **carousel** (swipe left-right to see previews, tap to use).
- Initial list: 1 large photo + story, 3-photo collage, polaroid + caption, two photos side by side, photo + checklist, text-only page.
- The page is stored as a JSON document (list of elements + properties); the text inside it is indexed for search (FR-06).
- Runs fully offline.

### FR-12 — Gallery (spec 022, F-29)
The **Gallery** tab on Home shows every photo and video on the phone so they can be tagged and found again by tag. Nothing is copied: moments keeps a local index of the gallery and the tags.

#### FR-12.1 Screens
| Screen | Detail |
|---|---|
| **Allow access** | Shown before the permission is given: "Tag your whole gallery", 3 short points (tag any photo, find by tag, nothing is copied), note "If you allow only some photos, the Gallery tab shows only those.", button **Allow access**. |
| **Gallery grid** | Search field (FR-06); **Days · Tags · Albums** + sort button; 4-column edge-to-edge grid grouped by day; the day header shows that day's moment name(s) or the item count. Tagged tiles show a small pill with the tag count; videos show a play icon. |
| **Sort and group sheet** | Group by **Days**, **Months**, **Tags** (each tag as an album, Untagged first), **Albums** (folders on the phone, e.g. Camera, WhatsApp). Order: **Newest first** / **Oldest first**. Remembered in settings. |
| **Untagged** | Card first in group by Tags: "Untagged — n items without a tag" + **Tag now** (opens the untagged items). |
| **Tag detail** | See FR-05. |
| **Select** | Long-press selects; "n selected" + **Select day**; bottom bar **Tag** + **Add to moment**. No delete. |
| **Tag many at once** | Sheet "Tag n items" — see FR-02; same tag normalization and autocomplete as capture. |
| **Photo viewer** | Date/time title; panel with "Tags" (× and **Add tag**), "In moments" (unlocked moments, tap opens the moment), **Add to moment**; footer file name · album folder · size. |

#### FR-12.2 Sync and deletion detection
- First permission grant: full scan of the phone's gallery (metadata only), with progress on the Gallery tab.
- After that, **incremental** sync on app start, on resume and on gallery change events while the app is open (debounced). No background process.
- New and changed items are added to the index; items gone from the gallery (or in its trash) are handled as in FR-07 (tags removed, unused tags deleted, Missing in moments, one snackbar per sync).
- Android cannot notify a closed app: deletions made while moments is closed are detected at the next start/resume.

#### FR-12.3 Permission and partial access
- Gallery read permission is asked from **Allow access** (and from Capture › Gallery). If the user allows only some photos, the Gallery tab shows only those.
- Without the permission: Moments and capture keep working (own camera shots and moved items stay readable on Android 10+); the Gallery tab shows the access screen.

#### FR-12.4 Locked moments
- A locked moment's items still appear in the Gallery tab (they are in the phone's gallery anyway).
- A locked moment's name, notes and diary text never appear in Gallery search, suggestions, Tag detail groups or the viewer (shown as "In a locked moment").
- The lock (set PIN) screen says: "The PIN hides this moment inside moments only. Its photos and videos stay visible in your phone's gallery."

#### FR-12.5 Scope v1
- Photos and videos only. Documents (via folder access) and on-device auto-tag suggestions are next-phase candidates (section 3.2).

---

## 7. Backup Details (Discussion Material)

### 7.1 Option A — Google Drive (via Google Sign-In)
- Limited Drive scope:
  - `drive.appdata` — a hidden app-specific folder, or
  - `drive.file` — visible in the user's Drive, only files created by the app.
- Format: archive (e.g. ZIP) of database + media, or incremental per-file backup.
- Pros: 15 GB free quota, easy restore, official & stable API.
- Cons: requires OAuth app verification in Google Cloud Console for a public release.

### 7.2 Option B — Telegram

**B1. Telegram Bot API**
- The user creates a bot via @BotFather and enters the bot token + chat ID.
- Upload max **50 MB** per file; download (`getFile`) max **20 MB** per file → backup is split into chunks ≤ 20 MB.
- The app stores a `file_id` index for restore.
- Pros: relatively easy to implement. Cons: bot setup is technical for non-technical users.

**B2. Telegram Client API (MTProto / TDLib)**
- Phone number login, back up to **Saved Messages**, file limit 2 GB (4 GB Premium).
- Pros: natural UX, large limit. Cons: complex implementation, needs `api_id`/`api_hash`, ToS risk.

**Initial recommendation:**
1. Google Drive as the main backup (MVP).
2. Telegram as an advanced option, starting with B1 + chunking ≤ 20 MB.
3. Encrypt the backup on the device (e.g. AES-256 with a user passphrase) before sending it to any cloud.

---

## 8. Design Guidelines

Target: **minimalist, easy on the eyes, does not feel like "AI slop"/a generic template**, and an easy-to-use flow.

### 8.1 Principles
1. **Content is the hero.** Photos/videos take up the most space; the UI steps back.
2. **Few elements, lots of space.** Enough whitespace, without excessive stacked cards.
3. **One accent color.** Neutral palette (white/black/warm gray) + one accent color for the primary action.
4. **Typography as structure.** Hierarchy is built from font size & weight, not from excessive boxes, lines, and icons. Maximum 1–2 typefaces.
5. **Short flow.** Capture → tags → moment name → save, without unnecessary extra screens. Primary actions in the thumb zone (bottom of the screen).
6. **Consistent.** 8pt grid, uniform corner radius, icons from a single set.
7. **Light & dark mode** from the start. Dark mode uses the **"Dim"** palette (warm charcoal #1C1B19, surfaces #262522); stickers sit on paper tiles in the picker and sticky notes stay paper with ink text (spec 011, canvas page "Dark theme").

### 8.2 What to Avoid ("AI slop" traits)
- Purple/neon blue gradients, glassmorphism, glow, and heavy shadows.
- Emoji as icons, generic 3D/blob illustrations.
- Cards with border + shadow + gradient all at once.
- Too many badges, colorful chips, and decorative labels.
- Long, unnecessary marketing/onboarding text.
- Excessive animation; use only smooth and quick transitions.

### 8.3 Visual Direction References (for discussion)
- A journal/photo book feel: calm, editorial, lots of white space.
- Recommendation: make a moodboard + low-fidelity wireframes for the 5 core screens before high-fidelity:
  1. Camera / capture
  2. Tag input
  3. Moment name input
  4. Home — Group by Moment
  5. Group by Tag + moment detail

---

## 9. Permissions

| Permission | Purpose | Required? |
|---|---|---|
| Camera | Held by the phone's camera app, not by moments (spec 018) | No |
| Microphone | Record sound in videos and voice notes in notes | Yes (when recording) |
| Gallery read: `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` (Android 13+), `READ_MEDIA_VISUAL_USER_SELECTED` (Android 14+, partial access), `READ_EXTERNAL_STORAGE` (Android ≤ 12, maxSdk 32) | Gallery tab (index, tag, search) and the in-app picker (FR-12, spec 022) | Yes (for Gallery / picking); asked from **Allow access** |
| Storage write: `WRITE_EXTERNAL_STORAGE` (maxSdk 29, already declared) | Save camera shots into the gallery on Android 8–9; Android 10+ needs no permission for the app's own inserts | Android 8–9 only |
| Internet | **Only** for backup/restore | Only when backing up |
| Location | If moments store a location (GPS does not need internet) | Needs confirmation |

**Technical notes:**
- On **Android**, the `INTERNET` permission is all-or-nothing — it cannot be restricted per domain at the OS level. The "internet only for backup" restriction is guaranteed at the app level: no analytics/ads SDKs, network calls only in the backup module.
- On **iOS** there is no internet permission; the same principle applies at the code level.
- The Android Photo Picker is no longer used (spec 022): it only returns temporary copies, not gallery ids, so references and tags on gallery photos are not possible. moments reads the gallery through MediaStore with the read permissions above; with partial access it sees only the photos the user allowed.
- Without the gallery permission, Moments and capture keep working; only the Gallery tab shows the access screen.
- Still no `INTERNET` and no `CAMERA` permission.

---

## 10. Non-Functional Requirements

| ID | Category | Requirement |
|---|---|---|
| NFR-01 | Offline | All features other than backup work without internet. |
| NFR-02 | Privacy | No analytics/tracking/ads. No data to the app's own servers. |
| NFR-03 | Security | Tokens (Google/Telegram) are stored in secure storage (Android Keystore / iOS Keychain). |
| NFR-04 | Security | *(Proposal)* App lock with PIN/biometrics. |
| NFR-05 | Security | Backups are encrypted with the user's backup password (AES-256-GCM) — spec 020. |
| NFR-06 | Performance | Moment/tag lists stay smooth with thousands of items (thumbnails, lazy loading). |
| NFR-07 | Performance | Tag & moment suggestions appear instantly while typing (< 100 ms, indexed local query). |
| NFR-08 | Capture speed | From opening the app to the camera being ready ≤ 2 seconds (target). |
| NFR-09 | Storage | *(Proposal)* Optional photo/video compression. |
| NFR-10 | Reliability | Backup can resume if the connection drops (resumable/chunked). |
| NFR-11 | Lightweight | Play Store download size target **< 25 MB** (App Bundle, split per ABI). As few dependencies as possible. |
| NFR-12 | Lightweight | Cold start < 2 seconds on a mid-range phone; memory usage while browsing < 200 MB. |
| NFR-13 | Lightweight | Images are always decoded at their display size (thumbnail), not full resolution; videos are only played when opened. |
| NFR-14 | Lightweight | No background processes except user-scheduled backups. Gallery sync runs only while the app is open (NFR-16). |
| NFR-15 | Performance | Gallery search and grouping are one indexed local SQLite query: < 100 ms on 50,000 gallery items, no internet. |
| NFR-16 | Performance | Gallery sync is incremental (only new/changed/deleted items since the last sync), on app start, on resume and on gallery change events while open; full scan only on the first permission grant. No background process. |
| NFR-17 | Storage | No duplicate copies of photos/videos: moments keeps references and a metadata-only index (a few MB for 50,000 items); the one-time upgrade moves old copies instead of copying them. |

---

## 11. Platform & Technology

- **Target platform:** Android first (first release), iOS to follow. All design, asset, and technology decisions must be iOS-ready from the start.
- Because there are two platforms, the stack must be **cross-platform** (one codebase):
  - **Flutter** *(recommended)* — one codebase for Android + iOS, mature camera, SQLite, Google Sign-In, and secure storage plugins; consistent UI rendering on both platforms (suits a custom minimalist design).
  - **React Native** — alternative, JS ecosystem.
  - Native (Kotlin + Swift) — not recommended because of two codebases.
- Rich text editor library candidates (Flutter), to be evaluated for custom sticker/embed support:
  - `flutter_quill` — Delta format (JSON), supports custom embeds.
  - `appflowy_editor` / `super_editor` — block-based editors, more flexible for custom elements.
  - Because the notes page is a free canvas, the editor is built as a **custom canvas** (Flutter `Stack` + gesture transform + `CustomPainter` for doodles); the rich text editor is only used inside text box elements.
  - Supporting library candidates: `perfect_freehand` (smooth doodles), `record` + `just_audio` (voice notes), TFLite / ML Kit (sticker cutout).
- Things to prepare for iOS from the start:
  - iOS icon assets (1024 × 1024, default / dark / tinted variants).
  - Permission text (permission usage descriptions) for camera, microphone, photos, location.
  - Google Sign-In: an OAuth client for iOS in addition to Android.
  - An Apple Developer account when entering the iOS phase.

### 11.1 Brand & Icon Assets (see design canvas)

| Platform | Assets |
|---|---|
| Master | SVG logo mark, wordmark, lockup (light & dark) |
| Android | Adaptive icon: foreground, background, monochrome (themed icon Android 13+), 108 dp canvas with a 66 dp safe zone |
| Android | Legacy PNG mdpi–xxxhdpi, Play Store icon 512 × 512, feature graphic 1024 × 500 |
| Android | Splash screen icon (Android 12+ SplashScreen API), white 24 dp notification icon |
| iOS | AppIcon 1024 × 1024 without transparency: default, dark, tinted |

---

## 12. Open Questions

1. ~~Target platform~~ → decided: Android first, iOS to follow (see section 11).
2. Is audio/voice note a media type?
3. Which file types may be uploaded? Is there a size limit?
4. Additional moment fields: location, mood, people, etc.?
5. Should GPS location be recorded automatically?
6. Google Drive: backup hidden (`appdata`) or visible in the user's Drive? → postponed with Google backup (F-27).
7. ~~Manual backup only, or automatic scheduled~~ → decided: manual backup file + reminder after 14 days (F-27).
8. Telegram: Bot API (B1) or user login (B2)? Part of the MVP?
9. ~~Is backup encryption with a user password needed?~~ → decided: yes, always required (F-27).
10. Is an app lock (PIN/biometrics) needed?
11. ~~App language~~ → decided: English (app UI and all documentation).
12. ~~App name~~ → decided: **moments**.
13. If name + date are the same, are they automatically merged into the existing moment, or is the user asked first?
14. Is a **Collection/Album** level above moments needed, or are Moment + Tag enough? (Proposal: Moment + Tag is enough for the MVP.)
15. Is a caption per media item needed in the MVP, or is a story per moment enough?
16. Flow A: tags first then moment (as in the current flow), or moment first? *(Consideration: choosing the moment first can provide tag suggestions from that moment.)*
17. Flow B: does "choose photos" only pick from the device gallery, or also from media **already in the app** (moving it from another moment)? → answered by F-29: photos are picked from the phone's gallery with the **in-app picker**; since items are references, the same photo can be added to several moments without moving or copying it (spec 022).
18. ~~Sticker placement~~ → decided: free (canvas).
19. ~~Sticker sources~~ → decided: built-in pack + self-made from photo object cutouts.
20. ~~Other notes content~~ → decided: doodles, voice notes (playable widget), photos.
21. ~~Diary concept~~ → decided: notes per moment.
22. ~~Page size~~ → decided: fixed width, extends downward.
23. ~~Templates~~ → decided: proposed list, chosen via a carousel.
24. ~~Built-in stickers~~ → decided: own designs (14 built-in) + the full **OpenMoji** library (CC BY-SA 4.0, credited in the app) — spec 013. (Flaticon was considered first; its terms forbid bulk use, see F-14.)
25. **Android cutout:** may ML Kit be used (model downloaded once via Google Play Services), or must it be 100% offline with a model bundled in the app (larger app size)?
26. ~~Page export~~ → decided: yes (FR-11.7).
27. ~~Dark theme "Dim"~~ → decided: approved and implemented (spec 011).
28. ~~Diary editing improvements~~ → decided: approved and implemented (spec 012): two-finger rotate anywhere, Mirror / Mirror copy, 30-color palette with recent colors.
29. ~~OpenMoji sticker library~~ → decided: approved and implemented (spec 013): all OpenMoji stickers with categories, search, recent, skin tones and Credits.
30. ~~Feedback F-15 … F-24~~ → decided: approved with capture button **option C** and implemented (specs 014–017). Defaults applied where not specified: lockout 30 s → 45 s → 60 s then automatic deletion **including photos**; a locked moment's photos are hidden from Tags, Search and covers; one PIN per moment. *(Changed by F-29: the automatic deletion removes the moment and its links only, photos stay in the phone's gallery; a locked moment's photos stay visible in Gallery, only its name, notes and diary text are hidden.)*
31. ~~Feedback F-29~~ → decided: approved (spec 022). Photos/videos are **references** to the phone's gallery, never copied; camera shots go to `DCIM/Camera`; old app copies are moved once into `Pictures/moments`. New **Gallery** tab (Home = Moments · Gallery; Tags tab removed): tag every photo/video, bulk tagging, search (flagship; words narrow with AND), group by Days/Months/Tags/Albums. Tags belong to the photo; one photo can be in several moments. moments never deletes gallery files; gallery deletions → Missing in moments + tag cleanup. **Unsorted** removed. Backup v2 = data + links, re-matched on restore. PIN lock hides the moment inside moments only. v1 = photos + videos; documents and auto-tag suggestions later.
---

## 13. Decision Log

| Date | Decision | Rationale |
|---|---|---|
| 2026-12-08 | Offline-first app, local data | User's initial requirement |
| 2026-12-08 | Internet only for backup | User's initial requirement |
| 2026-12-08 | Photos grouped per moment (group), not a flat timeline | Main differentiator from the smartphone's built-in gallery |
| 2026-12-08 | Two ways of grouping: by Moment and by Tag | Moment = event, tag = theme across moments |
| 2026-12-08 | Tags stored lowercase, autocomplete from existing tags | Avoid duplicate tags caused by upper/lower case differences |
| 2026-12-08 | Moment identity = name + date; suggestions always shown with the date | Distinguish moments with the same name on different dates |
| 2026-12-08 | Media supports photos, videos, and files | User requirement |
| 2026-12-08 | Minimalist design, avoid the "AI slop" style | User requirement |
| 2026-12-08 | Spaces in tags automatically replaced with a dash (`bali trip` → `bali-trip`) | Consistent tag format |
| 2026-12-08 | Tags (min. 1) and a moment are required for every media item | All media is guaranteed to be grouped |
| 2026-12-08 | Repeated capture in one batch; tags + moment filled in once for the whole batch | Avoid entering tags repeatedly |
| 2026-12-08 | Open-ended moments (no time-range limit); moment date = created_at or a user-defined date, shown in suggestions | Handles multi-day moments without the complexity of date ranges |
| 2026-12-08 | Two entry points: Capture-first (A) and Moment-first (B) | Users can create a moment first and then choose photos |
| 2026-12-08 | Moments without a time-range limit (confirmed) | A multi-day moment is just one moment with one date |
| 2026-12-08 | Tag characters only `a-z`, `0-9`, `-` | Simple & consistent tag format |
| 2026-12-08 | Capture session saved as a draft until tags + moment are filled in | Photos are not lost if the app is closed/crashes |
| 2026-12-08 | Platform: Android first, iOS to follow; everything prepared for both | Staged release without rework |
| 2026-12-08 | Cross-platform stack (Flutter recommended) | One codebase for Android & iOS |
| 2026-12-08 | App name: **moments** | User decision |
| 2026-12-08 | Positioning: a diary that captures every moment, more expressive | User decision |
| 2026-12-08 | Moment notes as a rich text editor + stickers | An expressive space like decorating a diary page |
| 2026-12-08 | Logo: continue derivatives of directions A + C with a clear philosophy; keep the paper / ink / record-red palette | User feedback |
| 2026-12-08 | Logo: option 2 developed so it clearly reads as a book/diary | User feedback: option 2 did not yet read as a book |
| 2026-12-08 | Notes = canvas-style diary page, one per moment, two modes: template & free | Like sticking photos into a book and then doodling |
| 2026-12-08 | Page content: photos, rich text, stickers (built-in + own cutouts), doodles, voice note widget | User decision |
| 2026-12-08 | Final logo: **Book 1 — diary with a ribbon** | User decision |
| 2026-12-08 | Notes page extends downward; templates via carousel; page export as an image | User decision |
| 2026-12-08 | Built-in stickers: own designs + free Flaticon assets (with attribution) | User decision |
| 2026-12-08 | The app must be lightweight (NFR-11 to NFR-14); Android minSdk 26 | User decision; minSdk 26 allows a full vector icon (no PNG) |
| 2026-12-08 | Implementation started: Flutter, Android first | User decision |
| 2026-12-08 | Templates applied as starting elements that remain freely editable; added below existing content | Meets FR-11.1 without two editor modes; does not overwrite content |
| 2026-12-08 | Self-made stickers: manual cutout (lasso) first; automatic waits on Open Question 25 | Stays 100 % offline without increasing app size |
| 2026-12-08 | App UI and all documentation in English | User decision |
| 2026-12-08 | Moments tab: grid (thumbnails) or sticky-note list, user's choice | User feedback after the first test build |
| 2026-12-08 | Working rules in docs/WORKFLOW.md: every feedback change goes design → review → docs → code, and design boards + docs stay in sync with shipped code | User request |
| 2026-12-08 | Dark theme "Dim" approved and implemented | Feedback F-07/F-08: app too dark, invisible stickers, sticky notes sinking in dark mode |
| 2026-12-08 | Every feedback is logged in docs/FEEDBACK.md; the canvas shows only the latest design (outdated boards removed) | User request (F-13) |
| 2026-12-08 | Two-finger rotate/resize anywhere on the page, Mirror / Mirror copy, 30-color palette with recent colors | Feedback F-09/F-10/F-11; approved design proposals |
| 2026-12-08 | Stickers from OpenMoji (CC BY-SA 4.0), not Flaticon | Flaticon terms forbid bulk download/redistribution; OpenMoji is open-licensed (F-14) |
| 2026-12-08 | Bundle the full OpenMoji 17.0.0 library (CC BY-SA 4.0) as stickers with a Credits screen | Approved design (F-14); +~5 MB app size accepted |
| 2026-12-08 | Sticky notes: centered bullet, per-note color (8 paper colors), swipe Lock/Delete | Feedback F-15–F-17 |
| 2026-12-08 | Deleting a moment keeps its media and tags ("No moment" in Tags) | Feedback F-18 |
| 2026-12-08 | Per-moment 6-digit PIN (salted hash), lockout 30/45/60 s, then automatic deletion incl. photos; locked media hidden from Tags/Search | Feedback F-19/F-20; privacy of locked photos |
| 2026-12-08 | Tag filter + multi-select delete in moment detail | Feedback F-21/F-22 |
| 2026-12-08 | Black-hole delete animation (GPU shader, top-right corner) | Feedback F-23 |
| 2026-12-08 | Capture button: Chrome-style ring, option C (red / ink / sand) | Feedback F-24 |
| 2026-12-08 | Capture button = OpenMoji "camera" emoji on a paper circle (replaces the ring) | Feedback F-25 |
| 2026-12-09 | Photos and videos are taken with the phone's own camera app; the in-app camera is removed (option A) | Feedback F-26: use the phone's camera features (e.g. Infinix AI Camera); smaller app, no CAMERA permission |
| 2026-12-09 | Google Sign-In backup postponed; offline encrypted backup file first | Feedback F-27: survive uninstall/reinstall without internet or OAuth setup |
| 2026-12-09 | Backup password always required; Merge or Replace on restore; reminder after 14 days; Android Auto Backup off | Feedback F-27: backups contain locked moments' photos; Auto Backup stops at 25 MB |
| 2026-12-09 | Release builds signed with one fixed key | A new APK must install over the old one without losing data (spec 019) |
| 2026-12-09 | Deleted moments' items move into one "Unsorted" moment (first on Home); deleting Unsorted deletes the items and only unused tags; replaces "No moment" in Tags | Feedback F-28: items stay findable on Home, real deletion is one explicit step |
| 2026-12-09 | Photos/videos are references to the phone's gallery, not copies; camera shots saved in `DCIM/Camera` | Feedback F-29: no duplicate storage; photos belong in the phone's default gallery |
| 2026-12-09 | Removing items, deleting a moment or the PIN-lockout auto-delete remove only moments data/links; moments never deletes a gallery file | F-29 owner decision: the gallery is the user's; moments only adds tags and grouping |
| 2026-12-09 | Existing app copies are moved once into the gallery album `Pictures/moments`; the app copy is deleted after the move is verified | F-29 owner decision: moved, not copied, so storage does not grow |
| 2026-12-09 | Backup file = data + links + tags (format v2); photos/videos re-matched in the gallery on restore, not found = Missing | F-29 owner decision: photos are protected by the gallery's own cloud backup (e.g. Google Photos); small backup file |
| 2026-12-09 | PIN lock hides the moment inside moments only; its photos stay visible in the phone's gallery and the Gallery tab (said on the lock screen) | F-29 owner decision: the photos live in the phone's gallery anyway |
| 2026-12-09 | Home has two tabs, **Moments · Gallery**; the Tags tab is removed (tags live in Gallery › Tags) | F-29 owner decision: tag the whole phone gallery; the default gallery only has albums and date order |
| 2026-12-09 | Tags belong to the photo (gallery asset), not to a moment item; one photo can be in several moments | F-29 owner decision: same tags everywhere, no duplication |
| 2026-12-09 | Gallery v1 = photos + videos; documents (folder access) and on-device auto-tag suggestions are later phases | F-29 owner decision: keep v1 small |
| 2026-12-09 | The **Unsorted** moment is removed: deleting a moment keeps its photos in Gallery with their tags; the upgrade dissolves an existing Unsorted | F-29 owner decision: a deleted moment's photos stay findable in Gallery (and the phone's gallery), replacing F-28's Unsorted |
| 2026-12-09 | Claude's defaults accepted with the design approval: `DCIM/Camera` / `Pictures/moments`; trash = deleted, restored from trash comes back without tags; search words AND + prefix (tag filter chips dropped); header search on Moments tab only; legacy `file` items stay app-owned; locked moments' names/notes hidden in Gallery; remove-items dialog; capture still needs ≥ 1 tag and a moment; discarding a draft removes only links | Approved together with the F-29 design (spec 022); owner may change them |

---

## 14. Changelog

| Version | Date | Changes |
|---|---|---|
| 0.1 | 2026-12-08 | Initial draft from the 7 initial requirement points |
| 0.2 | 2026-12-08 | Added the concept of grouping photos per moment |
| 0.3 | 2026-12-08 | Added tags (lowercase + autocomplete), Group by Tag, moment identity name + date, 5-step capture flow, design guidelines; document structure reorganized |
| 0.4 | 2026-12-08 | Tag spaces → dash; tags & moment required; repeated capture per batch; moment date in suggestions; added Flow B (Moment-first); updated Open Questions |
| 0.5 | 2026-12-08 | Tag characters `a-z0-9-`; added Capture Session Draft (5.3); confirmed moments without a time limit |
| 0.6 | 2026-12-08 | Android first + iOS to follow; Flutter recommended; icon asset list per platform (11.1) |
| 0.7 | 2026-12-08 | Name "moments"; diary positioning; FR-11 Notes (RTE + stickers); Sticker entity; RTE library candidates; Open Questions 18–22 |
| 0.8 | 2026-12-08 | FR-11 rewritten: canvas diary page (template / free), doodles, voice note widget, cutout stickers; NotePage & VoiceNote entities; Open Questions 22–26 |
| 0.9 | 2026-12-08 | Final logo Book 1; extending page; template carousel; export (FR-11.7); lightweight NFRs 11–14; implementation started |
| 1.0 | 2026-12-08 | All documentation and app UI translated to English |
| 1.1 | 2026-12-08 | FR-04: grid / sticky-note list layouts for moments |
| 1.2 | 2026-12-08 | FR-06 search implemented |
| 1.3 | 2026-12-08 | Working rules (docs/WORKFLOW.md); dark theme "Dim" proposal and Open Question 27 |
| 1.4 | 2026-12-08 | Open Question 28: two-finger rotate anywhere, mirror, richer color palette (design proposals) |
| 1.5 | 2026-12-08 | Dark theme "Dim" implemented (spec 011); feedback log docs/FEEDBACK.md |
| 1.6 | 2026-12-08 | FR-11.2/11.3: two-finger rotate anywhere, mirror, richer palette (spec 012) |
| 1.7 | 2026-12-08 | Open Question 29: OpenMoji sticker library proposal |
| 1.8 | 2026-12-08 | OpenMoji stickers implemented (spec 013) |
| 1.9 | 2026-12-08 | Open Question 30: feedback F-15 … F-24 design proposals |
| 2.0 | 2026-12-08 | Specs 014–017 implemented: sticky-note colors & swipe, delete keeps media, PIN lock, tag filter, multi-select, black-hole animation, capture ring |
| 2.1 | 2026-12-08 | Capture button: OpenMoji camera (F-25) |
| 2.2 | 2026-12-09 | FR-01: capture with the phone's camera app, in-app camera removed (F-26, spec 018) |
| 2.3 | 2026-12-09 | FR-09a offline backup & restore (F-27, spec 020); release signing (spec 019); Open Questions 6, 7, 9 |
| 2.4 | 2026-12-09 | FR-07: Unsorted moment for deleted moments' items (F-28, spec 021) |
| 2.5 | 2026-12-09 | F-29: gallery references (no copies), Gallery tab with tagging and search (FR-12), Unsorted and the Tags tab removed (spec 022) |
