# Moyo

A native macOS app and screensaver that runs Gray-Scott reaction-diffusion
patterns in Metal. Apple Silicon only, macOS 26 or later. Open source, free.
Plan: `docs/BRIEF.md`, `docs/STORIES.md`, `docs/GLOSSARY.md`, `docs/research/`.

## Layout

- `project.yml` the XcodeGen spec. `Moyo.xcodeproj` is generated and not in git.
- `Moyo/` the app: `App.swift` (window, Settings, settings folder), `ContentView.swift`, `SettingsView.swift`, `Snapshot.swift`, `SelfTest.swift`, `UI/`.
- `Engine/` the pattern engine (Metal shaders, `MetalContext`, `PatternEngine`, `PatternView`), compiled into each target.
- `Packages/MoyoKit/` rules and data logic with no SwiftUI, AppKit or Metal. Tests in `Packages/MoyoKit/Tests/`.
- Later targets (added by their stories): the screensaver extension (S-017, S-018) and the Classic Screensaver `.saver` (S-020). They compile the same engine sources as the app; never load an embedded framework or `Bundle.module` from a screensaver, and load shaders with `makeDefaultLibrary(bundle:)` from the code's own bundle.
- `Icon/AppIcon.icon` the app icon. `build.sh` compiles it with `tools/make_icon.sh`.
- The old screensaver's code is in git history before the rebuild commit, for porting the shaders and their fixes.

## Build and check

- Build and install: `./build.sh` (`--open` restarts the app, `--debug` for a debug build). It refuses a build that is not arm64-only. Fix every warning it prints.
- Unit tests: `swift test --package-path Packages/MoyoKit --scratch-path ~/Library/Developer/Moyo/test-build`.
- Self-test: `tools/selftest.sh`, exit 0 when every check passes. Add a check in `SelfTest.swift` for every story with logic.
- Snapshots after every UI change: `tools/snap.sh` writes `/tmp/Moyo-shots/<page>-light.png` / `-dark.png` and `settings-<tab>-...`. Look at them.
- Snapshots and the self-test refuse to run without `APP_SETTINGS` pointing at /tmp. Never test against `/Users/Shared/Moyo/`.
- Grid: `tools/grid-lint.sh` and `swift tools/check-layout.swift /tmp/Moyo-shots/*-layout.json`. Both print PASS.
- A change is done when the build has no errors, tests and self-test pass, the grid checks pass, and you looked at the light and dark snapshots.
- Logs: subsystem `com.rosskeen.moyo` (`/usr/bin/log stream --predicate 'subsystem == "com.rosskeen.moyo"'`).

## Design rules

- Design rules: `design/DESIGN-SYSTEM.md`. Use its tokens; never raw colors, radii, or durations. Plan and command map: `docs/DESIGN.md`.
- Native Mac look with the system accent colour (`ThemeStore.defaultID = "system"`). The pattern is Moyo's own look; the windows around it stay Apple's.
- Use the words in `docs/GLOSSARY.md` and nothing else on screen. British spelling ("Colours").
- Spacing from `Space` in `UI/Grid.swift`, on a 4 pt grid. `.noInitialFocus()` on every window and sheet, `.fitsContent()` on Settings tabs.
- Settings: one tab per topic in `SettingsView.swift`, one grouped Form per tab.
- Every action has a menu bar item and a keyboard shortcut. SF Symbols for icons, `Label` for icon and text pairs.

## Skills

The bama plugin has a skill for each step: `mac-design`, `design-system`,
`layout-grid`, `ux-design`, `swift-swiftui`, `os-integrations`,
`performance`, `build-and-verify`, `test-mac-app`, `app-icon`,
`user-stories`, and `improve-loop`. Use them.

## Git

- One story per commit, with a message that says what the user can now do.
