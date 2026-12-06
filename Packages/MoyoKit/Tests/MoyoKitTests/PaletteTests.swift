import Testing
@testable import MoyoKit

@Test("Classic and the nine Macintosh palettes, in menu order")
func paletteList() {
    #expect(PatternPalette.allCases.map(\.title) == [
        "Classic", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray", "Dark Gray", "Spectrum",
    ])
    #expect(PatternPalette.macintosh.count == 9 && !PatternPalette.macintosh.contains(.classic))
    #expect(PatternPalette.standard == .classic)
}

@Test("Every palette is a four-stop ramp with ascending thresholds", arguments: PatternPalette.allCases)
func paletteRamps(_ palette: PatternPalette) {
    #expect(palette.ramp.stops.count == 4)
    #expect(palette.ramp.isAscending)
    for stop in palette.ramp.stops {
        for c in [stop.red, stop.green, stop.blue] { #expect(c >= 0 && c <= 1) }
    }
}
