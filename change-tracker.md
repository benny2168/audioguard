# Change Tracker

## 2026-12-29 - Version 1.3.16: Revert Menu-Selected Guarded Devices When Session Ends
- **Refs:** #26 (`[AUD-023]`)
- **Root Cause (#26):** `GuardedSelectionTracker.recordOutputSessionEnded` and `recordInputSessionEnded` returned `false` early without clearing `userSelectedOutputUID` / `userSelectedInputUID`, keeping idle fallback suppressed permanently even after a session ran and disconnected on a menu-chosen guarded driver.
- **Fix (#26):** Updated `recordOutputSessionEnded` and `recordInputSessionEnded` (plus `clearMenuSelectionsForStopped`) in `src/AudioGuardLogic.swift` to clear `userSelectedOutputUID` / `userSelectedInputUID` on session end and follow the normal `autoRevertOnDisconnect` path while preserving idle pre-session suppression (#18); also recorded already-running guarded devices in `previouslyRunningGuardedUIDs` inside `handleDefaultOutputChange` / `handleDefaultInputChange` in `src/AudioGuardEngine.swift`.
- **Validation:** `./tests/run_tests.sh` (including pick → run → stop → revert unit tests), `./build.sh`, `codesign -v`, `audit-security.mjs`, `audit-pii.mjs`, local `/Applications/AudioGuard.app` install, and GitHub Release `v1.3.16` verification.

## 2026-12-29 - Version 1.3.15: Filter Jump Drivers by Direction & Automatic Input Fallback
- **Refs:** #24 (`[AUD-021]`), #25 (`[AUD-022]`)
- **Root Cause (#24):** Both Jump Desktop drivers report input and output channels in CoreAudio, so `AppDelegate` listed `"Jump Desktop Microphone"` under output menus and `"Jump Desktop Audio"` under input menus.
- **Fix (#24):** Added `DeviceListFilter.menuOutputs(from:)` and `DeviceListFilter.menuInputs(from:)` in `src/AudioGuardLogic.swift` to exclude `"Jump Desktop Microphone"` from output lists and `"Jump Desktop Audio"` from input lists across `OUTPUT DEVICES`, `INPUT DEVICES`, `Preferred Fallback Output/Input`, and `Hidden Outputs/Inputs`.
- **Root Cause (#25):** `AudioGuardEngine.revertInputToPreferred(reason:)` returned early when `preferredInputUID` was `nil` (default on new installs), leaving the mic on the idle Jump driver after a session.
- **Fix (#25):** Added `FallbackSelector.orderedFallbackInputs(...)` in `src/AudioGuardLogic.swift` and updated `revertInputToPreferred(reason:)` to fall back to the first unguarded, visible, non-virtual input when `preferredInputUID` is `nil` or disconnected.
- **Validation:** `./tests/run_tests.sh` and `./build.sh` passed.

## 2026-12-29 - Version 1.3.14: Menu Polish & Modularize src/main.swift
- **Refs:** #21 (`[AUD-018]`), #22 (`[AUD-019]`), #23 (`[AUD-020]`)
- **Fix (#22):** Split `src/main.swift` (1,639 lines) into `src/AudioManager.swift`, `src/VolumeHUD.swift`, `src/AudioGuardEngine.swift`, `src/UpdateManager.swift`, `src/AppDelegate.swift`, and `src/main.swift` (entry point) in a dedicated behavior-preserving commit.
- **Root Cause (#21):** `AppDelegate.updateMenu()` always rendered `"⚡ Switch to Preferred Audio (...)"` as enabled with `⌘R` even when the current default output already matched `preferredOutputUID`.
- **Fix (#21):** When `currentOut.uid == targetDev.uid`, `updateMenu()` now shows `"✓ On Preferred Audio (<name>)"` disabled with no action/shortcut.
- **Root Cause (#23):** `Preferred Fallback Input` submenu only listed input devices and `setPreferredInput(_:)` ignored `nil`, so a chosen preferred input could never be cleared back to `nil`.
- **Fix (#23):** Added a `"None"` item (checked when `preferredInputUID == nil`) at the top of `Preferred Fallback Input` and updated `setPreferredInput(_:)` to clear `preferredInputUID = nil` when selected.
- **Validation:** `./tests/run_tests.sh` and `./build.sh` passed.

## 2026-12-29 - Version 1.3.13: Honor Menu-Chosen Guarded Devices, Per-Channel Mute/Listeners & Repair Notice
- **Refs:** #18 (`[AUD-015]`), #19 (`[AUD-016]`), #20 (`[AUD-017]`)
- **Root Cause (#18):** `selectOutputDevice` and `selectInputDevice` set the system default device without recording that the user chose it in AudioGuard's menu, so `handleDefaultOutputChange` / `handleDefaultInputChange` (after 0.2 s) and `pollGuardedDevices` (after 1.5 s) treated an idle menu-selected guarded driver as an unwanted macOS fallback; additionally, output and input shared a single `endedSessionSuppressedUIDs` set that `handleDefaultOutputChange` wiped on any unguarded output switch.
- **Fix (#18):** Added `GuardedSelectionTracker` in `src/AudioGuardLogic.swift` and routed menu selections through `AudioGuardEngine.selectOutputDeviceFromMenu(uid:)` / `selectInputDeviceFromMenu(uid:)` and `restorePreferredNow()`, keeping deliberate menu selections active independently for output and input until switched to another device, manually restored, or toggled in Guarded Virtual Drivers.
- **Root Cause (#19):** `AudioManager.setMuted(_:)` fell back to `mElement = 1` only (leaving right channel unmuted on per-channel devices), and `attachOutputDeviceListeners` / `removeOutputDeviceListeners` only attached listeners on `kAudioObjectPropertyElementMain`.
- **Fix (#19):** Added `VolumePropertyResolver` in `src/AudioGuardLogic.swift`, updated `setMuted(_:)` and `getVolume()` to write/read both elements `1` and `2` when `main` is absent, and updated `attachOutputDeviceListeners` / `removeOutputDeviceListeners` to attach and remove listeners on elements `1` and `2` when no `main` property exists.
- **Root Cause (#20):** The one-time v1.3.10 startup repair in `StartupDefaultsResolver.resolve` silently re-guarded Jump Desktop drivers whenever `savedGuardedUIDs` was `[]`, without notifying users who had intentionally unchecked them on v1.3.1–v1.3.9.
- **Fix (#20):** Added `repairedGuardedNotificationBody` to `StartupDefaultsOutput` and posted a one-time `"Guarded Drivers Updated"` notification in `AudioGuardEngine.syncStartupDefaults()` explaining how to uncheck them under Guarded Virtual Drivers.
- **Release Reliability:** Switched `.github/workflows/release.yml` (which packages `git archive` source tarballs + `.sha256` checksums) from `macos-latest` to `ubuntu-latest` (`plistlib` + `sha256sum`) so tagged releases do not fail on GitHub's 15-minute `macos-latest` arm64 runner queue timeouts (`ci.yml` continues running full macOS Swift tests and app builds).
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `codesign -v`, `audit-security.mjs`, `audit-pii.mjs`, local `/Applications/AudioGuard.app` install, and GitHub Release `v1.3.13` verification.

## 2026-12-29 - Version 1.3.12: Fix VoiceOver Labels on Mute Button & Volume Slider
- **Refs:** #17 (`[AUD-014]`)
- **Root Cause:** `updateVolumeControls(state:)` set `muteButton?.image` with `accessibilityDescription: nil`, causing VoiceOver to fall back to the SF Symbol's default `"Volume Higher"` description after any volume change, and `createVolumeControlView(state:)` never set an accessibility label on `volumeSlider`.
- **Fix:** Set `accessibilityDescription` and `setAccessibilityLabel(...)` on `muteButton` to `"Mute"` / `"Unmute"` / `"Fixed volume"` in both `createVolumeControlView(state:)` and `updateVolumeControls(state:)`, and set `slider.setAccessibilityLabel("Volume")` in `createVolumeControlView(state:)`.
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `audit-security.mjs`, `audit-pii.mjs`, and GitHub Release `v1.3.12` verification.

## 2026-12-29 - Version 1.3.11: Fix Fixed-Volume Output Icon/Slider & Deduplicate Update Notifications
- **Refs:** #15 (`[AUD-012]`), #16 (`[AUD-013]`)
- **Root Cause (#15):** `AudioManager.getVolume()` returned `(0.0, false)` when an output device (such as HDMI or Jump Desktop Audio) lacked `kAudioDevicePropertyVolumeScalar`, causing `updateStatusIcon()` to treat `volume == 0` as muted (`speaker.slash.fill`) and the menu slider to show `0%` while ignoring drags.
- **Fix (#15):** Introduced `VolumeState` and `VolumeDisplayHelper` in `src/AudioGuardLogic.swift`; `AudioManager.getVolume()` now checks `AudioObjectHasProperty` and `AudioObjectIsPropertySettable` on elements `main`, `1`, and `2` to set `hasVolumeControl`. Fixed-volume outputs now show `speaker.fill` in the menu bar, disable the slider and mute button, display `"Fixed volume"`, and suppress the floating volume HUD.
- **Root Cause (#16):** `UpdateManager.checkForUpdates(silent:)` posted a new macOS notification on every 15-minute silent check while an update was available, without tracking which version was already announced.
- **Fix (#16):** Added `UpdateNotificationPolicy` in `src/AudioGuardLogic.swift` and persisted `lastNotifiedUpdateVersion` in `UserDefaults.standard` so silent checks notify only once per new remote version while keeping the menu's `"🚀 Update Available"` banner visible.
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `audit-security.mjs`, `audit-pii.mjs`, and GitHub Release `v1.3.11` verification passed.

## 2026-12-29 - Version 1.3.10: Fix First-Run Guarded Drivers & Real Preferred Output Selection
- **Refs:** #14 (`[AUD-011]`)
- **Root Cause:** In `AudioGuardEngine.start()`, the v1.3.1 cleanup migration ran before first-run `guardedDeviceUIDs` seeding, persisting an empty `[]` on clean installs so Jump Desktop drivers were never guarded; `preferredOutputUID` initialization then accepted the active unguarded Jump virtual output instead of a real hardware output.
- **Fix (#14):** Extracted startup defaults and migration logic into `StartupDefaultsResolver` in `src/AudioGuardLogic.swift` so clean installs guard Jump Desktop drivers first, never pick a virtual or Jump device as initial `preferredOutputUID` (preferring current real output → `BuiltInSpeakerDevice` → first real output), repair broken v1.3.1–v1.3.9 empty-guarded/Jump-preferred defaults once, poll guarded devices immediately on `start()`, and show `"⚪ AudioGuard: No Drivers Guarded"` when `guardedDeviceUIDs` is empty.
- **Validation:** `./tests/run_tests.sh` (including 8 new startup/migration & `UserDefaults` tests), `./build.sh`, `codesign -v`, `audit-security.mjs`, `audit-pii.mjs`, and GitHub Release `v1.3.10` verification passed.

## 2026-12-26 - Version 1.3.9: Remove CoreAudio Volume/Mute Listeners via C Proc API
- **Refs:** #9 (`[AUD-006]`)
- **Root Cause:** `AudioObjectRemovePropertyListenerBlock` does not remove Swift closures stored in `volumeListenerBlock`/`muteListenerBlock` because Swift re-bridges the closure on each call, causing duplicate listeners to pile up on every output switch.
- **Fix (#9):** Replaced `AudioObjectAddPropertyListenerBlock` / `AudioObjectRemovePropertyListenerBlock` in `attachOutputDeviceListeners` / `removeOutputDeviceListeners` with `AudioObjectAddPropertyListener` / `AudioObjectRemovePropertyListener` using a static `AudioObjectPropertyListenerProc` and `Unmanaged.passUnretained(self).toOpaque()`.
- **Validation:** `./tests/run_tests.sh`, `swiftc` release build, `audit-security.mjs`, and `audit-pii.mjs` passed.

## 2026-12-26 - Version 1.3.8: Publish GitHub Release & Document Tagging in Deploy Step
- **Refs:** #13 (`[AUD-010]`)
- **Root Cause:** `.github/workflows/release.yml` only triggers on `v*` tag pushes, and v1.3.6 / v1.3.7 were committed to `main` without pushing matching tags, leaving `/releases/latest` on v1.3.5.
- **Fix (#13):** Bumped version to `1.3.8`, documented the mandatory `git tag vX.Y.Z && git push origin vX.Y.Z` release step in `agent.md`, and published the `v1.3.8` GitHub Release so `install.sh` and the in-app updater receive all fixes since v1.3.5.
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `audit-security.mjs`, `audit-pii.mjs`, and live GitHub `/releases/latest` verification passed.

## 2026-12-26 - Version 1.3.7: Automatic Preferred Fallback Input Guarding
- **Refs:** #12 (`[AUD-009]`)
- **Fix (#12):** Wired `AudioManager.shared.onDefaultInputChanged` to `AudioGuardEngine.handleDefaultInputChange(current:)`, extended `pollGuardedDevices()` to check `getDefaultInputDevice()` for guarded session-end and idle fallback, and added `revertInputToPreferred(reason:)` so `preferredInputUID` is automatically restored when a guarded virtual mic is idle or its session ends.
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `audit-security.mjs`, `audit-pii.mjs`, and local `/Applications/AudioGuard.app` install passed.

## 2026-12-26 - Version 1.3.6: Volume Unmute, Listener Cleanup & Device Cache
- **Refs:** #8 (`[AUD-005]`), #9 (`[AUD-006]`), #10 (`[AUD-007]`)
- **Fix (#8):** Removed cached `AudioManager.isMuted` in favor of live `getVolume().isMuted` in `setVolume(_:)`, and updated `sliderChanged(_:)` to refresh controls via `updateVolumeControls(vol:muted:)`.
- **Fix (#9):** Stored `volumeListenerBlock` and `muteListenerBlock` on `AudioManager` and added `removeOutputDeviceListeners()` before attaching listeners to a new `currentOutputID`.
- **Fix (#10):** Added `cachedDevices` in `AudioManager.getAllDevices()` invalidated on `kAudioHardwarePropertyDevices`, and removed the redundant 2 s `updateStatusIcon()` timer.
- **Validation:** `./tests/run_tests.sh`, `./build.sh`, `audit-security.mjs`, `audit-pii.mjs`, and local `/Applications/AudioGuard.app` install passed.

## 2026-12-26 - Version 1.3.5: Pinned Release Updater, SHA-256 Verification & Failure Recovery
- **Refs:** #7 (`[AUD-004]`), #11 (`[AUD-008]`)
- **Fix (#7):** Added `set -euo pipefail`, `trap` cleanup, `stderr` pipe capture, and `process.terminationHandler` to `UpdateManager.performUpdate()` so failed downloads or installs reset `isUpdating = false`, refresh the menu, and show an error alert instead of staying stuck on "Installing...".
- **Fix (#11):** Added `UpdateReleaseParser` in `src/AudioGuardLogic.swift`, switched `UpdateManager` and remote `install.sh` from unpinned `main.tar.gz` to pinned GitHub `/releases/latest` assets with `.sha256` verification and `Info.plist` version matching, and added `.github/workflows/release.yml` to publish tagged `v*` source tarballs + `.sha256` checksums.
- **Validation:** `./tests/run_tests.sh` (including new `UpdateReleaseParser` tests), `./build.sh`, `codesign -v`, `bash -n install.sh`, `audit-security.mjs` all passed; installed to `/Applications/AudioGuard.app` and published `v1.3.5` release.

## 2026-12-26 - Version 1.3.4: CI Workflow, Unit Tests & Main Branch Protection
- **Refs:** #1 (`No CI configured`), #2 (`Default branch 'main' is not protected`), #3 (`No test files found`)
- **Fix (#3):** Extracted pure `AudioDevice`, `VersionComparator`, and `FallbackSelector` logic into `src/AudioGuardLogic.swift`, updated `build.sh` and `install.sh` to compile `src/*.swift`, and added `tests/AudioGuardTests.swift` + `tests/run_tests.sh`.
- **Fix (#1):** Added `.github/workflows/ci.yml` running `./tests/run_tests.sh` and `./build.sh` on `macos-latest` for pushes and PRs targeting `main`.
- **Fix (#2):** Enabled GitHub branch protection on `main` requiring `build-and-test` status checks on PRs and blocking force pushes/deletions (`enforce_admins: false`).
- **Validation:** `./tests/run_tests.sh` passed, `./build.sh` & `codesign -v` passed, installed to `/Applications/AudioGuard.app`, CI run verified green.

## 2026-12-26 - Version 1.3.3: Listener Fan-out, Single Disconnect Revert & Fallback Chain
- **Refs:** #4 (`[AUD-001]`), #5 (`[AUD-002]`), #6 (`[AUD-003]`)
- **Fix (#4):** Converted `AudioManager` callbacks (`onDevicesChanged`, `onDefaultOutputChanged`, `onDefaultInputChanged`, `onVolumeChanged`) from single closures to arrays so `AppDelegate` no longer overwrites `AudioGuardEngine`'s floating HUD and fast ~200 ms fallback-blocking handlers.
- **Fix (#5):** Returned after Case 1 in `pollGuardedDevices()` to prevent double revert/notifications when a guarded session ends, and tracked `endedSessionSuppressedUIDs` so disabling `Auto-Revert on App Disconnect` is honored even while `Block Guarded Drivers as Auto-Fallback` is enabled.
- **Fix (#6):** Added ordered fallback output resolution (`preferredOutputUID` → `lastNonVirtualOutputUID` → visible real output → visible output → any unguarded output) with a one-shot failure notification, plus updated menu title and status line (`🟠 Preferred output not connected — pick one`) when the saved preferred output is missing.
- **Validation:** Built cleanly with `./build.sh`, verified signature with `codesign -v build/AudioGuard.app`, installed to `/Applications/AudioGuard.app`.

## 2026-09-15 - Version 1.3.2: Direct Git Archive Tarball Updater
- **Fix:** Switched one-click installer and background updater to download the live GitHub repository archive tarball (`main.tar.gz`), eliminating raw Fastly CDN caching delays completely.

## 2026-09-15 - Version 1.3.1: Dante DVS & Audio Interface Guard Sanitization
- **Fix:** Prevented professional audio drivers (such as Dante Virtual Soundcard / DVS, Loopback, BlackHole) from being auto-guarded. Auto-guarding is now strictly scoped to remote desktop streaming drivers (e.g., Jump Desktop).
- **Refinement:** Clarified status indicator to distinguish "Remote Desktop Session" from other guarded streams.

## 2026-09-15 - Version 1.3.0: GitHub Update Detection & Direct In-App Updater
- **Feature Additions:**
  - **Auto-Update Engine:** Created `UpdateManager` that periodically checks GitHub for new versions of AudioGuard via `Info.plist`.
  - **Dynamic Menu Option:** When a new version is detected on GitHub, a prominent action item (`🚀 Update Available: vX.X.X - Click to Install`) is dynamically injected at the top of the menu bar dropdown.
  - **One-Click In-App Updating:** Clicking the update banner executes a background installer that compiles the newest release, replaces the app bundle, and relaunches AudioGuard automatically.
  - **Manual Update Checking:** Added "Check for Updates..." and version information at the bottom of the menu.
- **Validation:**
  - Compiled and launched `/Applications/AudioGuard.app`.
  - Verified menu structure, update check network routine, and version reflection.

## 2026-09-15 - Version 1.2.0: App Icon, Loopback Fallback & Hidden Device Management
- **Fixes & Enhancements:**
  - **Menu Bar Status Label:** Removed text clutter (`Remote`) from the menu bar button, maintaining a clean volume/speaker status icon.
  - **Custom App Icon:** Integrated high-resolution custom app branding icon into `.app` bundle Resources (`AppIcon.icns`) and `Info.plist`.
  - **Loopback & Virtual Fallback Support:** Unlocked virtual audio devices (such as Loopback) to be designated as preferred fallback outputs/inputs.
  - **Hidden Device Management:** Added cascaded submenus below Guarded Virtual Drivers for "👁️‍🗨️ Hidden Outputs" and "👁️‍🗨️ Hidden Inputs". Checked devices are cleanly hidden from the main device lists and preferred fallback pickers.
  - **Updated Installers:** Updated `build.sh` and `install.sh` to package `AppIcon.icns` and handle smooth app relaunch.
- **Validation:**
  - Built with `./build.sh` and installed via `./install.sh`.
  - Verified menu bar icon without text clutter, custom icon packaging, and device hiding logic.

## 2026-09-15 - Version 1.1.0: Full Sound Control & Floating HUD
- **Feature Additions:**
  - Added interactive system volume slider and mute toggle directly in the menu bar dropdown.
  - Added iOS-style floating volume HUD capsule with glassmorphism, progress track, and percentage readout for keyboard shortcut adjustments.
  - Moved "⚡ Switch to Preferred Audio Now" (`⌘R`) to the top row.
  - Added direct Output and Input device selection lists for instant switching.
  - Added "🛡️ Guarded Virtual Drivers" submenu allowing users to check/uncheck individual virtual drivers (Jump Desktop, Microsoft Teams, Zoom, Loopback, BlackHole, Parrot, etc.).
- **Validation:**
  - Compiled and launched `/Applications/AudioGuard.app`.
  - Verified live volume slider adjustments, menu bar icon dynamic updates, and device switching.

## 2026-09-15 - Initial Release v1.0.0
- **Feature:** Created AudioGuard for macOS to prevent virtual audio driver hijacking and auto-revert on Jump Desktop disconnect.
