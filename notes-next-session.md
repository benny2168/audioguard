# Notes for Next Session

## Completed This Session
- Fixed and deployed v1.3.4 for QA issues #1 (`No CI configured`), #2 (`Default branch 'main' is not protected`), and #3 (`No test files found`), all kept OPEN and labeled `to check`.

## Remaining Issue Queue (Next Batch)
Run `/resume-project` then `/fix-issues` in a **new chat** for the next batch (highest severity first):
1. #7 `[AUD-004]` In-app updater stays stuck on "Installing..." forever if the download or install fails (`severity: medium`)
2. #11 `[AUD-008]` Security: updater installs unpinned main branch without integrity check (`severity: medium`)
3. #8 `[AUD-005]` Dragging the volume slider up doesn't unmute when muted from the keyboard or Control Center (`severity: low`)

### Also open after that
- #9 `[AUD-006]` Volume/mute listeners pile up on every output switch and are never removed (`severity: low`)
- #10 `[AUD-007]` Background timers rescan every audio device several times a second (`severity: low`)
- #12 `[AUD-009]` Preferred Fallback Input is never applied automatically; mic stays on idle Jump driver (`severity: low`)

## Optional Notes
- `src/main.swift` is now ~1,437 lines. Keep new modules/tests in separate `.swift` files (`src/*.swift` is compiled by `build.sh` and `install.sh`).
- Local unstaged change left as-is: `agent.md` (Org/Deployment/QA metadata).
