# QA run 2026-12-26-1751-Ben-Mac-Mini (quick)

Computer: Ben-Mac-Mini · Run by: benny2168 · App: AudioGuard v1.3.7 (installed and a test copy with log lines, see test-hooks.diff)

## Rechecked (9 "to check")
- Closed as fixed: #1 CI, #2 branch protection, #3 tests, #7 updater error recovery, #8 slider unmute, #10 rescans, #11 pinned and verified updater, #12 mic switch-back.
- Reopened: #9. Volume callbacks still pile up (12, then 14, 16, 18 after each output round trip). `AudioObjectRemovePropertyListenerBlock` doesn't remove the stored Swift block; the C function-pointer API does (listener-remove-results.txt).

## New
- #13 [AUD-010] (medium): v1.3.6 and v1.3.7 have no tag or release, so the updater and installer still give v1.3.5.

## Not filed (notes)
- With no Preferred Fallback Input chosen (the default), the input switch-back does nothing. Output falls back on its own, input doesn't. Possible enhancement.
- The device list is cached until the device list changes, so a device that renames itself (the Glinet mic shows "Capture Inactive") keeps its old name in the menu until then. Not reproduced as a problem.

## Not covered
- "No Output Available" notification (needs every real output unplugged).
- Cache refresh on physical plug and unplug.

## What users will notice
- The volume slider unmutes the Mac when you drag it up.
- A failed in-app update shows "Update Failed" with the reason, instead of hanging on "Installing...".
- If you've picked a Preferred Fallback Input, your mic switches back to it when a guarded Jump mic is idle or its session ends.
- AudioGuard uses less background CPU.
- Not yet for anyone updating from GitHub: the latest release is still v1.3.5 (#13).
