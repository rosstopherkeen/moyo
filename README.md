# ReactionDiffusionSaver

A macOS screensaver running a Gray-Scott reaction-diffusion simulation in Metal.

Five templates: **Digital Clock**, **Analog Clock**, **Tiled Waves**, **Cellular Membrane**
and **Reaction Waves**. Colours, gradient thresholds, clock font and clock visibility are
configurable from the Options… sheet, including a set of palette presets taken from the
macOS Tahoe *Macintosh* wallpaper tints.

Tick **Cycle through all Macintosh colours** to sweep red → orange → yellow → green →
blue → purple continuously, 15s per colour. The sweep is driven off a monotonic wall
clock, so it keeps drifting smoothly across template changes rather than restarting.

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

## Simulation parameters

Every template uses canonical Gray-Scott presets and constants from
[pmneila's reference implementation](https://pmneila.github.io/jsexp/grayscott/):
diffusion `dU = 0.2097`, `dV = 0.105`, and a timestep capped at `0.8`.

| Template | Preset | feed | kill |
| --- | --- | --- | --- |
| Digital Clock | Default | 0.037 | 0.060 |
| Analog Clock | Default → Moving spots near the hands | 0.037 → 0.014 | 0.060 → 0.054 |
| Tiled Waves | Holes → Mazes, radially | 0.039 → 0.029 | 0.058 → 0.057 |
| Cellular Membrane | Holes | 0.039 | 0.058 |
| Reaction Waves | Mazes (layer A), Chaos → Waves (layer B) | 0.029 / 0.026 → 0.014 | 0.057 / 0.051 → 0.045 |

The timestep cap matters: explicit Euler with a Laplacian of centre weight −4 is
stable only while `delta · d · 4 < 1`. Anything above that diverges to NaN and the
field dies permanently.

Tiled Waves draws with the palette's stop colours reversed — thresholds unchanged,
so the ramp runs dark→bright and the chosen Macintosh hue is preserved. Every
other template uses the palette as configured.

## Credits

Gray-Scott parameters and equations follow
[pmneila/jsexp](https://github.com/pmneila/jsexp). Originally ported from
[Daniel Givens' CodePen](https://codepen.io/danielgivens/pen/dJBPgG), kept in
`_codepen_reference/`.
