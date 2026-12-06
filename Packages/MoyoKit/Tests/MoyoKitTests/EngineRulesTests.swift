import Testing
@testable import MoyoKit

@Test("Timestep is min(elapsed × 60 × 0.8, 0.8)")
func timestep() {
    #expect(Chemistry.delta(elapsed: 1.0 / 60) == Float(1.0 / 60 * 60 * 0.8))
    #expect(Chemistry.delta(elapsed: 1.0 / 120) == Float(1.0 / 120 * 60 * 0.8))
    #expect(Chemistry.delta(elapsed: 5) == 0.8)          // back from sleep: capped
    #expect(Chemistry.delta(elapsed: -1) == 0)           // clock went backwards: no step
}

@Test("The largest timestep keeps the fastest diffusion stable")
func stability() {
    #expect(Chemistry.isStable)
    #expect(Chemistry.maxDelta * Chemistry.diffusionU * 4 < 1)
    #expect(Chemistry.delta(elapsed: 100) * Chemistry.diffusionU * 4 < 1)
}

@Test("The simulation runs at half the drawable size")
func halfSize() {
    #expect(Chemistry.simulationSize(width: 1920, height: 1200) == (960, 600))
    #expect(Chemistry.simulationSize(width: 1, height: 1) == (1, 1))
}

@Test("Digital Clock runs the Default preset, wide stencil, four steps per frame")
func digitalRecipe() {
    let recipe = PatternTemplate.digitalClock.recipe
    #expect(recipe.feed == 0.037)
    #expect(recipe.kill == 0.060)
    #expect(recipe.stepsPerFrame == 4)
    #expect(recipe.stencil == .wide)
    #expect(!recipe.inverted)
}

@Test("A starting field has something to grow from")
func startingFieldAlive() {
    var rng = SplitMix64(seed: 1)
    let field = InitialField.make(for: .digitalClock, width: 200, height: 120, using: &rng)
    #expect(field.count(vAbove: 0.5) > 0)
    #expect(field.cells.allSatisfy { $0.x >= 0 && $0.x <= 1 && $0.y >= 0 && $0.y <= 1 })
}

@Test("Classic ramp: four stops, ascending")
func classicRamp() {
    #expect(ColorRamp.classic.stops.count == 4)
    #expect(ColorRamp.classic.isAscending)
}

@Test("Each start uses a fresh random seed")
func freshSeed() {
    var rng = SystemRandomNumberGenerator()
    for template in PatternTemplate.allCases {
        let a = InitialField.make(for: template, width: 160, height: 100, using: &rng)
        let b = InitialField.make(for: template, width: 160, height: 100, using: &rng)
        #expect(a != b, "two starts of \(template.title) were identical")
    }
}
