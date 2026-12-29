# QA run 2026-12-29-1553-Ben-Mac-Mini (quick)

Computer: Ben-Mac-Mini · by benny2168 · tested the installed AudioGuard v1.3.16 (the released build) through its own menu, driven with Accessibility (pick.sh). A test copy can't be used any more, because the installed v1.3.16 now reverts the test copy's choices.

## Rechecked
- #26 closed as fixed. Jump Desktop Microphone picked in the menu stayed while idle for 4 s, then switched back to Capture Inactive about 1 s after a 4 s capture session ended (2/2).
- Neighbour: with Auto-Revert on App Disconnect off it stays on the Jump mic after the session, as designed. The setting was turned back on.

## New
None. The change since the last run (857f0c1) is limited to the session-end path, which is covered above.

## Not covered
The output side live: Jump Connect keeps Jump Desktop Audio running while a client is connected. Also not covered: light mode, plugging and unplugging, "No Output Available", Launch at Login.

## Progress
Essentially complete: 0 open issues, 0 reopened, no regressions.

## What users will notice
A Jump mic or speaker picked in the menu stays while you connect, then switches back to your regular device when the session ends.
