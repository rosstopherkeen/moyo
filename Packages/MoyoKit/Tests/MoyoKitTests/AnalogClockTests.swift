import Foundation
import Testing
@testable import MoyoKit

@Test("The analog seed is a ring outside the second hand's reach")
func ringOutsideHands() {
    var rng = SplitMix64(seed: 3)
    let w = 960, h = 600   // the default window's simulation size
    let field = InitialField.make(for: .analogClock, width: w, height: h, using: &rng)
    let minSide = Float(min(w, h))
    var seeded = 0
    for y in 0..<h { for x in 0..<w where field[x, y].y > 0.5 {
        seeded += 1
        let r = hypot(Float(x - w / 2), Float(y - h / 2)) / minSide
        #expect(r > ClockFace.secondLength, "seed at \(r) of the short side")
    }}
    #expect(seeded > 0)
    #expect(InitialField.ringRadius.lowerBound > ClockFace.secondLength)
}

@Test("Analog chemistry shifts from Default in open space to Moving spots near the hands")
func analogRecipe() {
    let r = PatternTemplate.analogClock.recipe
    #expect((r.feed, r.kill) == (0.037, 0.060))
    #expect((r.feed2, r.kill2) == (0.014, 0.054))
    #expect(r.stepsPerFrame == 24)
}

@Test("Hands point the right way: 12 is up, 3 is right")
func handAngles() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let threeOClock = Date(timeIntervalSinceReferenceDate: 3 * 3600)
    let a = ClockFace.handAngles(for: threeOClock, calendar: cal)
    #expect(abs(a.hour - 0) < 0.0001)              // pointing at 3
    #expect(abs(a.minute - .pi / 2) < 0.0001)      // pointing at 12
    let halfSecond = ClockFace.handAngles(for: threeOClock.addingTimeInterval(0.5), calendar: cal)
    #expect(halfSecond.second < a.second)          // sweeps between ticks
}
