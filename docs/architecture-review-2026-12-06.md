# Architecture review, 2026-12-06 (after M1)

About 2,700 lines across the app, Engine and MoyoKit; no file passes 300 lines.
The structure is sound for M1. Nothing here is `Strong`, so nothing was
refactored unattended.

## Field uploads while the GPU is still drawing  [Worth exploring, done]

Files: Engine/PatternEngine.swift (`load`, `setMask`), Engine/PatternView.swift
Signal: state written by the CPU into textures the GPU may still be reading.
Problem: field and mask textures use shared storage and are filled with
`replace(region:)`. A template switch, a resize or a new clock minute writes
them on the main thread while the previous frame's command buffer can still
be running, so one frame may mix old and new data. Not seen in snapshots yet.
Proposal: upload through the next command buffer instead: a staging texture
plus a blit encoded before the steps, or wait on the last command buffer
(`waitUntilCompleted`) before `replace`.
Benefits: restart, resize and clock walls are exact by construction.
Proof of same behavior: self-test (switch, resize, clock walls), snapshots.
Plan: 1) keep the last committed command buffer in the engine; 2) wait on it
in `load` and `setMask`; 3) measure the frame time on a template switch.

## The view takes settings from the app's model  [Worth exploring]

Files: Engine/PatternView.swift, Moyo/PatternCanvas.swift
Signal: before a big feature (S-017/S-018, the screensaver).
Problem: `PatternView` gets its template from `templateSource` and its ramp
from SwiftUI. The screensaver has no `AppModel`; it must read
`SettingsStore` and reload on the Darwin notification.
Proposal: one small "what to show" input for the view, e.g.
`var settings: () -> MoyoSettings`, with two adapters: the app's model, and
a `SettingsStore` that reloads on `com.rosskeen.moyo.settings-changed`.
Benefits: the saver reuses `PatternView` unchanged; one test adapter.
Proof of same behavior: self-test switch and palette checks.
Plan: do it as the first step of S-017, where the second adapter appears.

## Formulas written twice: Swift and Metal  [Speculative]

Files: Packages/MoyoKit/Sources/MoyoKit/Recipe.swift (`CellularDrift`,
`ReactionWaves`), Engine/Shaders.metal
Problem: the drift and layer-B pull exist in both languages so unit tests can
check them; an edit to one can miss the other.
Proposal: none yet. The GPU self-test (alive and flood checks) already catches
a broken shader; a shared C header would add build complexity for two lines.

Done: the engine keeps the last command buffer it sent (`commit`) and every
write or read-back waits for it first (`waitForGPU`). Self-test: "a new field
waits for the frame still on the GPU".

## Top recommendation

Field uploads while the GPU is still drawing, before M3, because the
screensaver will switch templates and sizes more often than the window.

## Considered, not recommended

- Splitting `EngineChecks.swift` (219 lines): small, and only the self-test uses it.
- A protocol over `MetalContext`: one adapter, and the GPU checks need the real device.
