# Moyo stories

Built from `docs/BRIEF.md`, `docs/research/market.md` and `docs/research/platform.md`. No reference app, so `Screens:` names the snapshot pages that will show each story.

Checks: `[snap]` snapshot, `[unit]` unit test, `[self]` in-app self-test, `[manual]` a person must try it.

Snapshot pages: `viewer` (main window), `viewer-fullscreen`, `menu` (menu bar menu), `settings-look`, `settings-displays`, `settings-screensaver`, `settings-power`, `settings-general`.

Lessons from the old screensaver are carried as acceptance lines, marked *(old fix)*.

## M1 Viewer: the patterns in a window

### S-001 Open Moyo and see a pattern
As the user, I open Moyo and a window shows the Digital Clock template running.
Screens: viewer
Acceptance:
- [snap] The window shows a moving reaction-diffusion field within one second of opening, light and dark.
- [self] The simulation runs at half the drawable size and uses one shared Metal device and command queue.
- [unit] The timestep is `min(elapsed × 60 × 0.8, 0.8)`, so `delta × 0.2097 × 4 < 1` always holds. *(old fix: higher caps diverged to NaN)*
- [self] Every kernel clamps U and V to 0...1 after each step. *(old fix)*
- [self] Shaders load with `makeDefaultLibrary(bundle:)` from the code's own bundle, not `Bundle.main`. *(old fix: a saver's main bundle is the host)*
- [self] Frames are driven by `NSView.displayLink`, not CVDisplayLink.
- [self] If Metal setup fails, the window shows a short message instead of crashing, and the failure is logged to the `com.rosskeen.moyo` subsystem. *(old fix)*
UX:
- Flow: open Moyo from Finder, Launchpad or Open Moyo in the menu -> Moyo window opens at its last size -> pattern starts at once. Way back: Close (⌘W) leaves Moyo in the menu bar.
- Surface: new window (a place people keep open beside their work).
- States: running pattern only, no empty state. Starting: last frame or black, never a spinner (under half a second). Error: centred text "Unable to draw the pattern." with "This Mac's graphics could not be started." below it.
- Words: window title is the template name (Window menu, Mission Control); the toolbar shows no title text, the Template pop-up says where you are (docs/DESIGN.md).
- Access: VoiceOver reads the pattern as an image, "Pattern: Digital Clock, Classic palette". Reduce Motion: the pattern still moves (it is the content); no other transitions.
Status: done

### S-002 Switch template from the window
As the user, I pick another template in the window's toolbar and the field restarts with it.
Screens: viewer
Depends: S-001
Acceptance:
- [snap] The toolbar picker lists the five templates by name; the current one is checked.
- [unit] Each start uses a fresh random seed, so two starts of the same template differ. *(old fix)*
- [self] Switching templates restarts the field within one frame.
UX:
- Flow: toolbar Template menu, or View > Template, or ⌘1 to ⌘5 -> pick a template -> pattern restarts with it, title updates. Way back: pick the previous template.
- Surface: toolbar pop-up menu (changes one value on screen); the same list in the View menu.
- States: the current template has a checkmark. No empty or error state.
- Words: menu title "Template"; items Digital Clock, Analog Clock, Tiled Waves, Cellular Membrane, Reaction Waves; tooltip "Choose the pattern's template".
- Access: keyboard ⌘1 to ⌘5 and the View menu; VoiceOver "Template, Digital Clock, pop-up button".
Status: done

### S-003 Digital Clock template
As the user, I see the current time as walls the pattern flows around.
Screens: viewer
Depends: S-002
Acceptance:
- [snap] HH:MM digits are visible as clean walls, centred.
- [unit] The clock mask stores 255 for wall pixels, so the shader's `> 0.5` test passes. *(old fix: a byte of 1 made the digits dissolve)*
- [unit] The digits change on the minute.
- [unit] Feed 0.037, kill 0.060, 5×5 Laplacian, 4 steps per frame.
Status: done

### S-004 Analog Clock template
As the user, I see clock hands as walls, with calmer chemistry near them.
Screens: viewer
Depends: S-002
Acceptance:
- [snap] Hour, minute and second hands and the hub are visible; the second hand sweeps smoothly.
- [unit] The starting seed is a ring outside the second hand's reach, so the walls never erase it and V never reaches 0 everywhere. *(old fix: a centre seed died)*
- [unit] Feed and kill shift from 0.037 / 0.060 in open space to 0.014 / 0.054 near the hands.
- [self] After 2,000 steps the field is still alive (some V above 0.1).
Status: done

