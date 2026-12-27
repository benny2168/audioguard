# QA run 2026-12-27-0210-Ben-Mac-Mini (quick)

Computer: Ben-Mac-Mini · Run by: benny2168 · Latest release: v1.3.8 · main: v1.3.9 · Installed: v1.3.7

## Rechecked
- #13 closed as fixed. v1.3.8 is the latest release, with tarball and .sha256. The updater script passes the checksum and version checks on it. agent.md documents the tag push.
- #9 not verified yet: the fix is in v1.3.9, but the v1.3.9 Release run (52052356989) was cancelled after 15 min with no steps run, so there is no v1.3.9 release. A local build of v1.3.9 passes: 2 callbacks per volume change after 4 output round trips (was 12, then 14, 16, 18), and 0 from the previous device. The label is left on.

## New
- None filed. Note: hosted macOS jobs were cancelled at 15 min before starting twice (CI on v1.3.4, Release on v1.3.9). Re-run when it happens.

## What users will notice
- The updater and installer now offer v1.3.8, with all fixes since v1.3.5.
- The listener fix (#9) reaches users once the v1.3.9 release is published.
