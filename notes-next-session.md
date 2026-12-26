# Notes for Next Session

## Completed This Session
- Fixed and installed v1.3.3 for QA issues #4 (`[AUD-001]`), #5 (`[AUD-002]`), and #6 (`[AUD-003]`), all kept OPEN and labeled `to check`.

## Remaining Issue Queue (Next Batch)
Run `/resume-project` then `/fix-issues` in a **new chat** for the next batch (highest severity first):
1. #7 `[AUD-004]` In-app updater stays stuck on "Installing..." forever if the download or install fails (`severity: medium`)
2. #11 `[AUD-008]` Security: updater installs unpinned main branch without integrity check (`severity: medium`)
3. #8 `[AUD-005]` Dragging the volume slider up doesn't unmute when muted from the keyboard or Control Center (`severity: low`)

### Also open after that
- #9 `[AUD-006]` Volume/mute listeners pile up on every output switch and are never removed (`severity: low`)
- #10 `[AUD-007]` Background timers rescan every audio device several times a second (`severity: low`)
- #12 `[AUD-009]` Preferred Fallback Input is never applied automatically; mic stays on idle Jump driver (`severity: low`)
- #1 `[QA medium] No CI configured`
- #2 `[QA medium] Default branch 'main' is not protected`
- #3 `[QA medium] No test files found`

## Optional Notes
- `src/main.swift` is now ~1,493 lines (just under the 1,500-line cap). Put new modules/tests in separate `.swift` files and update `build.sh`/`install.sh` accordingly.
- Local unstaged change left as-is: `agent.md` (Org/Deployment/QA metadata).
