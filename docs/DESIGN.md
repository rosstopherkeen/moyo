# Moyo design plan

Written with the `mac-design` skill, 2026-12-06. Rules: bama `mac-design/design-rules.md`.

## Feeling
Calm. The pattern is the only thing that moves; everything around it is quiet, native and gets out of the way. No transitions of our own, no badges, no colour in the chrome except the system accent.

## Archetype
Menu bar extra + one main window + Settings window (+ the screensaver and live wallpaper, which have no UI of their own).
- In the background Moyo is a menu bar extra only (S-011).
- The Moyo window is a single-pane viewer: no sidebar (navigation is one level, rule 4). The pattern fills the whole content area.
- The Settings window holds everything that is set once and left: palette details, displays, screensaver, power, login.

## Information architecture
- Moyo window: the pattern, with a toolbar of two pop-up menus over it: Template and Palette (S-002, S-008). Nothing else.
- Settings tabs, in Apple's order (General first, then the look, then one per feature):
  1. General (`gearshape`): Open at Login (S-016).
  2. Look (`paintpalette`): Palette, Cycle Colours, Show Clock, Clock Font (S-008, S-014, S-015).
  3. Displays (`display.2`): Live Wallpaper, Main Display Only / All Displays, template and palette per display (S-024, S-025).
  4. Screensaver (`moon.stars`): Use as Screensaver, Classic Screensaver, idle time and hot corners (S-018 to S-022).
  5. Power (`bolt`): the pause rules (S-027 to S-030).
  General has one row for now. It stays as its own tab because every Mac app keeps login behaviour there (rule 54 prefers more than three rows per tab; accepted on purpose).

## Command map

| Command | Menu | Shortcut | Also in |
| --- | --- | --- | --- |
| About Moyo | Moyo | | |
| Settings… | Moyo | ⌘, | menu bar extra |
| Quit Moyo | Moyo | ⌘Q | menu bar extra |
| Close | File | ⌘W | |
| Digital Clock … Reaction Waves | View > Template | ⌘1 … ⌘5 | toolbar, menu bar extra |
| Classic, Red … Spectrum | View > Palette | none (ten items; pick from the menu) | toolbar, menu bar extra, Settings > Look |
| Cycle Colours | View | none | Settings > Look, menu bar extra |
| Show Clock / Hide Clock | View | none | Settings > Look |
| Show Toolbar / Hide Toolbar | View | ⌥⌘T | |
| Enter Full Screen / Exit Full Screen | View | ⌃⌘F | green window button |
| Live Wallpaper (on/off) | menu bar extra | none | Settings > Displays |
| Open Moyo | menu bar extra, Window | ⌘0 | Dock icon when running |
| Minimize, Zoom, Bring All to Front | Window | ⌘M | |

No command takes over a standard shortcut. Edit menu stays (system default) for text fields in Settings.

## Empty states
- Moyo window: none. It always shows a running pattern. If Metal cannot start: centred "Unable to draw the pattern." with "This Mac's graphics could not be started." (S-001).
- Settings tabs: never empty once their stories are built. Until then each shows one line naming the stories that fill it.
- Displays tab with one display: shows that display only; the per-display rows appear when a second display is connected.

## Window chrome
- The toolbar shows no title text (`.toolbar(removing: .title)`): the Template pop-up already says where you are, and template names like "Cellular Membrane" are longer than a title should be (rule 19). The window title is still set to the template name, for the Window menu and Mission Control.
- Toolbar items are the system's own pop-up buttons, so they get Liquid Glass on their own. No custom glass, backgrounds or tints.
- The pattern stays below the toolbar at rest (rule 63); in full screen it fills the display and the toolbar hides with the menu bar.
