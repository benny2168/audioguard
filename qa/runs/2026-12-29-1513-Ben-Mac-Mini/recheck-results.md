# Recheck results — test copy of main @ 80a0c5d (= v1.3.15), bundle id com.benabraham.AudioGuard.qa with its own settings

- #17: speakers mute button 'Mute' → 'Unmute' → 'Mute'; slider label 'Volume'; fixed-volume outputs 'Fixed volume'.
- #18: Jump Desktop Microphone picked from INPUT DEVICES stayed 5.5 s, with and without a preferred input, and across output switches. Jump Desktop Audio picked from OUTPUT DEVICES stayed (2/2). Setting the idle Jump mic from outside the menu is still reverted ("Prevented … auto-fallback").
- #19: code — setMuted now sets channels 1 and 2; listeners attach to channels 1/2 when there's no main element (VolumePropertyResolver + unit tests). No per-channel device here; on Mac mini Speakers (main element) 5 round trips to ROG gave 2 callbacks per volume change and 1 per mute/unmute every round, 0 while on ROG.
- #20: guardedDeviceUIDs=() + cleanup flag, no repair flag → one "Guarded Drivers Updated" notification, both drivers guarded. Relaunch: none. Fresh install: none.
- #21: on Mac mini Speakers the top item is "✓ On Preferred Audio (Mac mini Speakers)", disabled, no ⌘R. On ROG it is "⚡ Switch to Preferred Audio (Mac mini Speakers)" and works. shots/onpref-1-NSPopupMenuWindow.png
- #22: src/ split into AppDelegate 534, AudioGuardEngine 390, AudioGuardLogic 633, AudioManager 388, UpdateManager 248, VolumeHUD 112, main 8 lines. tests/run_tests.sh passes, build.sh builds.
- #23: Preferred Fallback Input → None at top, checked on a fresh install; picking Capture then None clears preferredInputUID.
- #24: OUTPUT DEVICES / Preferred Fallback Output / Hidden Outputs list no Jump Desktop Microphone; INPUT DEVICES / Preferred Fallback Input / Hidden Inputs list no Jump Desktop Audio. shots/jump-1-NSPopupMenuWindow.png
- #25: preferred input None; fresh start and 2 more tries moved the idle Jump mic to Capture Inactive within 3 s ("Input Restored").
