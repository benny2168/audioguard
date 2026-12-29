# QA run 2026-12-29-1513-Ben-Mac-Mini (full + on-screen menu audit)

Computer: Ben-Mac-Mini · by benny2168 · tested a copy of v1.3.15 (80a0c5d) with its own settings.

## Rechecked
Closed as fixed: #17, #18, #19, #20, #21, #22, #23, #24, #25 ([details](recheck-results.md)). Reopened: none. Waiting: none.

## New
- #26 [AUD-023] (medium, regression from #18): a Jump device picked in AudioGuard's menu is not switched back when its session ends. Confirmed live on the mic, 2/2, with a control run; the output follows the same code path.
- Not filed:
  - release.yml now publishes without waiting for the macOS build/test job, which keeps timing out, so a release could ship code that never built in CI.
  - The `currentVersion` fallback string still says 1.3.13.

## On-screen audit
Menus on Jump, ROG and the speakers, the "On Preferred" state, and the volume HUD (shots/). Layout is clean.

## Not covered
The menu in light mode, plugging and unplugging, "No Output Available", Launch at Login, and per-channel volume hardware.

## Progress
Nearly complete: 1 open issue (medium), 0 reopened, 1 regression.

## What users will notice
Picking a Jump device in the menu keeps it; the top item shows when you're on your preferred output; Preferred Fallback Input can be cleared; each Jump driver shows only on its own side; the mic goes back to a real one after a session even without a preference; you're told once if an update re-guards Jump; VoiceOver labels are right.