### S-005 Tiled Waves template
As the user, I see a lattice that shifts from holes in the centre to mazes at the edges.
Screens: viewer
Depends: S-002
Acceptance:
- [snap] The field fills the window with a lattice pattern; colours run dark to bright (inverted ramp).
- [unit] At most 8% of seed cells are left empty and seed radii are 0.22 to 0.32, so the centre never burns out. *(old fix)*
- [self] After 2,000 steps the centre region is still alive.
Status: done

### S-006 Cellular Membrane template
As the user, I see cells grow out from the centre and keep splitting and merging.
Screens: viewer
Depends: S-002
Acceptance:
- [snap] One off-centre blob grows outward; colours are inverted like Tiled Waves.
- [unit] Feed only drifts down and kill only drifts up from the Holes preset, with a phase that varies across the screen, so the field never floods solid. *(old fix)*
- [self] After 5,000 steps the mean V stays below the flood level (0.2; a flooded Holes field sits near 0.24).
Status: done

### S-007 Reaction Waves template
As the user, I see two layers: a maze that steers a wave layer on top.
Screens: viewer
Depends: S-002
Acceptance:
- [snap] Layer B shows at three scales, blended; layer A steers it but is not drawn, as in the old screensaver.
- [unit] Layer B's seed is shifted half a cell from layer A's, so it starts in A's gaps, not in its own lethal zone. *(old fix: layer B died)*
- [unit] Layer B's feed and kill stay between Chaos (0.026 / 0.051) and Waves (0.014 / 0.045). *(old fix: kill 0.0819 killed it)*
- [self] After 2,000 steps both layers are still alive.
Status: done

### S-008 Pick a palette
As the user, I pick a Macintosh palette and the pattern recolours at once.
Screens: viewer, settings-look
Depends: S-001
Acceptance:
- [snap] The palette picker shows Classic and the nine Macintosh palettes with a colour swatch each.
- [unit] Each palette produces a four-stop ramp with ascending thresholds.
- [self] Changing the palette recolours the next frame without restarting the field.
UX:
- Flow: toolbar Palette menu, or View > Palette, or Settings > Look -> pick a palette -> pattern recolours at once. Way back: pick the previous palette.
- Surface: toolbar pop-up menu with swatches (changes one value on screen); the same choice on the Look page of Settings.
- States: the current palette has a checkmark. No empty or error state.
- Words: menu title "Palette"; items Classic, Red, Orange, Yellow, Green, Blue, Purple, Gray, Dark Gray, Spectrum under a "Macintosh" section; tooltip "Choose the pattern's colours".
- Access: each swatch is paired with its name, so meaning never rests on colour alone; VoiceOver "Palette, Classic, pop-up button".
Status: done

### S-009 View full screen
As the user, I press Control-Command-F and the pattern fills the screen.
Screens: viewer-fullscreen
Depends: S-001
Acceptance:
- [snap] Full screen shows only the pattern, no window chrome.
- [manual] The pointer hides after two seconds still.
- [self] The simulation is rebuilt at the new size without a black frame.
- [manual] Esc or Control-Command-F leaves full screen.
UX:
- Flow: View > Enter Full Screen, ⌃⌘F, or the green window button -> pattern fills the display, toolbar and pointer hide -> Esc, ⌃⌘F or View > Exit Full Screen returns to the window.
- Surface: the Moyo window in full screen (system behaviour, no new surface).
- States: moving the pointer to the top shows the menu bar and toolbar, as in any full-screen app.
- Words: Apple's "Enter Full Screen" / "Exit Full Screen".
- Access: keyboard-only enter and exit; VoiceOver reads the same pattern label as the window.
Status: done

### S-010 Settings survive a restart
As the user, I quit and reopen Moyo and it shows the same template and palette.
Screens: viewer
Depends: S-002, S-008
Acceptance:
- [unit] Settings are written to `/Users/Shared/Moyo/settings.json` and read back identically.
- [unit] A missing or damaged file falls back to built-in defaults (Digital Clock, Classic).
- [unit] Reading and writing from four threads at once neither crashes nor tears a value. *(old fix: one view per display raced on settings)*
- [self] After each save a Darwin notification `com.rosskeen.moyo.settings-changed` is posted.
Status: done

