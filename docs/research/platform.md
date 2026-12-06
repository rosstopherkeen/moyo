# Platform: screensaver, wallpaper, renderer, menu bar

Research for Moyo. Done 2026-12-06.
[V] verified in a source, [K] from knowledge, [U] unverified, test first.

Question: how do the `.saver`, live wallpaper, Metal renderer and menu bar app work on macOS 26+, and how do app and saver share settings? Decision it informs: project and bundle shape, and how settings flow.

## Findings

### Screensaver (.saver)

- Third-party savers still load in-process inside Apple's sandboxed `legacyScreenSaver.appex`. Apple's DTS calls this model hard to maintain [V](https://developer.apple.com/forums/thread/797121).
- No newer public screensaver API in macOS 26; feature requests FB6363533, FB19235887 [V](https://developer.apple.com/forums/thread/787444).
- Aerial 4 runs as an app extension through a private Apple screensaver API, which fixes the black screens but can break on any update [V](https://newreleases.io/project/github/AerialScreensaver/Aerial/release/v3.9.9a6).
- The saver's `~/Library/Application Support` is redirected into `~/Library/Containers/com.apple.ScreenSaver.Engine.legacyScreenSaver/Data/...`; it cannot write outside it [V](https://github.com/AerialScreensaver/ScreenSaverMinimal), [V](https://developer.apple.com/forums/thread/738547).
- `ScreenSaverDefaults` stores a ByHost plist inside that container [V](https://developer.apple.com/documentation/screensaver/screensaverdefaults.md).
- App Groups are not available: a `.saver` has no entitlements of its own; the host's sandbox applies [V](https://developer.apple.com/forums/thread/839190). (One review track suggested App Groups; this verified source says no.)
- On the macOS 27 beta, an outside app could no longer read or write the saver's container plist, even with sudo. DTS suggests a plist at the real home `~/Library/Application Support/<Product>/` plus a distributed notification, but warns the sandbox might still block it. Reported to work: writes in `/Users/Shared/...`; reads of `/Library/Preferences` through `CFPreferences` with `kCFPreferencesAnyUser` [V](https://developer.apple.com/forums/thread/839190).
- Lifecycle bugs since Sonoma: `stopAnimation` only fires for the Settings preview; a new view is made on every start and old ones keep running (FB19204084); the process never quits. Workaround: listen for `com.apple.screensaver.willstop`, then `exit(0)` or idle old instances [V](https://wadetregaskis.com/how-to-make-a-macos-screen-saver/), [V](https://github.com/AerialScreensaver/ScreenSaverMinimal). `exit(0)` on willstop caused relaunches in one Tahoe beta [V](https://github.com/JohnCoates/Aerial/issues/1396).
- Tahoe bugs, unfixed through 26.1: two instances when opened from Wallpaper, one with the wrong `isPreview` (FB19201567); savers don't show on the second monitor (FB19206021); black screen until reboot; options sheet didn't open in a beta; Screen Saver pane moved under Wallpaper [V](https://developer.apple.com/forums/thread/787444).
- One view instance per display; savers can be set per screen since Sonoma [V](https://github.com/AerialScreensaver/ScreenSaverMinimal).
- Distribution: Developer ID signing and notarization; notarize a DMG and staple the `.saver`. Aerial installs the saver from its app [V](https://wadetregaskis.com/how-to-make-a-macos-screen-saver/).
- Some maintainers run a watchdog in the companion app that kills stuck `legacyScreenSaver` processes [V](https://github.com/JohnCoates/Aerial/issues/1396).

| Settings channel | Saver can read | App can write | Risk |
| --- | --- | --- | --- |
| ScreenSaverDefaults (container) | Yes | Only unsandboxed app; blocked on 27 beta | High |
| App Group | No | n/a | Not possible |
| Plist at real `~/Library/Application Support/Moyo` | Yes per DTS, untested | Yes | Medium [U] |
| `/Users/Shared/Moyo` | Yes | Yes | Low, inelegant [V] |
| Distributed notification (live change) | Yes | Yes | Low [V] |

### How Aerial uses the private screensaver API

Read from Aerial's source and developer docs on 2026-12-06.

- Two private routes exist; Aerial has used both [V](https://github.com/AerialScreensaver/Aerial#app-extension):
  - **Route A, screensaver app extension** (`com.apple.screensaver` extension point, since macOS 10.15). An `.appex` inside the app, subclassing three ScreenSaver.framework classes declared in a private header. "Much of the old API is retained." Aerial 4.0 used this. Minimal sample: [AppexSaverMinimal](https://github.com/AerialScreensaver/AppexSaverMinimal) [V].
  - **Route B, wallpaper extension** (`com.apple.wallpaper` extension point, private `WallpaperExtensionKit.framework`). Registers as both a dynamic wallpaper and a screensaver. Aerial 4.1 moved here for seamless wallpaper-to-saver continuity. Loaded with `dlopen`, private XPC protocols, private `CAContext` remote rendering, and a method swizzle to make snapshots work on macOS 26 [V](https://github.com/AerialScreensaver/Aerial/blob/main/WallpaperExtension/Aerial4WallpaperExtension.swift). Much more complex and fragile.
- Route A facts [V](https://aerialscreensaver.github.io/developers/appex-lifecycle/), [V](https://aerialscreensaver.github.io/developers/appex-distribution/):
  - The extension runs in its own sandboxed process, not inside `legacyScreenSaver`. One process serves every display (one view controller per screen). Two processes per selection: System Settings (preview, Options sheet) and WallpaperAgent (draws). The agent's process is long-lived and reused.
  - `startAnimation` is reliable on macOS 27.2; `stopAnimation` is not sent to released views, so tear down in `viewDidMoveToWindow(nil)` and `deinit`. Aerial 4.0 found start/stop unreliable on 14/15. On 26, only the Settings pane behaviour was tested.
  - Entitlements: extension sandboxed, plus temporary mach-lookup exceptions for `com.apple.CARenderServer` and `com.apple.CoreDisplay.master` (needed on 14/15; 27.2 worked without). Host app unsandboxed.
  - Registration: `pluginkit -a <appex>`; activation through System Settings (Wallpaper pane on 26+) or the [PaperSaver](https://github.com/AerialScreensaver/PaperSaver) package, because the old `defaults` plist no longer sets the screensaver. Several registered copies (DerivedData, /Applications, an archive) make the system load the wrong one, or give a black screen; keep one location and remove extras with `pluginkit -r`. After a rebuild, `killall WallpaperAgent`.
  - Not on the Mac App Store (private API).
- Settings sharing in Aerial: the wallpaper extension has a temporary-exception entitlement for read-write on `/Users/Shared/`, reads settings and a `wallpaper-control.json` there, and listens for a Darwin notification for live changes [V](https://github.com/AerialScreensaver/Aerial/blob/main/WallpaperExtension/Aerial4WallpaperExtension.entitlements). The app cannot write into an extension's own container.
- Not answered by any source: whether a Route A extension signed with a free Apple Development certificate or ad hoc runs on other people's Macs. The docs only describe Developer ID + notarization [U].

### Live wallpaper

- Borderless window at `CGWindowLevelForKey(.desktopWindow) + 1`, `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]`, `ignoresMouseEvents = true`: above the real wallpaper, below desktop icons [V](https://raw.githubusercontent.com/maxches99/NeonDrift/main/Sources/NeonDrift/main.swift).
- One window per `NSScreen`; rebuild on `didChangeScreenParametersNotification` after ~0.3 s [V](https://raw.githubusercontent.com/Raunik2/LivePaper/main/Sources/LivePaperApp.swift).
- Pause by `occlusionState.contains(.visible)` [V](https://developer.apple.com/documentation/appkit/nswindow/occlusionstate-swift.property.md). Accuracy under full-screen apps, Stage Manager and "click wallpaper to reveal desktop" is [U].
- Power: `ProcessInfo.isLowPowerModeEnabled` + change notification [V](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled.md); battery via IOKit power sources [V]; `thermalState` [K].
- Plash is no longer open source; its window code couldn't be read [V](https://github.com/sindresorhus/Plash).

### Renderer

- `NSView.displayLink(target:selector:)` (macOS 14+) follows the view's display and stops when hidden [V](https://developer.apple.com/documentation/appkit/nsview/displaylink(target:selector:).md). CVDisplayLink (what old Moyo uses) is deprecated since macOS 15 [V](https://gitlab.com/qemu-project/qemu/-/issues/2575).
- `preferredFrameRateRange` lets the system cap the rate; Low Power and heat can lower it [V](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange.md).
- Shaders load with `makeDefaultLibrary(bundle:)` from the code's own bundle; in a saver `Bundle.main` is the host [V](https://developer.apple.com/documentation/metal/mtldevice/makedefaultlibrary(bundle:).md).
- Compiling the same sources into app and saver avoids loading a framework inside the saver [K].
- One MTLDevice and command queue shared across views is normal [K].

### Menu bar app with window and Settings

- `MenuBarExtra` (macOS 13+) works with a `WindowGroup`; `isInserted:` lets people hide it [V](https://developer.apple.com/documentation/swiftui/menubarextra.md).
- Menu-bar-only (LSUIElement) apps' windows often don't come forward; switch activation policy to `.regular` while a window is open [V](https://developer.apple.com/forums/thread/832795). Opening Settings from MenuBarExtra needs a workaround [V](https://steipete.me/posts/2025/showing-settings-from-macos-menu-bar-items/).
- Launch at login: `SMAppService.mainApp.register()`; status can read `.notFound` after the user turns it off [V](https://developer.apple.com/forums/thread/760186).

| Surface | Host view | Frame clock | Main risk |
| --- | --- | --- | --- |
| Window / full screen | NSView + CAMetalLayer | view.displayLink | Low |
| Wallpaper (per display) | Same | view.displayLink + pause rules | Spaces, Stage Manager, occlusion [U] |
| .saver | ScreenSaverView + Metal subview | Own display link, not animateOneFrame | macOS 26 host bugs [V] |
| Menu bar | MenuBarExtra | n/a | Activation, Settings focus |

## Decisions

Agreed with the user on 2026-12-06 unless marked proposed.

1. Screensaver uses the private app-extension route (Route A, `com.apple.screensaver`), with a public `.saver` kept as a fallback. Because Route A runs outside `legacyScreenSaver`, which is where the black screens, duplicates and stuck processes come from [V]. Route B (`com.apple.wallpaper`) is not used: far more private API and swizzling for a continuity feature Moyo does not need. Planned test: a Route A probe on macOS 26 with two monitors [U].
2. Watchdog for stuck `legacyScreenSaver` processes, only when the `.saver` fallback is in use, following what other savers do: the saver shuts itself down on `com.apple.screensaver.willstop`, and the app ends a `legacyScreenSaver` that stays running [V].
3. Menu bar only while running in the background (no Dock icon). Opening the main window or Settings switches to a regular app (Dock icon, window comes forward); closing the last window switches back [V](https://developer.apple.com/forums/thread/832795).
4. One renderer: plain NSView + CAMetalLayer + `NSView.displayLink`, same sources compiled into the app, the extension and the `.saver`, shaders loaded by bundle. Because every surface gets one code path and deprecated CVDisplayLink goes away [V]. (Proposed.)
5. The app owns settings in `/Users/Shared/Moyo/`, the screensaver only reads them, and a Darwin notification announces live changes; the screensaver falls back to built-in defaults. Because App Groups are impossible, the app cannot write into an extension's container, and this is what Aerial ships [V]. Planned test: the Route A probe reads the file through a temporary-exception entitlement [U]. (Proposed.)
6. App unsandboxed, outside the Mac App Store, open source. No paid Developer account: free Apple Development certificate or ad hoc. Planned test: does a Route A extension signed this way run on a second Mac after "Open Anyway"? If not, the `.saver` fallback is what downloaders use [U].
7. Minimum macOS 26, Apple Silicon only (every M1 or later Mac can run 26).
8. Live wallpaper uses a desktop-level window, one per display, rebuilt on display changes. Planned test: a small probe with full-screen apps, Stage Manager and desktop click before building the feature [U]. (Proposed.)

## Open questions

- None blocking the brief. The [U] items above are tests for the first milestone.
