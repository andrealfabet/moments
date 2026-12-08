# 015 — Lock a Moment with a 6-Digit PIN

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); build & test via CI |
| Requirement | Open Question 30 (approved), NFR-03/04 (security) |
| Feedback | F-19, F-20 |
| Design | Canvas: App screens row 7 (set PIN, PIN lockout) |

## Functionality
- **Lock**: swipe a note → **Lock**, or moment detail menu → **Lock moment** → choose a 6-digit PIN, enter it again (mismatch → retry). Note: "There is no way to recover a forgotten PIN."
- **Open a locked moment** (Home, Search, Tag detail) → PIN screen first.
- **Remove lock**: swipe → **Unlock**, or menu → **Remove lock** → enter PIN.
- **Wrong PIN rules** (`lib/core/lockout.dart`):
  - 3 wrong PINs within 1 minute → lockout; keypad disabled with a live countdown.
  - Lockouts last **30 s → 45 s → 60 s**.
  - When a 4th lockout would start, the moment is **deleted automatically — including its photos** — and a notice is shown.
  - Wrong attempts spread over more than a minute do not add up; a correct PIN resets everything; the state is stored, so closing the app does not reset it.
- **Privacy while locked**: the cover is hidden on Home and in Search, the diary text is not searched or shown, and the moment's media are hidden from **Tags** (tag list, counts, covers, tag detail).

## Technical design
| Item | Detail |
|---|---|
| Storage | `moments.pin_hash`, `pin_salt` (random 16 bytes), `lock_fails`, `lock_first_fail_at`, `lock_level`, `lock_until` (schema v6) |
| Hash | SHA-256 iterated 20,000× over `salt:pin` (`crypto` package); the PIN itself is never stored |
| Logic | `applyPinAttempt` — pure state machine, unit-tested; `MomentsRepository.tryPin` applies it and deletes on `PinOutcome.delete` |
| UI | `lib/features/lock/pin_screen.dart` (keypad, dots, countdown banner), `lib/features/lock/lock_flow.dart` (`lockMoment`, `unlockMoment`, `removeMomentLock`, `openMoment`) |
| Queries | Tag summaries / tag detail exclude media of locked moments; search matches only the name of locked moments |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| One PIN per moment | As requested ("lock this sticky") |
| Auto-delete removes the photos too | Otherwise the protected photos would become visible in Tags; owner approved the proposal without changes |
| Salted, iterated hash | A 6-digit PIN is weak on its own; the lockout is the main protection, the hash avoids storing the PIN in clear |

## How to verify
- CI: `test/lockout_test.dart` (unlock, 3 wrong within a minute, spread-out attempts, attempts during lockout, 30/45/60 s ladder then delete).
- Manual: lock a moment → its photos disappear from Tags; open it → PIN; enter wrong PIN 3× → 0:30 countdown; restart the app → still locked out; correct PIN → opens; remove lock → photos back in Tags.
