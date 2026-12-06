import Testing
@testable import MoyoKit

@Test("Layer B's seed is shifted half a cell from layer A's")
func layerBStaggered() {
    var rng = SplitMix64(seed: 5)
    let plan = WavesLattice.plan(using: &rng)
    #expect(WavesLattice.layerShift == 0.5)
    for (x, y) in [(10, 20), (200, 150), (479, 299)] {
        let a = WavesLattice.cellPosition(x: Float(x), y: Float(y), width: 480, height: 300, layer: 0, plan: plan)
        let b = WavesLattice.cellPosition(x: Float(x), y: Float(y), width: 480, height: 300, layer: 1, plan: plan)
        let shift = (b.cell + b.inCell) - (a.cell + a.inCell)
        #expect(abs(shift.x - 0.5) < 0.0001 && abs(shift.y - 0.5) < 0.0001)
    }
    // So B's blobs sit mostly where A has none.
    let a = WavesLattice.seed(layer: 0, plan: plan, width: 480, height: 300)
    let b = WavesLattice.seed(layer: 1, plan: plan, width: 480, height: 300)
    let overlap = zip(a.cells, b.cells).filter { $0.y > 0.5 && $1.y > 0.5 }.count
    #expect(overlap < b.count(vAbove: 0.5) / 10)
}

@Test("Layer B stays between Chaos and Waves wherever layer A is")
func layerBChemistry() {
    for i in 0...100 {
        let c = ReactionWaves.layerB(atLayerA: Float(i) / 100)
        #expect(c.feed >= 0.014 && c.feed <= 0.026)
        #expect(c.kill >= 0.045 && c.kill <= 0.051)
    }
}

@Test("Layer A runs Mazes on the four-neighbour stencil, 8 steps per layer")
func wavesRecipe() {
    let r = PatternTemplate.reactionWaves.recipe
    #expect((r.feed, r.kill) == (0.029, 0.057))
    #expect(r.stencil == .fourNeighbour && r.stepsPerFrame == 8 && !r.inverted)
}
