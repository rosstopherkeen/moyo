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
        for y in max(cy - radius, 0)...min(cy + radius, height - 1) where y >= 0 && y < height {
            for x in max(cx - radius, 0)...min(cx + radius, width - 1) where x >= 0 && x < width {
                cells[y * width + x].y = v
            }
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
        // A few blobs scattered at random. V = 0 everywhere is an absorbing
        // state, so every start needs some V to grow from.
        for _ in 0..<Int.random(in: 5...9, using: &rng) {
            field.seedSquare(cx: Int.random(in: 0..<width, using: &rng),
                             cy: Int.random(in: 0..<height, using: &rng),
                             radius: Int.random(in: 4...8, using: &rng))
        }
        return field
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