## M2 Menu bar: Moyo in the background

### S-011 Run from the menu bar
As the user, I close Moyo's window and it keeps running as a menu bar item with no Dock icon.
Screens: menu
Depends: S-010
Acceptance:
- [manual] The menu shows the current template and palette, Open Moyo, Settings, and Quit. (Snapshot mode cannot open a menu bar menu: it blocks the app, and a full menu bar can hide the item.)
- [self] With no window open the activation policy is `.accessory`.
UX:
- Flow: close the Moyo window (⌘W, red button) -> Dock icon goes, the menu bar item stays -> click it for the menu. Way back: Open Moyo.
- Surface: menu bar extra with a standard menu (a few related choices; no panel needed).
- States: always has content. The icon is the SF Symbol `circle.hexagongrid`, a template image, so it follows the menu bar's colour.
- Words: "Open Moyo" (⌘0), "Settings…" (⌘,), "Quit Moyo" (⌘Q); the current template and palette as the first items.
- Access: VoiceOver reads the item as "Moyo"; every item is reachable with the arrow keys.
Status: done

### S-012 Open the window from the menu bar
As the user, I choose Open Moyo or Settings and the window comes to the front with a Dock icon.
Screens: menu, viewer
Depends: S-011
Acceptance:
- [self] Opening a window switches to `.regular` and the window becomes key; closing the last one switches back to `.accessory`.
- [manual] Settings opens in front even when another app is active.
UX:
- Flow: menu bar > Open Moyo (⌘0), or Settings… -> Dock icon appears, the window comes to the front and is key. Way back: close it.
- Surface: the existing Moyo window and Settings window.
- States: if the window is already open it just comes forward; no second window.
- Words: "Open Moyo", "Settings…".
- Access: keyboard ⌘0 and ⌘, from the menu; focus lands in the window, with no focus ring (`.noInitialFocus()`).
Status: done

### S-013 Switch template and palette from the menu bar
As the user, I pick a template or palette straight from the menu.
Screens: menu
Depends: S-011
Acceptance:
- [manual] Template and Palette submenus list every choice with the current one checked.
- [self] A choice here is saved and every running surface picks it up within one second.
UX:
- Flow: menu bar > Template or Palette -> pick -> the pattern changes everywhere it runs. Way back: pick the previous one.
- Surface: submenus of the menu bar extra (the same lists as View > Template and View > Palette).
- States: the current choice is checked.
- Words: "Template" and "Palette" submenus; items as in the toolbar; palettes under a "Macintosh" section.
- Access: arrow keys and Return; swatches always beside their names.
Status: done

