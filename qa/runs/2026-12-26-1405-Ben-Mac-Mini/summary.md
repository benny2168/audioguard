# QA run 2026-12-26-1405-Ben-Mac-Mini (computer Ben-Mac-Mini, by benny2168), mode quick (first run, so whole repo)

- Rechecked: 0 (no issues labeled "to check").
- New: 8 filed: #4 #5 #6 #7 #11 (medium), #8 #9 #10 (low).
- Not covered: all site-test web testers (native macOS app, no website). There was no runtime check of the HUD, because the current output device has no volume control and switching the user's audio would disrupt it. The bugs were confirmed by reading the code.
- Progress: **in progress**. Advertised features (HUD, fast fallback block) don't work, there are no tests or CI (#1, #3), and the updater has no failure handling.

## What users will notice
Nothing changed since the last QA (this is the first run). Once fixed: the volume HUD will appear, there will be one notification per session end, and the app will keep working when the preferred speakers are unplugged.

## Live menu test (added)
A test copy pressed its own menu items through AppKit (`performActionForItem`); see `live/menu-test-hook.diff` and `live/menu-test.log`.
- Pass: output/input switching, Preferred Fallback Output/Input pickers, ⌘R (switches output + input), Hidden Outputs (hides from lists and pickers), Block toggle off/on, Notifications toggle, Guarded toggle, choosing a guarded driver as preferred (unguards it, by design).
- Fail: #8 (slider leaves output muted after an outside mute). #6 seen again in the menu: no preferred item ticked, title says "(Preferred Device)", and status still says "Active & Guarding".
- Seen once, not filed: the idle Jump mic reported `running=1` right after it became the default output, so AudioGuard left it alone. It switched back normally in 4 later tries.
- Not tested: Check for Updates (opens a blocking alert on your screen), the updater install path (#7), and a real session ending (#5).
