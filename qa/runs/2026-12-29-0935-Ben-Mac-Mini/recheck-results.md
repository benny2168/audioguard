# Recheck results (test copy of main @ fb36caf = v1.3.11 + VoiceOver labels; bundle id com.benabraham.AudioGuard.qa, own settings)

## #9 listeners
5 round trips Mac mini Speakers <-> ROG PG248Q. Per round on speakers: volume change fired 2,2 callbacks; mute 1; unmute 1 (same every round).
With ROG as output, two volume changes on Mac mini Speakers fired 0 callbacks.

## #14 first run
Fresh start, Jump Desktop Audio as output (x2), and fresh start with speakers as output:
guardedDeviceUIDs = (Jump mic, Jump audio); preferredOutputUID = BuiltInSpeakerDevice; menu "Switch to Preferred Audio (Mac mini Speakers)".
Broken v1.3.9 state (guarded=(), preferred=Jump, cleanup flag set) repaired on launch to the same values.
Unchecking both drivers shows "⚪ AudioGuard: No Drivers Guarded" and stays unchecked.

## #15 fixed-volume outputs
Jump Desktop Audio and ROG PG248Q: status icon speaker.fill (no slash), slider disabled, label "Fixed volume", mute button "Fixed volume". See shots/statusicons.png, jump-menu.png, rog-menu.png.
Mac mini Speakers: 20/50/90% show wave 1/2/3, muted shows slash; slider and mute button work.

## #16 update notification
Version faked to 1.3.0: launch check + 3 silent checks = 1 notification; relaunch + silent check = 0; manual Check for Updates still shows the alert.
Changing lastNotifiedUpdateVersion to 1.3.10 (a "new" version) gave exactly 1 more notification over 2 checks.

## #17 VoiceOver labels (main only, not released)
Speakers: mute button 'Mute' -> 'Unmute' after mute -> 'Mute'; slider accessibility label 'Volume'. Fixed-volume outputs: 'Fixed volume'.
