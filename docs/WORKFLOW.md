# Working Rules — moments

| Item | Value |
|---|---|
| Last updated | 2026-12-09 |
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
6. **Verify & commit** on the task's branch, then open a pull request (see sections 4 and 5).

Exceptions — pure bug fixes with no visible change (crash, failing test, build config) skip steps 1–2 but still update the spec's "Fix history" (step 3).

## 3. Definition of done (per task)

- [ ] Feedback row in `docs/FEEDBACK.md` set to Done with links.
- [ ] Design canvas shows the change (if visible to users), light **and** dark theme when colors are involved; outdated boards removed.
- [ ] `REQUIREMENTS.md` decision log + changelog updated.
- [ ] Spec written/updated in `docs/specs/` and listed in `docs/specs/README.md`.
- [ ] `docs/TECH_STACK.md` updated if needed.
- [ ] `dart format lib test` and `flutter analyze` clean.
- [ ] Tests added/updated for logic (they run in CI).
- [ ] Work committed on its own branch (one commit per task or phase) and a pull request opened to `main`.
- [ ] The owner approves and merges the pull request; CI is green on `main` after the merge.

## 4. Verification

- Local machine: `dart format` and `flutter analyze` only (company App Control blocks Flutter engine executables).
- CI (GitHub Actions, `.github/workflows/android.yml`): analyze, tests and release APK build on every push to `main`.
- CI does **not** run on pull requests. It runs when a pull request is merged into `main`. To check a branch before merging, start it by hand: Actions › Android build › Run workflow › choose the branch.
- A task is not considered verified until its CI run on `main` is green; a red run after a merge is fixed right away with a `fix/` branch.

## 5. Git — branches and pull requests

Every change — new feature, bug fix, docs, CI, anything — goes through its own branch and a pull request. Nothing is committed to `main` directly.

1. **Branch from an up-to-date `main`**, named after the main change:
   | Kind | Prefix | Example |
   |---|---|---|
   | New feature | `feature/` | `feature/gallery-references` |
   | Bug fix | `fix/` | `fix/backup-restore-crash` |
   | Docs only | `docs/` | `docs/branch-pr-workflow` |
   | CI / build | `ci/` | `ci/release-signing` |
   | Other maintenance | `chore/` | `chore/upgrade-flutter` |
   Lowercase words joined by `-`, short and descriptive.
2. **Commit** on the branch: one commit per task (or per phase of a large feature), Conventional-Commit style (`feat:`, `fix:`, `docs:`, `ci:`, `test:`, `chore:`), describing the change only — **no co-author / credit lines**.
3. **Push the branch** and open a **pull request** to `main`. The agent may push feature branches and create the pull request; it never pushes to `main`.
   - Title: like a commit subject. Description: what changed, why, how to verify, linked spec / feedback ID.
   - A large feature built in phases gets one branch and one pull request, opened as a **draft** after the first phase; each phase is pushed to it, and it is marked ready for review when the last phase is done.
4. **The owner reviews, approves and merges.** CI runs on `main` after the merge (section 4).
5. **The agent never pushes to `main` and never merges**; it never force-pushes a branch someone reviews and never rewrites `main`.
6. After the merge: switch back to `main`, pull, delete the local branch, and start the next change from step 1.

- **Never commit `.env.local`** (it holds the repo URL and a GitHub token). Never put the token in remote URLs, logs or output; it may be sent only in an API request header (e.g. to create a pull request).

## 6. Language

- App UI, docs, specs, code comments, commit messages: **English**.
- Conversation with the owner: Indonesian.

## 7. Design canvas conventions

- Pages: **Brand** (logo/icon), **App screens** (light screens of the current build), **Design system** (colors, type, stickers, elements, templates), **Dark theme** (dark versions and proposals).
- Phone screens are 390 × 844, no fake status bar; text and labels match the app exactly.
- Values on design-system boards must equal the values in code (`lib/theme.dart`, diary/sticker code). If one changes, change the other in the same task.
