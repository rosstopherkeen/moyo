import Testing
@testable import MoyoKit

@Test("At most 8% of lattice cells are empty, radii 0.22 to 0.32")
func latticeLimits() {
    for seed in 0..<50 as Range<UInt64> {
        var rng = SplitMix64(seed: seed)
        let plan = Lattice.plan(using: &rng)
        #expect(Double(plan.empty.count) / Double(plan.columns * plan.rows) <= 0.08)
        #expect(plan.radii.allSatisfy { $0 >= 0.22 && $0 <= 0.32 })
    }
}

@Test("The centre of the starting lattice is seeded")
func latticeCentre() {
    var rng = SplitMix64(seed: 9)
    let field = InitialField.make(for: .tiledWaves, width: 480, height: 300, using: &rng)
    var centre = 0
    for y in 100..<200 { for x in 160..<320 where field[x, y].y > 0.5 { centre += 1 } }
    #expect(centre > 0)
}

@Test("Tiled Waves runs Holes at the centre to Mazes at the edge, inverted, 11 steps")
func tiledRecipe() {
    let r = PatternTemplate.tiledWaves.recipe
    #expect((r.feed, r.kill, r.feed2, r.kill2) == (0.039, 0.058, 0.029, 0.057))
    #expect(r.stepsPerFrame == 11 && r.inverted)
}
