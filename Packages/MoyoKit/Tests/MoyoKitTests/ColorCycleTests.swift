import Testing
@testable import MoyoKit

@Test("The sweep passes exactly through each Macintosh colour, 15 seconds apart")
func passesThroughTints() {
    for (i, palette) in ColorCycle.tints.enumerated() {
        #expect(ColorCycle.ramp(at: Double(i) * 15) == palette.ramp)
        #expect(ColorCycle.ramp(at: 90 + Double(i) * 15) == palette.ramp)   // and on the next lap
    }
}

@Test("The tint eases between neighbours with smoothstep")
func eases() {
    let red = ColorCycle.ramp(at: 0).stops[1], orange = ColorCycle.ramp(at: 15).stops[1]
    let quarter = ColorCycle.ramp(at: 3.75).stops[1]
    let expected = red.green + (orange.green - red.green) * (0.25 * 0.25 * (3 - 2 * 0.25))
    #expect(abs(quarter.green - expected) < 0.0001)
}

@Test("The sweep depends only on the clock, so a template switch does not restart it")
func monotonic() {
    #expect(ColorCycle.ramp(at: 1234.5) == ColorCycle.ramp(at: 1234.5))
    #expect(ColorCycle.ramp(at: 7) != ColorCycle.ramp(at: 0))
    for t in stride(from: 0.0, through: 200, by: 2.5) { #expect(ColorCycle.ramp(at: t).isAscending) }
}
