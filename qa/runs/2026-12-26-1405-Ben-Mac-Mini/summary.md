# QA run 2026-12-26-1405-Ben-Mac-Mini (computer Ben-Mac-Mini, by benny2168), mode quick (first run, so whole repo)

- Rechecked: 0 (no issues labeled "to check").
- New: 8 filed: #4 #5 #6 #7 #11 (medium), #8 #9 #10 (low).
- Not covered: all site-test web testers (native macOS app, no website). There was no runtime check of the HUD, because the current output device has no volume control and switching the user's audio would disrupt it. The bugs were confirmed by reading the code.
- Progress: **in progress**. Advertised features (HUD, fast fallback block) don't work, there are no tests or CI (#1, #3), and the updater has no failure handling.

## What users will notice
Nothing changed since the last QA (this is the first run). Once fixed: the volume HUD will appear, there will be one notification per session end, and the app will keep working when the preferred speakers are unplugged.
