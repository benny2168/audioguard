# QA recheck 2026-12-26-1505-Ben-Mac-Mini (computer Ben-Mac-Mini, by benny2168), mode recheck
- Version tested: v1.3.3 (f7a8398), the installed app plus a test copy with log hooks (test-hooks.diff).
- Rechecked 3: #4, #5, #6 verified fixed and closed. 0 reopened. 0 waiting.
- Session end was simulated with `ac hold` (a silent IOProc keeps the guarded driver running, like a Jump stream).
- Progress: in progress (9 open: 3 medium #7 #11 + #1 #2 #3, 4 low #8 #9 #10 #12).

## What users will notice
- The floating volume pop-up shows again when you change the volume.
- An idle Jump Desktop driver is switched away from in about 0.2 s.
- Ending a remote session gives one switch-back and one notification, and the Auto-Revert switch is respected.
- If your preferred speakers or monitor are unplugged, AudioGuard falls back to another working output, and the menu says the preferred output isn't connected.
