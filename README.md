# ReactionDiffusionSaver

A macOS screensaver running a Gray-Scott reaction-diffusion simulation in Metal.

Five templates: **Digital Clock**, **Analog Clock**, **Tiled Waves**, **Cellular Membrane**
and **Reaction Waves**. Colours, gradient thresholds, clock font and clock visibility are
configurable from the Options… sheet, including a set of palette presets taken from the
macOS Tahoe *Macintosh* wallpaper tints.

Requires macOS 13 (Ventura) or later. Apple Silicon only.

## Build

```bash
./build.sh
```

Produces `dist/ReactionDiffusionSaver.saver`, ad-hoc signed.

## Install

```bash
cp -R dist/ReactionDiffusionSaver.saver ~/Library/Screen\ Savers/
```

Then pick it in System Settings → Screen Saver.

## Debugging

The screensaver runs inside `legacyScreenSaver`, which has no way to surface an error,
so it logs to its own subsystem instead:

```bash
log stream --predicate 'subsystem == "com.rosskeen.ReactionDiffusionSaver"' --level debug
```

## Known issues

- **Analog Clock renders blank.** The simulation dies out; the other four templates are fine.

## Credits

Ported from [Daniel Givens' CodePen](https://codepen.io/danielgivens/pen/dJBPgG).
The original is kept in `_codepen_reference/`.
