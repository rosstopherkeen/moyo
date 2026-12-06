# Fix log

Bugs found and fixed, so the same mistake is not made twice. Newest first.

## Tiled Waves drew a solid black window with the Classic palette (S-005)

- Symptom: Tiled Waves showed only black.
- Cause: the inverted ramp swaps the palette's colours and keeps its thresholds. Classic's stops are white, black, black, black at 0, 0.2, 0.4, 0.5, so swapped it turns bright only above V 0.4. The Holes and Mazes field peaks near 0.35. The old screensaver had the same swap.
- Fix: the inverted ramp multiplies V by top threshold / 0.35 (`Recipe.invertedPeak`) first, so the structures reach the bright end of any palette.
- Rule: check every template against every palette's thresholds, not just the palette it was tuned with.
