# Moyo

A native Mac app and screensaver that runs live Gray-Scott reaction-diffusion patterns on the GPU, for anyone who wants a calm, generative screen while idle and behind their desktop.

Bundle id: `com.rosskeen.moyo` (decided by the agent; the old screensaver used `com.rosskeen.Moyo`).

## Replaces
The old Moyo `.saver` (screensaver only, settings that often did not apply) and macOS's built-in screensavers and wallpapers.

## Main jobs
1. Watch the patterns in a window or full screen.
2. Use Moyo as the screensaver and as a live desktop wallpaper, on one display or all of them.
3. Pick the template and colours, from the menu bar or the Settings window, and see the change right away everywhere.

## Data
Settings only, no database. Stored by the app in `/Users/Shared/Moyo/`; the screensaver only reads them.
- Template: Digital Clock, Analog Clock, Tiled Waves, Cellular Membrane, Reaction Waves.
- Display setting: which display, its template, its palette, on or off as wallpaper.
- Palette: a Macintosh preset (Red, Orange, Yellow, Green, Blue, Purple, Gray, Dark Gray, Spectrum, Classic), or cycle through all colours.
- Clock: show or hide, font (from a few bundled open-licence fonts).
- Pause rules: battery, Low Power Mode, heat, full-screen app, desktop covered, sleep or lock (each on or off).

## Shape
- Menu bar item while running in the background, with no Dock icon.
- Opening the main window or Settings turns it into a regular app with a Dock icon; closing them goes back to the menu bar.
- Window and full-screen viewer.
- Screensaver as a private app extension (`com.apple.screensaver`, as Aerial 4.0 does), with a public `.saver` as the fallback.
- Live wallpaper as one desktop-level window per display.
- macOS 26 or later, Apple Silicon only (every M1 or later Mac). Local data, works offline, no accounts.
- Open source on GitHub, free. Signed with a free Apple Development certificate (or ad hoc), not notarized; the README explains "Open Anyway".

## System hooks
- Menu bar item, launch at login.
- Screensaver: the app extension, plus the `.saver` fallback with a watchdog for stuck `legacyScreenSaver` processes.
- Desktop-level wallpaper windows on every display and Space, rebuilt when displays change.
- Pause signals: power source, Low Power Mode, thermal state, window occlusion, full screen, sleep and lock.
- Idle time and hot corners stay in macOS: Moyo shows the current values and opens the right System Settings page.

## Reference
None for the look. Aerial is the reference for how the app and screensaver extension fit together (see `docs/research/platform.md`).

## Look
Native Mac app with the system accent colour, because Moyo's own look is the patterns; the windows around them should feel built-in.

## Not in version one
- Custom four-stop colour ramps (presets and cycling only).
- Other scenes: CrossRhythm charging scenes, the Garden City 3D scene.
- Shortcuts and scripting, Lock Screen wallpaper, the private wallpaper extension (`com.apple.wallpaper`).
- Downloading fonts; editing the simulation's feed and kill numbers.
