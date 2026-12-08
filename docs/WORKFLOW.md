# Working Rules — moments

| Item | Value |
|---|---|
| Last updated | 2026-12-08 |
| Applies to | Every change to the app, docs or design, by anyone (people or AI agents) |

These rules keep the **design canvas**, the **docs** and the **code** telling the same story.

---

## 1. Sources of truth

| What | Where |
|---|---|
| Requirements, decisions, changelog | [REQUIREMENTS.md](../REQUIREMENTS.md) |
| Tech stack, schema, tools | [docs/TECH_STACK.md](TECH_STACK.md) |
| What each task built and how to verify it | [docs/specs/](specs/) (one file per task) |
| How the app looks | Design canvas: https://claude.ai/artifact/LtLjpiFY3vW3qqZtBKRDQz — pages **Brand**, **App screens**, **Design system**, **Dark theme** |
| Every piece of feedback and its outcome | [docs/FEEDBACK.md](FEEDBACK.md) |
| These rules | `docs/WORKFLOW.md` |

## 2. Feedback → change flow (mandatory)

Every change that comes from feedback (bug report, design comment, new idea) goes through these steps **in order**:

0. **Record it.** Add a row to [docs/FEEDBACK.md](FEEDBACK.md) (ID, date, summary, source, status). Update the row's status and links at every step below.
1. **Design first.** Update or add the affected boards in the design canvas (screens and/or design-system boards). Mark proposals clearly (e.g. "Proposal").
2. **Review.** The owner reviews the design (comments on the canvas or in chat). Iterate on the design — not on code — until approved.
3. **Docs.** Update the documents the change touches:
   - `REQUIREMENTS.md` — requirement text, a **Decision Log** row (date, decision, reason), a **Changelog** row and the version in the Status line.
   - `docs/specs/` — a new spec for a new task, or a "Fix history" / updated section in the existing spec for a fix.
   - `docs/TECH_STACK.md` — when dependencies, schema, permissions, tools or conventions change.
4. **Code.** Implement exactly what the approved design and docs say.
5. **Sync back.** Update the design boards and docs to match what shipped. **The canvas shows the latest version only:** when a proposal is implemented, turn its boards into the current design (drop "Proposal" labels) and **delete boards that are outdated** (old options, "before" states, superseded palettes). History lives in git, specs and FEEDBACK.md — not on the canvas.
6. **Verify & commit** (see sections 4 and 5).

Exceptions — pure bug fixes with no visible change (crash, failing test, build config) skip steps 1–2 but still update the spec's "Fix history" (step 3).

## 3. Definition of done (per task)

- [ ] Feedback row in `docs/FEEDBACK.md` set to Done with links.
- [ ] Design canvas shows the change (if visible to users), light **and** dark theme when colors are involved; outdated boards removed.
- [ ] `REQUIREMENTS.md` decision log + changelog updated.
- [ ] Spec written/updated in `docs/specs/` and listed in `docs/specs/README.md`.
- [ ] `docs/TECH_STACK.md` updated if needed.
- [ ] `dart format lib test` and `flutter analyze` clean.
- [ ] Tests added/updated for logic (they run in CI).
- [ ] One commit for the task.

## 4. Verification

- Local machine: `dart format` and `flutter analyze` only (company App Control blocks Flutter engine executables).
- CI (GitHub Actions, `.github/workflows/android.yml`): analyze, tests and release APK build on every push to `main`.
- A task is not considered verified until its CI run is green.

## 5. Git

- **One commit per task**, message in Conventional-Commit style (`feat:`, `fix:`, `docs:`, `ci:`, `test:`, `chore:`), describing the change only — **no co-author / credit lines**.
- **Do not push** unless the owner explicitly allows it for that moment; the owner pushes.
- **Never commit `.env.local`** (it holds the repo URL and a GitHub token). Never put the token in remote URLs, logs or output.

## 6. Language

- App UI, docs, specs, code comments, commit messages: **English**.
- Conversation with the owner: Indonesian.

## 7. Design canvas conventions

- Pages: **Brand** (logo/icon), **App screens** (light screens of the current build), **Design system** (colors, type, stickers, elements, templates), **Dark theme** (dark versions and proposals).
- Phone screens are 390 × 844, no fake status bar; text and labels match the app exactly.
- Values on design-system boards must equal the values in code (`lib/theme.dart`, diary/sticker code). If one changes, change the other in the same task.
