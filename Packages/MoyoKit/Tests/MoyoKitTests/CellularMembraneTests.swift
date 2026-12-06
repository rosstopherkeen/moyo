import Testing
@testable import MoyoKit

@Test("Feed only drifts down and kill only up from Holes")
func oneSidedDrift() {
    let r = PatternTemplate.cellularMembrane.recipe
    #expect((r.feed, r.kill) == (0.039, 0.058))
    for i in 0..<720 {
        let c = CellularDrift.chemistry(at: Float(i) * .pi / 180)
        #expect(c.feed <= r.feed && c.feed >= r.feed - r.driftFeed)
        #expect(c.kill >= r.kill && c.kill <= r.kill + r.driftKill)
    }
}

@Test("The drift's phase varies across the screen")
func phaseVaries() {
    let a = CellularDrift.phase(x: 0, y: 0, time: 10)
    let b = CellularDrift.phase(x: 1, y: 0, time: 10)
    let c = CellularDrift.phase(x: 0, y: 1, time: 10)
    #expect(a != b && a != c)
}

@Test("One blob, off-centre by at most 5%")
func oneBlob() {
    var rng = SplitMix64(seed: 4)
    let field = InitialField.make(for: .cellularMembrane, width: 480, height: 300, using: &rng)
    var xs: [Int] = [], ys: [Int] = []
    for y in 0..<300 { for x in 0..<480 where field[x, y].y > 0.5 { xs.append(x); ys.append(y) } }
    #expect(!xs.isEmpty)
    let cx = Float(xs.min()! + xs.max()!) / 2 / 480, cy = Float(ys.min()! + ys.max()!) / 2 / 300
    #expect(abs(cx - 0.5) <= 0.051 && abs(cy - 0.5) <= 0.051)
}
