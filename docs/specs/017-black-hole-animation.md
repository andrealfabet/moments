# 017 — Black-Hole Delete Animation

| Item | Value |
|---|---|
| Date | 2026-12-08 |
| Status | Done (code, `flutter analyze` clean); shader compiled and app built in CI |
| Requirement | Open Question 30 (approved) |
| Feedback | F-23 |
| Design | Canvas: App screens row 8 (storyboard) |

## Functionality
After confirming a delete (moment or selected media) the current screen is pulled into a black hole at the **top-right corner** — bending, twisting and shrinking like cloth — in about 450 ms, revealing the updated screen underneath. With the phone's "remove animations" setting on, the delete happens without the effect.

## Technical design
| Item | Detail |
|---|---|
| API | `playBlackHole(context, whileCovered: …)` in `lib/widgets/black_hole.dart` |
| Flow | Capture the screen (`RepaintBoundary` with `screenBoundaryKey` around the app in `app.dart`) → cover it with the snapshot in an overlay → run `whileCovered` (delete, pop) → animate the snapshot into the hole → remove the overlay |
| Effect | Fragment shader `shaders/black_hole.frag` (uniforms `uSize`, `uProgress`, sampler `uTexture`): radial pull toward (1, 0), swirl that grows near the hole, darkening around the event horizon, black core, fade out |
| Fallback | If the shader cannot load: scale/rotate/fade the snapshot toward the corner with a dark radial hole |
| Callers | Home swipe delete, moment detail delete, multi-select delete |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Snapshot + overlay | The real screen can update underneath; works for pops and list changes alike |
| GPU shader | Smooth warp at 60 fps; CPU warping would stutter |
| Shader compiled in CI only | Local shader compiler is blocked by company app control (TECH_STACK §11) |

## How to verify
- Delete a moment / several photos → the screen swirls into the top-right corner, then the updated screen is shown.
- Settings → Accessibility → Remove animations → delete happens instantly.
