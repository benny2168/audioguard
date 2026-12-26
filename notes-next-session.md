# Notes for Next Session

## Completed This Session
- Fixed and deployed v1.3.6 for QA issues #8 (`[AUD-005]`), #9 (`[AUD-006]`), and #10 (`[AUD-007]`), all kept OPEN and labeled `to check`.

## Remaining Issue Queue (Next Batch)
Run `/resume-project` then `/fix-issues` in a **new chat** for the next batch:
1. #12 `[AUD-009]` Preferred Fallback Input is never applied automatically; mic stays on idle Jump driver (`severity: low`)

## Optional Notes
- `src/main.swift` is ~1,500 lines. Keep new modules/tests in separate `.swift` files (`src/*.swift` is compiled by `build.sh` and `install.sh`).
