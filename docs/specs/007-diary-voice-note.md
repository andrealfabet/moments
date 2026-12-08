# 007 — Diary Page (c): Voice Note

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & tests via CI |
| Requirement | FR-11.2 (voice note), FR-11.5, NFR-13 |

## Goal
Record voice directly from the diary page; the result is shown as a **widget** (play/pause, waveform, duration) that can be played in place and moved like other elements.

## Scope
**Included:** recording (max. 10 minutes), player widget, local storage, cleanup of unused recordings, deleted/merged together with the moment.

**Not included:** pausing mid-recording, cutting/trimming recordings, transcription, backup (FR-09).

## Functionality

### Recording
1. Diary page → **Voice** toolbar button → "Record voice" sheet.
2. Tap the red button → microphone permission is requested (once) → recording; live waveform + timer.
3. Tap again → stop; recordings < 0.5 seconds are ignored.
4. The recording is pasted as a widget in the center of the screen (66 % width). **Cancel** discards the recording.
- Maximum 10 minutes, stops automatically.
- Format AAC-LC `.m4a`, mono, 44.1 kHz, 64 kbps (≈ 0.5 MB per minute).

### Player widget
- White pill shape: play/pause button (ink circle), 48 waveform bars, duration.
- While playing: bars already passed turn ink-colored, the duration counts down; when finished → back to the start.
- The play button can be tapped even while the element is selected; the rest of the area follows element gestures (select, move, rotate, size, layer, duplicate, delete).
- The player is only created when the play button is tapped (saves memory).

### File lifecycle
- The recording is moved from the temporary folder to `media/` and recorded in the `voice_notes` table.
- A deleted voice element can still be **undone** while the editor is open; when the editor is closed, recordings that are no longer used are deleted (file + DB row).
- Delete moment → its recordings are deleted too. Merge moments → recordings move to the target moment.

### Merging moments + diary page
Previously the source moment's diary page was lost when merging. Now the source page's elements are **added below** the target moment's page (`mergeNotesJson`).

## Technical design

### Data
| Place | Change |
|---|---|
| SQLite **v3** | Table `voice_notes (id, moment_id → moments ON DELETE CASCADE, path, duration_ms, waveform JSON, created_at)` + `moment_id` index |
| `PageElement` | Type `voice`: `voiceId`, `aspect` (0.2) |
| `VoiceNote` (model) | id, momentId, path, duration, waveform (48 values 0..1, rounded to 2 decimals) |

Example element:
```json
{"type":"voice","voiceId":3,"aspect":0.2,"x":0.5,"y":1.4,"w":0.66,"rot":0}
```

### Waveform
Amplitude (dBFS) is read every 100 ms while recording → normalized `(dB + 50) / 50` to 0..1 → summarized into 48 bars (maximum value per group).

### Dependencies
| Package | Function | Notes |
|---|---|---|
| `record` ^7.2.0 (new) | Records audio | Native MediaRecorder; declares the `RECORD_AUDIO` permission |
| `video_player` (already present) | Plays `.m4a` | Does not add a separate audio package (NFR-11) |

### Files
| File | Contents |
|---|---|
| `lib/features/diary/voice_note.dart` | `VoiceNoteView`, `WaveformPainter`, record sheet, `formatDuration` |
| `lib/features/diary/diary_page_screen.dart` | Voice button, `_addVoice`, cleanup on close |
| `lib/features/diary/page_elements.dart`, `page_model.dart` | Rendering & `voice` type |
| `lib/data/database.dart` | Schema v3 + migration |
| `lib/data/repository.dart` | `addVoiceNote`, `voiceNotesOfMoment`, `deleteUnusedVoiceNotes`, delete/merge moment, `mergeNotesJson` |
| `lib/data/models.dart` | `VoiceNote` |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Play with `video_player` | Already in the app; adds no size |
| AAC 64 kbps mono | Clear for voice, small files |
| Delete unused recordings when the editor closes | Undo can still restore recordings while the editor is open |
| Merge diary pages when merging moments | No user content is silently lost |

## How to verify
- CI: `test/page_model_test.dart` (voice round-trip), `test/merge_notes_test.dart`.
- Manual:
  1. Diary page → Voice → allow microphone → record 5 seconds → stop → the widget appears.
  2. Tap play → the waveform moves, duration counts down; tap pause.
  3. Select the widget → drag & enlarge → the play button can still be tapped.
  4. Delete the widget → Undo → it is back and can be played.
  5. Delete the widget → close the editor → open again → it is gone; the file is deleted.
  6. Merge two moments that both have a page → elements from both are present, the second one below.
