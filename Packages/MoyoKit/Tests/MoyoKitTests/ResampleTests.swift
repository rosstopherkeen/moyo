import Testing
@testable import MoyoKit

@Test("Resizing keeps the pattern: same share alive, values in range")
func resampleKeepsPattern() {
    var rng = SplitMix64(seed: 2)
    let field = InitialField.make(for: .tiledWaves, width: 240, height: 150, using: &rng)
    let bigger = field.resampled(width: 480, height: 300)
    #expect(bigger.width == 480 && bigger.height == 300)
    let before = Double(field.count(vAbove: 0.5)) / Double(field.cells.count)
    let after = Double(bigger.count(vAbove: 0.5)) / Double(bigger.cells.count)
    #expect(abs(before - after) < 0.02)
    #expect(bigger.cells.allSatisfy { $0.x >= 0 && $0.x <= 1 && $0.y >= 0 && $0.y <= 1 })
}
