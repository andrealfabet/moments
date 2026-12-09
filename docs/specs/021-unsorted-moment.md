# 021 — Unsorted Moment

| Item | Value |
|---|---|
| Date | 2026-12-09 |
| Status | Done (code, `flutter analyze` clean); tests and build via CI |
| Requirement | FR-07 |
| Feedback | F-28 |
| Replaces | The "No moment" group of spec 014 |
| Design | Canvas: App screens "Unsorted" boards (Home list, Home grid, Delete moment, Unsorted screen, Delete Unsorted, Tag detail); Dark theme: Unsorted on Home, Delete Unsorted |

## Goal
When a moment that has items is deleted, its photos, videos and files are not lost. They move into one system moment, **Unsorted**, that is visible on Home. Deleting Unsorted is the step that really deletes the items.

## Scope
**Included:** the Unsorted moment, which is created on demand and reused after that. Moving items into it when a moment is deleted. Deleting it together with its items and unused tags. Its look on Home (list and grid), on its own screen and in Tags. A migration of the old "No moment" items. Restore support.
**Not included:** moving items from Unsorted to another moment; a "Recently deleted" trash.

## Functionality
- **Delete a moment that has items** (swipe on Home, or the moment menu): the dialog says "\"Concert night\" and its diary page will be deleted. Its **4 items move to Unsorted** with their tags."
  - The diary page and its voice notes are deleted.
  - The items keep their tags and are added after the items Unsorted already has.
  - The first time, Unsorted is created; after that the same Unsorted is reused.
  - Message: "Moment deleted · 4 items moved to Unsorted".
- **Delete a moment without items:** it is deleted; Unsorted is not created. Message: "Moment deleted".
- **Delete Unsorted** (from its menu, or by swiping it on Home): the dialog "Delete Unsorted?" says "Its **5 items will be deleted permanently**. Tags used only by these items are deleted too. Tags still used in other moments stay."
  - The items and their files are deleted.
  - A tag is deleted only when no other item uses it.
  - Message: "Unsorted deleted".
- **Unsorted removes itself when it becomes empty.** For example: the user selects all its items and deletes them; the screen then closes.
- **Home list:** Unsorted is always first.
  - It is a grey paper note with a dashed edge and no shadow.
  - It shows an inbox icon instead of the bullet, and "5 items · from deleted moments" with no date.
  - Swipe shows **Delete** only. Long-press does not open the note color sheet.
- **Home grid:** Unsorted is the first card.
  - The card is dashed grey, with a 2 × 2 mosaic of its latest 4 items.
  - Its title has an inbox icon; the subtitle is "5 items".
- **Unsorted screen:** it shows:
  - an inbox icon and the title "Unsorted";
  - the subtitle "5 items from deleted moments";
  - tag filter chips;
  - the media grid, where a long-press starts multi-select delete.

  It has no diary page and no **Add media**. The menu has only **Delete Unsorted** (in red), so it cannot be renamed or locked.
- **Tags:** in Tags, Unsorted is the last group. It shows an inbox icon and "From deleted moments", and opens like any other moment.
- **Capture and Search** never offer Unsorted as a target or a result.
- **Automatic deletion after too many wrong PINs** (spec 015) still deletes the moment *with* its items. They do not go to Unsorted, so the contents of a locked moment are never exposed.

## Technical design
| Item | Detail |
|---|---|
| Schema v7 | `moments.is_unsorted INTEGER NOT NULL DEFAULT 0`. |
| Unsorted row | name `Unsorted`, `name_key` = `''` (empty), `moment_date` = `0001-01-01`, `is_unsorted` = 1. No user moment has an empty name key, so the row never clashes with a moment the user calls "Unsorted". A merge restore matches it by name key + date, so the backup's Unsorted joins the phone's Unsorted. |
| `database.dart` | `unsortedMomentId(db, now)` gets the Unsorted id or creates the row; `dropEmptyUnsorted(db)` deletes it when it has no media; `adoptKeptItems(db)` moves items with `moment_id IS NULL AND is_draft = 0` into Unsorted. The v6 → v7 upgrade runs `adoptKeptItems`. |
| `deleteMomentToUnsorted(id)` | Replaces `deleteMomentKeepMedia`. Runs in one transaction: count the items; if there are any, get or create Unsorted and move the items to it with `sort_order` offset by Unsorted's current maximum; delete the moment (its voice notes cascade). Then deletes the voice-note files. Returns the number of items moved. |
| `deleteMoment(id)` | Unchanged: media and voice notes cascade, orphan tags are removed, files are deleted. Used for Unsorted and for the PIN-lockout deletion. |
| `deleteMedia` | Also calls `dropEmptyUnsorted` in its transaction. |
| Reads | `momentSummaries` sorts by `is_unsorted DESC` first and fills `MomentSummary.preview` (latest 4 items) for Unsorted. `suggestMoments` filters out `is_unsorted = 1`. `mediaByTag` inner-joins moments and sorts Unsorted last. The `noMomentId` pseudo group is removed. |
| Restore (spec 020) | The import copies `is_unsorted`. An item from a pre-v7 backup that has no moment and is not a draft goes into Unsorted. |
| UI | `features/moment/delete_moment.dart` holds `confirmDeleteMoment` (shared dialog, black hole, message), `deleteRed` and `unsortedIcon` (`Icons.inbox_outlined`). `widgets/dashed_border.dart` holds `DashedBorder`. The Unsorted colors (`unsortedPaper` / `unsortedEdge`, light #ECEAE5 / #C9C5BD, dark #302E2B / #57534D) are in `note_colors.dart`. |
| Tests | `test/unsorted_test.dart` runs on SQLite through `sqflite_common_ffi` (dev dependency). It uses `MomentsRepository.withDatabase` (test-only constructor). |

## Decisions & rationale
| Decision | Why |
|---|---|
| A real moment instead of a "No moment" group in Tags | The owner wants deleted moments' items findable on Home, and wants one explicit step that really deletes them (F-28). |
| Empty name key + fixed date as identity, plus an `is_unsorted` flag | The name key and date keep the existing UNIQUE rule and merge-restore matching. The flag makes the queries clear. |
| No date, diary page, lock, rename or capture into Unsorted | It is a holding place, not a memory of its own. |
| The PIN-lockout deletion skips Unsorted | Moving locked photos into an unlocked moment would defeat the lock. |
| Unsorted disappears when empty | An empty note on Home has no use. |

## How to verify
1. Delete a moment with photos. Check:
   - the dialog says the items move to Unsorted;
   - Unsorted appears first on Home with the right count;
   - the tags still list those photos.
2. Delete another moment with items. Check that there is still one Unsorted, and that the new items come after the earlier ones.
3. Delete a moment without items. Check that no Unsorted is created if none exists.
4. Open Unsorted. Check:
   - there is no diary page and no Add media;
   - the menu has only "Delete Unsorted";
   - the tag filter and multi-select work.
5. Delete Unsorted. Check:
   - the items are gone;
   - a tag that only Unsorted used is gone from Tags;
   - a tag also used by another moment stays.
6. Select all items in Unsorted and delete them. Check that the screen closes and Unsorted is gone from Home.
7. Update from a build that has "No moment" items. Check that they appear in Unsorted.
8. Run `flutter test test/unsorted_test.dart` (in CI).

## Notes / follow-up work
- "Move to moment" for items in Unsorted (to sort them later) is not built yet.
