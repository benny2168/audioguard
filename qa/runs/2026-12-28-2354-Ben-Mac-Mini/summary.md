# QA run 2026-12-28-2354-Ben-Mac-Mini (full + on-screen menu audit)

Computer: Ben-Mac-Mini · Run by: benny2168 · main v1.3.9 · latest release v1.3.8 · installed v1.3.7
Test copy: v1.3.9 under bundle id com.benabraham.AudioGuard.qa (separate settings, notifications and alerts logged, menu hooks). See test-hooks.diff.
On-screen audit: the screen tools can't target AudioGuard (not in the app index), so the test copy captured its own open menu and status-bar windows (shots/).

## Rechecked
- #9 still waiting: the fix is in v1.3.9 and passed locally last run, but the v1.3.9 Release run (52052356989) hasn't been re-run. There's no new comment, since "Not verified yet" is already there.

## New (filed)
- #14 [AUD-011] high: a fresh install guards nothing and makes Jump the preferred output (2/2 clean starts).
- #15 [AUD-012] medium: the menu bar icon shows "muted" and the slider shows 0% on HDMI and Jump outputs (2 devices).
- #16 [AUD-013] medium: an "Update Available" notification on every 15-minute check (3 of 3 checks).
- #17 [AUD-014] low: VoiceOver reads the mute button as "Volume Higher" and the slider has no label.

## Polish, not filed (for the owner to pick)
- Preferred Fallback Input can't be cleared once set (there's no "None").
- Jump Desktop Microphone appears under OUTPUT DEVICES, and Jump Desktop Audio under INPUT DEVICES, because both drivers are in/out. It's confusing in the menu.
- With no Preferred Fallback Input chosen, the mic switch-back does nothing (output falls back on its own).
- src/main.swift is 1,544 lines, past the 1,500 limit. Suggest a behaviour-preserving split, for example `AudioManager.swift`, `VolumeHUD.swift`, `UpdateManager.swift`, `MenuController.swift`.

## Not covered
- Submenu contents on screen (the capture can't open submenus); they were read from the menu dump instead.
- Light mode menu (the system is in dark mode); the menu uses system colours.
- "No Output Available" notification; device plug/unplug.
- Launch at Login toggle (not changed on the user's Mac).

## What users will notice
- Nothing new was fixed this run. After the fixes for #14–#17: new installs protect against Jump right away, the menu bar icon stops showing "muted" while Jump or HDMI audio plays, update reminders stop repeating, and VoiceOver reads the volume controls correctly.
