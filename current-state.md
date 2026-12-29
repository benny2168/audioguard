# Current State

## Active Status
- Version: 1.3.12
- Repository: `benny2168/audioguard`
- Deployed on: Mac Studio (Apple M2 Max, macOS 26.3)
- Application Path: `/Applications/AudioGuard.app`
- CI: GitHub Actions (`macos-latest`, `build-and-test` job) + `release.yml` on `v*` tags + `main` branch protection enabled

## What is Working
- Complete Menu Bar sound controller with interactive volume slider and mute toggle.
- Clean Menu Bar icon with volume/mute states (no text clutter).
- Custom app branding icon embedded into `.app` bundle (`AppIcon.icns`).
- Pinned GitHub Release update detection (`/releases/latest`) & verified in-app updater (SHA-256 + `Info.plist` version check, `set -euo pipefail`, `terminationHandler` error recovery).
- Tagged release workflow (`.github/workflows/release.yml`) publishing `AudioGuard-vX.Y.Z-src.tar.gz` and `.sha256` assets.
- Support for virtual outputs (such as Loopback) as designated Preferred Fallback Outputs.
- Cascaded "👁️‍🗨️ Hidden Outputs" and "👁️‍🗨️ Hidden Inputs" submenus to cleanly hide unwanted audio devices from the main menu and fallback pickers.
- iOS-style floating volume HUD animating on volume keyboard shortcut changes.
- Direct output and input device switcher lists with active selection checkmarks.
- "⚡ Switch to Preferred Audio Now" placed at the top of the menu (`⌘R`).
- Dynamic virtual driver discovery and multi-select guarding submenu.
- Automatic reversion on session disconnect and fallback prevention.
- Launch at login and macOS User Notifications.
- Menu bar listener arrays so `AudioGuardEngine` and `AppDelegate` both receive output/volume events (floating HUD + fast ~200 ms fallback blocking).
- Single revert + notification on guarded session disconnect; `Auto-Revert on App Disconnect` toggle honored even while `Block Guarded Drivers as Auto-Fallback` is enabled.
- Multi-step fallback chain when `preferredOutputUID` is disconnected (preferred → last non-virtual → visible real output → visible output → any unguarded output), with one-shot failure notification and accurate menu status.
- Unit test suite (`tests/run_tests.sh`, `tests/AudioGuardTests.swift`) covering virtual driver detection, version comparison, fallback output selection, release metadata parsing, and startup defaults/migration (`StartupDefaultsResolver` in `src/AudioGuardLogic.swift`).
- Clean first-run seeding of Jump Desktop guarded drivers and real (non-virtual, non-Jump) `preferredOutputUID` selection, one-time v1.3.10 repair for prior empty-guarded installs, and accurate `"⚪ AudioGuard: No Drivers Guarded"` status when no drivers are selected.
- Accurate menu bar icon (`speaker.fill`) and disabled `"Fixed volume"` menu slider/mute state on output devices without settable `kAudioDevicePropertyVolumeScalar` (e.g. HDMI displays, Jump Desktop Audio).
- Once-per-version silent update notifications (`lastNotifiedUpdateVersion` in `UserDefaults`) so 15-minute periodic update checks do not spam duplicate banners.
- Tested and running live in the macOS Menu Bar.