### S-014 Cycle through all colours
As the user, I turn on Cycle Colours and the palette sweeps red → orange → yellow → green → blue → purple, 15 seconds each.
Screens: settings-look, menu
Depends: S-008
Acceptance:
- [unit] The tint eases between neighbours (smoothstep) and passes exactly through each Macintosh colour.
- [unit] The sweep follows a monotonic clock, so it does not restart when the template changes. *(old fix)*
- [snap] The palette picker is dimmed while cycling is on.
UX:
- Flow: Settings > Look > Cycle Colours, or the menu bar's Cycle Colours -> the colours start sweeping; the Palette picker dims. Way back: turn it off; the chosen palette returns.
- Surface: a switch on the Look page (changes one value), and a checkmark item in the menu bar menu and View menu.
- States: on, the Palette pop-ups are disabled and keep showing the saved palette.
- Words: "Cycle Colours"; description "Sweeps through the Macintosh colours, 15 seconds each."
- Access: the switch has the label "Cycle Colours"; Reduce Motion does not stop it (it is the content's colour, not interface motion).
Status: done

### S-015 Show or hide the clock and pick its font
As the user, I hide the clock, or pick one of the bundled fonts for it.
Screens: settings-look
Depends: S-003, S-004
Acceptance:
- [snap] A Show Clock switch and a font picker with the bundled open-licence fonts, each shown in its own face.
- [self] Hiding the clock clears the Digital Clock mask at once. *(old fix: old digits stayed)*
- [self] Hiding the clock also removes the Analog Clock hands. *(old fix: the setting was ignored there)*
- [unit] Fonts load from the app bundle; no network is used.
UX:
- Flow: Settings > Look > Show Clock off -> the digits or hands vanish at once and the pattern fills their place. Clock Font -> pick a font -> the digits redraw in it.
- Surface: a switch and a pop-up on the Look page (each changes one value).
- States: with Show Clock off, Clock Font is disabled. Templates without a clock ignore both.
- Words: "Show Clock", "Clock Font"; each font name drawn in its own face.
- Access: the switch and pop-up have labels; font names are text, not images.
Status: todo
Note: Show Clock is built (Settings > Look). Clock Font waits for the owner to choose which open-licence fonts to bundle and to approve downloading them.

### S-016 Launch at login
As the user, I turn on Open at Login in Settings.
Screens: settings-general
Depends: S-011
Acceptance:
- [snap] The switch reflects `SMAppService.mainApp.status`, including after it was turned off in System Settings.
- [manual] After logging out and in, Moyo is in the menu bar.
UX:
- Flow: Settings > General > Open at Login on -> macOS registers Moyo; turning it off in System Settings shows here as off. Way back: turn it off.
- Surface: a switch on the General page (changes one value).
- States: if macOS needs approval, a note under the switch, "Allow Moyo in System Settings > General > Login Items.", with a button "Open Login Items".
- Words: "Open at Login".
- Access: the switch has the label "Open at Login".
Status: done

## M3 Screensaver

### S-017 Check the screensaver extension works on this Mac
As the developer, I run a minimal Moyo screensaver extension on macOS 26 with two displays before building the real one.
Screens: none (probe)
Acceptance:
- [manual] Registered with `pluginkit -a`, it appears in System Settings → Wallpaper and draws on both displays.
- [manual] It reads a file in `/Users/Shared/Moyo/` through a temporary-exception entitlement.
- [manual] It runs when signed with a free Apple Development certificate; result noted in `docs/research/platform.md`.
Status: todo

### S-018 Use Moyo as the screensaver
As the user, I click Use as Screensaver in Settings and Moyo becomes the screensaver.
Screens: settings-screensaver
Depends: S-017, S-010
Acceptance:
- [snap] The Screensaver page shows whether Moyo is the current screensaver and a Use as Screensaver button.
- [self] The button registers the extension (one location only) and selects it through PaperSaver.
- [manual] The screensaver starts on every display with the saved template and palette.
- [unit] Teardown happens in `viewDidMoveToWindow(nil)` and `deinit`; nothing relies on `stopAnimation` or `isPreview`.
Status: todo

### S-019 Screensaver follows settings changes
As the user, I change the template in Moyo while the screensaver preview is open and the preview changes.
Screens: settings-screensaver
Depends: S-018
Acceptance:
- [self] The extension re-reads settings on the Darwin notification and falls back to defaults if the file is missing.
- [manual] The change shows in the System Settings preview without a restart. *(old fix: settings did not apply)*
Status: todo

### S-020 Fallback screensaver for Macs where the extension does not run
As the user, I install the Moyo `.saver` from Settings when the extension is not available.
Screens: settings-screensaver
Depends: S-018
Acceptance:
- [snap] The Screensaver page offers Install Classic Screensaver, with one line on when to use it.
- [self] The bundle's `NSPrincipalClass` matches the view's `@objc` name, and the Metal layer is a sublayer, not the backing layer. *(old fixes: saver never loaded; black screen)*
- [self] The `.saver` exits on `com.apple.screensaver.willstop`.
- [manual] Settings changes reach the running `.saver`.
Status: todo

### S-021 Stop a stuck classic screensaver
As the user, I never come back to a stuck screensaver process after using the fallback.
Screens: none
Depends: S-020
Acceptance:
- [self] When the fallback is in use, the app ends a `legacyScreenSaver` still running a few seconds after the screensaver stopped.
- [self] The watchdog is off when the extension is in use.
Status: todo

### S-022 See when the screensaver starts
As the user, I see the idle time and hot corners macOS uses and open their settings.
Screens: settings-screensaver
Depends: S-018
Acceptance:
- [snap] The page shows the current idle time and any hot corner set to Start Screen Saver.
- [manual] Change Idle Time opens System Settings → Lock Screen; Change Hot Corners opens Desktop & Dock.
Status: todo

## M4 Live wallpaper

### S-023 Check the wallpaper window behaves on this Mac
As the developer, I run a desktop-level window probe before building the feature.
Screens: none (probe)
Acceptance:
- [manual] On macOS 26 it sits above the wallpaper and below desktop icons, on every Space, with full-screen apps, Stage Manager and "click wallpaper to reveal desktop". Results noted in `docs/research/platform.md`.
- [manual] `occlusionState` turns off `.visible` when the desktop is covered.
Status: todo

### S-024 Turn on the live wallpaper
As the user, I turn on Live Wallpaper and the pattern runs behind my desktop icons.
Screens: settings-displays, menu
Depends: S-023, S-010
Acceptance:
- [snap] A Live Wallpaper switch in Settings and in the menu.
- [self] One window per display at desktop level + 1, joining all Spaces, ignoring mouse events.
- [manual] Desktop icons stay clickable and draggable.
Status: todo

### S-025 Choose displays and a template per display
As the user, I choose Main Display Only, All Displays, or a template and palette for each display.
Screens: settings-displays
Depends: S-024
Acceptance:
- [snap] The Displays page lists each display by name with its own template and palette pickers.
- [self] The same choices apply to the wallpaper and the screensaver on that display.
Status: todo

### S-026 Displays come and go
As the user, I plug in or remove a display and the wallpaper follows.
Screens: none
Depends: S-024
Acceptance:
- [self] Windows are rebuilt about 0.3 s after `didChangeScreenParametersNotification`.
- [manual] A display plugged in gets its saved settings, or the main display's if it is new.
Status: todo

## M5 Power: pause when it should

### S-027 Pause when hidden
As the user, Moyo stops drawing when its wallpaper is covered or a full-screen app is in front.
Screens: settings-power
Depends: S-024
Acceptance:
- [snap] The Power page has a switch for each pause rule.
- [self] A wallpaper window that is not visible draws no frames.
- [manual] Activity Monitor shows near-zero GPU for Moyo behind a full-screen app.
Status: todo

### S-028 Pause on battery and Low Power Mode
As the user, Moyo pauses (or lowers its frame rate) on battery or in Low Power Mode, as I set it.
Screens: settings-power
Depends: S-027
Acceptance:
- [self] Power source changes and `NSProcessInfoPowerStateDidChange` apply within one second.
- [unit] Each rule can be turned on or off on its own.
Status: todo

### S-029 Pause when the Mac is hot
As the user, Moyo pauses when the thermal state is serious or critical.
Screens: settings-power
Depends: S-027
Acceptance:
- [self] `thermalStateDidChangeNotification` pauses and resumes drawing.
Status: todo

### S-030 Pause while asleep or locked
As the user, nothing runs while the display sleeps or the screen is locked, apart from the screensaver itself.
Screens: settings-power
Depends: S-027
Acceptance:
- [self] Screen sleep and session lock notifications pause the viewer and wallpaper.
Status: todo

### S-031 Measure energy
As the developer, I measure Moyo's energy use before claiming any numbers.
Screens: none
Depends: S-028
Acceptance:
- [manual] Activity Monitor Energy Impact recorded for each template, as wallpaper, on battery, on an M1 or later Mac; results in `docs/research/platform.md`.
Status: todo

## M6 Polish

### S-032 App icon
As the user, I see a Moyo icon in the Dock, Finder and Settings.
Screens: all
Acceptance:
- [snap] The icon reads clearly in light, dark and tinted looks.
Status: todo

### S-033 README for building and opening
As someone downloading Moyo, I read how to build it or allow it with Open Anyway.
Screens: none
Acceptance:
- [manual] README covers requirements (macOS 26, Apple Silicon), building, Open Anyway, choosing the screensaver, and logs.
Status: todo

## Later
- Custom four-stop colour ramps.
- CrossRhythm charging scenes; Garden City 3D scene.
- Shortcuts and scripting, Lock Screen wallpaper.
- The private wallpaper extension (`com.apple.wallpaper`) for wallpaper-to-screensaver continuity.
- Auto-updates.

## Dropped
- Accounts, sync, sharing: one person, one Mac.
- Mac App Store, payments, watermarks: open source and free; private API rules out the store anyway.
- Downloading fonts: bundled fonts only.
- Editing feed and kill numbers: each template keeps its tuned values.
- Moyo's own idle timer and hot corners: macOS owns these.
