# Moyo design system

Written with the `design-system` skill, 2026-12-06. Plan and command map: `docs/DESIGN.md`. Names: `docs/GLOSSARY.md`.

Moyo keeps Apple's look everywhere around the pattern. The pattern is the only custom visual, and its colours come from the palette (Settings > Look), not from these tokens. So the token set is small on purpose: add a token file only when a story first needs a value the system does not give.

## Theme.swift (accent)

- `ThemeStore.defaultID = "system"`: Moyo follows the accent people set for their Mac. No brand colour (`ThemeStore.brand = nil`) and no accent picker in Settings, by the owner's choice (brief, Look). This departs from the skill's default of keeping a picker.
- Views read the accent through `.tint` or `Palette.accent`. Accent-coloured text uses `Palette.accentText`; text on an accent fill uses `Palette.onAccent`. Never a hex accent in a view.
- Every custom colour has light, dark and Increase Contrast values (`Color(light:dark:highContrastLight:highContrastDark:)`). None exist yet.
- Never redefine or copy a semantic colour.
- `APP_ACCENT=<id>` on a snapshot run shows the app in another accent, to check that nothing hard-codes blue.

## Grid.swift (spacing)

- `Space` on a 4 pt grid: 20 pt window margins, 8 pt between related controls, 20 pt between groups. `tools/grid-lint.sh` flags anything else.
- Settings tabs are grouped Forms 520 pt wide; they take their spacing from the system, not from `Space`.

## The pattern (not a token file)

- The pattern area is content, not chrome, so its black stand-in (`ContentView`) and later the Metal view may use fixed colours. Its colours come from the palette (`MoyoKit`, S-008).
- No glass, scrim or tint over the pattern at rest. In full screen nothing draws over it.

## Motion

- Moyo adds no animations of its own. The pattern is the motion; the chrome uses system transitions only. A `Motion.swift` file is added only if a story needs a custom animation, and every animation then goes through it so Reduce Motion applies.
- Reduce Motion does not stop the pattern (it is the content), but nothing else may slide or bounce.

## Not needed yet

`Surfaces.swift`, `Radius.swift`, `Layout.swift`, `Components.swift`, `Overlay.swift`: Moyo uses only system controls and surfaces so far. Add one when a story first needs it, with a section here.

## Rules for every view

- System controls styled with `ButtonStyle` / `ToggleStyle`, never rebuilt from shapes.
- One primary button per page at most; most pages have none.
- No raw corner radii, durations, spring curves or hex colours outside the token files. Check:
  `grep -rnE 'cornerRadius: [0-9]{1,2}\b|duration: [0-9]|\.spring\(response|\.snappy\b|\.easeInOut|\.easeOut\(|Color\(hex:|Color\(red:' Moyo/ | grep -v 'Path(roundedRect' | grep -v 'UI/Theme.swift'`
