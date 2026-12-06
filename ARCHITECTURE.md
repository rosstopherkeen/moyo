# Moyo architecture

## Targets and layers

```text
Moyo.app (Moyo/)            SwiftUI window, toolbar, menus, Settings, self-test, snapshots
  └─ Engine/ (compiled in)  Metal: MetalContext, PatternEngine, PatternView, Shaders.metal
       └─ MoyoKit           pure logic: templates, recipes, starting fields, palettes,
                            clock face, settings file (no SwiftUI, AppKit or Metal)
```

Dependencies point down only. `Engine/` is source compiled into each target
(the screensaver targets will add the same files), never a framework, and
loads its shaders with `makeDefaultLibrary(bundle:)` from its own bundle.

## Engine

- `MetalContext.shared`: one device, queue, shader library and pipelines per process; nil when Metal cannot start.
- `PatternEngine`: the field at half the drawable size, ping-pong rg32Float textures (two layers for Reaction Waves), the wall mask, step encoding and the display pass. Chemistry numbers come from MoyoKit through `StepUniforms`.
- `PatternView`: an NSView with a CAMetalLayer sublayer, frames from `NSView.displayLink`. It reads the template each frame (`templateSource`) and carries the field over to a new size.

## Settings

`SettingsStore` (MoyoKit) reads and writes `/Users/Shared/Moyo/settings.json` under a lock and posts the Darwin notification `com.rosskeen.moyo.settings-changed` after each save. `AppModel` loads it at launch and saves on every change. `APP_SETTINGS` moves it to /tmp for tests.

## Checks

- Unit tests (MoyoKit): chemistry, recipes, seeds, palettes, clock face, settings.
- Self-test (app): runs the real shaders on the GPU: clamping, survival, walls, switching, resizing, palettes, notifications.
- Snapshots: `viewer`, `viewer-unavailable`, `viewer-fullscreen`, every Settings tab.

Review notes: docs/architecture-review-2026-12-06.md.
