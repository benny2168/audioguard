# AudioGuard Project Instructions

## Overview
AudioGuard is a native macOS menu bar utility written in Swift that monitors macOS CoreAudio routing, manages Jump Desktop virtual audio switching, and enforces user-defined fallback audio priorities.

## Org & Deployment
- Org: **Abraham (personal)**. Repo `benny2168/audioguard`; not an MTCD app, so no MTCD rules or keys apply.
- No server deploy (no Portainer/Authentik/NPM). It installs locally on each Mac with `install.sh` or the in-app updater.
- **Release process (`/fix-issues` deploy step):** `install.sh` and the in-app updater pull from GitHub `/releases/latest`, which is only published when a `v*` tag is pushed (`.github/workflows/release.yml`). After bumping `src/Info.plist` and pushing `main`, always `git tag vX.Y.Z && git push origin vX.Y.Z` and verify the GitHub Release (`AudioGuard-vX.Y.Z-src.tar.gz` + `.sha256`) is live before labeling an issue `"to check"`.

## QA
- Issue ID prefix: `AUD-` (for example `[AUD-001]`); continue numbering from the highest existing number.

## Architecture
- `src/main.swift`: Core application containing CoreAudio event listeners, Jump Desktop streaming detection engine, and AppKit NSStatusItem menu bar UI.
- `src/Info.plist`: Application bundle metadata (`LSUIElement = true`).
- `install.sh`: One-click local and remote installer that compiles with `swiftc`, codesigns, and installs to `/Applications/AudioGuard.app`.
- `build.sh`: Local build script.
- `uninstall.sh`: Uninstallation script.

## Core Rules & Patterns
- Zero external dependencies (uses standard macOS Swift, Cocoa, CoreAudio, UserNotifications, ServiceManagement).
- Ad-hoc codesigning enabled for frictionless local deployment without requiring an Apple Developer Team certificate.
