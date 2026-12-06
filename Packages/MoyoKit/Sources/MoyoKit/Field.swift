import Foundation

/// One simulation grid: U and V per cell, row by row from the top-left.
/// The engine uploads it to the GPU as the starting state.
public struct Field: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// (U, V) per cell. U is the substrate, V the reactant that forms the pattern.
    public var cells: [SIMD2<Float>]

    /// An empty field: U = 1, V = 0 everywhere (nothing reacts).
    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        cells = Array(repeating: SIMD2(1, 0), count: width * height)
    }

    public subscript(x: Int, y: Int) -> SIMD2<Float> {
        get { cells[y * width + x] }
        set { cells[y * width + x] = newValue }
    }

    /// Sets V to `v` in a square of half-size `radius` around (cx, cy), clipped to the grid.
    mutating func seedSquare(cx: Int, cy: Int, radius: Int, v: Float = 0.9) {
        let ys = max(cy - radius, 0), ye = min(cy + radius, height - 1)
        let xs = max(cx - radius, 0), xe = min(cx + radius, width - 1)
        guard ys <= ye, xs <= xe else { return }
        for y in ys...ye {
            for x in xs...xe { cells[y * width + x].y = v }
        }
    }

    /// The number of cells whose V is above `threshold`.
    public func count(vAbove threshold: Float) -> Int {
        cells.reduce(0) { $0 + ($1.y > threshold ? 1 : 0) }
    }
}

/// The starting field for each template. A new random seed on every start, so
/// no two starts of the same template look alike.
public enum InitialField {
    public static func make(for template: PatternTemplate, width: Int, height: Int,
                            using rng: inout some RandomNumberGenerator) -> Field {
        var field = Field(width: width, height: height)
        if template == .analogClock {
            seedRing(&field, using: &rng)
            return field
        }
        // A few blobs scattered at random. V = 0 everywhere is an absorbing
        // state, so every start needs some V to grow from.
        for _ in 0..<Int.random(in: 5...9, using: &rng) {
            field.seedSquare(cx: Int.random(in: 0..<width, using: &rng),
                             cy: Int.random(in: 0..<height, using: &rng),
                             radius: Int.random(in: 4...8, using: &rng))
        }
        return field
    }

    /// The Analog Clock's ring of seeds, as a share of the shorter side.
    /// The hands are walls rewritten every step, so a seed inside their reach
    /// is erased before it can grow and V = 0 everywhere never recovers. The
    /// ring sits outside the second hand (0.38), with a random phase.
    public static let ringRadius: ClosedRange<Float> = 0.42...0.48

    static func seedRing(_ field: inout Field, using rng: inout some RandomNumberGenerator) {
        let minSide = Float(min(field.width, field.height))
        let phase = Float.random(in: 0..<(2 * .pi), using: &rng)
        let count = Int.random(in: 6...10, using: &rng)
        for i in 0..<count {
            let angle = phase + Float(i) / Float(count) * 2 * .pi + Float.random(in: -0.18...0.18, using: &rng)
            let radius = minSide * Float.random(in: ringRadius, using: &rng)
            field.seedSquare(cx: field.width / 2 + Int(cos(angle) * radius),
                             cy: field.height / 2 - Int(sin(angle) * radius),
                             radius: Int.random(in: 5...8, using: &rng))
        }
    }
}

/// A small, fast random generator with a fixed seed, so tests are repeatable.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
