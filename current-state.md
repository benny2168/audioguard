# Current State

## Active Status
- Version: 1.3.13
- Repository: `benny2168/audioguard`
- Deployed on: Mac Studio (Apple M2 Max, macOS 26.3)
- Application Path: `/Applications/AudioGuard.app`
- CI: GitHub Actions (`ci.yml` on `macos-latest` for `build-and-test`, `release.yml` on `ubuntu-latest` for `v*` source tarball + `.sha256` releases) + `main` branch protection enabled

## What is Working
- Complete Menu Bar sound controller with interactive volume slider, mute toggle, and VoiceOver labels (`"Mute"`/`"Unmute"`/`"Fixed volume"` and `"Volume"`).
- Per-channel (`mElement = 1` & `2`) fallback support for `getVolume()`, `setVolume(_:)`, `setMuted(_:)`, and CoreAudio volume/mute property listeners (`VolumePropertyResolver`) on audio interfaces without a main-element control.
- Deliberate menu device choices (`GuardedSelectionTracker` via `selectOutputDeviceFromMenu` / `selectInputDeviceFromMenu`) stay selected without being reverted by auto-fallback or idle polling, with independent output/input tracking until another device is chosen or `"⚡ Switch to Preferred Audio"` (`⌘R`) is triggered.
- Clean first-run seeding of Jump Desktop guarded drivers and real `preferredOutputUID` selection, plus a one-time notification when the v1.3.10 startup repair re-guards Jump Desktop drivers from an existing empty list.
- Clean Menu Bar icon with volume/mute states (including `speaker.fill` and disabled `"Fixed volume"` controls on outputs without software volume).
- Custom app branding icon embedded into `.app` bundle (`AppIcon.icns`).
- Pinned GitHub Release update detection (`/releases/latest`), once-per-version silent update notifications, and SHA-256-verified in-app updater.
- Cascaded `"👁️‍🗨️ Hidden Outputs"` and `"👁️‍🗨️ Hidden Inputs"` submenus, floating iOS-style volume HUD, dynamic virtual driver discovery, multi-step output fallback chain, and unit test suite (`tests/run_tests.sh`).
