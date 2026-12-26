# Notes for Next Session

## Completed This Session
- Fixed and deployed v1.3.5 (with GitHub Release `v1.3.5`) for QA issues #7 (`[AUD-004]`) and #11 (`[AUD-008]`), both kept OPEN and labeled `to check`.

## Remaining Issue Queue (Next Batch)
Run `/resume-project` then `/fix-issues` in a **new chat** for the next batch (highest severity first):
1. #8 `[AUD-005]` Dragging the volume slider up doesn't unmute when muted from the keyboard or Control Center (`severity: low`)
2. #9 `[AUD-006]` Volume/mute listeners pile up on every output switch and are never removed (`severity: low`)
3. #10 `[AUD-007]` Background timers rescan every audio device several times a second (`severity: low`)

### Also open after that
- #12 `[AUD-009]` Preferred Fallback Input is never applied automatically; mic stays on idle Jump driver (`severity: low`)

## Optional Notes
- `src/main.swift` is ~1,475 lines. Keep new modules/tests in separate `.swift` files (`src/*.swift` is compiled by `build.sh` and `install.sh`).
