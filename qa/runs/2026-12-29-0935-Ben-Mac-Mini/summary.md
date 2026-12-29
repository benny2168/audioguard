# QA run 2026-12-29-0935-Ben-Mac-Mini (full + on-screen menu audit)

Computer: Ben-Mac-Mini · by benny2168 · tested a copy of `main` @ fb36caf (v1.3.11 released + v1.3.12 VoiceOver labels), with its own settings (bundle id com.benabraham.AudioGuard.qa).

## Rechecked
- Closed as fixed: #9, #14, #15, #16 ([details](recheck-results.md)).
- Waiting: #17. The fix is in v1.3.12, but its Release run was cancelled (no macOS runner assigned in 15 min). The `main` build checks out.
- Reopened: none.

## New
- Filed #18 [AUD-015] (medium): choosing a guarded Jump device in AudioGuard's own menu is undone within 0.2 s, with a "Prevented … auto-fallback" notification. During clean-up the installed v1.3.10 also undid one switch to Jump Desktop Audio before Jump started streaming.
- Not filed (for the owner to pick, or code-only):
  - Devices with volume/mute only per channel: the listener watches only the main element, and `setMuted` sets only channel 1 (no such device here).
  - The v1.3.10 repair re-guards Jump for v1.3.1–1.3.9 users who unchecked it on purpose (one time).
  - "Switch to Preferred Audio" shows while already on the preferred output.
  - `src/main.swift` is 1,588 lines, over the 1,500 limit.
  - From the last run, still there: Preferred Fallback Input can't be cleared; the Jump in/out devices appear in both lists.

## On-screen audit
These are in-app captures of the menu, the menu-bar icon and the volume HUD (shots/). Layout is fine; the fixed-volume row and the no-guard status line look right.

## Not covered
- The menu in light mode.
- Plugging and unplugging devices.
- "No Output Available": Jump Connect starts streaming to any Jump device made default, so it never goes idle.
- Launch at Login.

## Progress
Nearly complete. 2 open issues: 1 medium (#18), 1 low (#17, waiting for release). 0 reopened, no regressions.

## What users will notice
- New installs guard the Jump drivers and pick your real speakers (#14).
- No more "muted" icon or dead 0% slider on Jump and HDMI (#15).
- The update reminder comes once per version (#16).
- Switching outputs no longer piles up background listeners (#9).
- VoiceOver labels (#17) arrive once v1.3.12 is released.
