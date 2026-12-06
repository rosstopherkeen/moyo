import Foundation
import simd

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

    /// The field stretched to a new size (bilinear), so a resized window keeps
    /// its pattern instead of starting over.
    public func resampled(width newWidth: Int, height newHeight: Int) -> Field {
        var out = Field(width: newWidth, height: newHeight)
        let sx = Float(width) / Float(newWidth), sy = Float(height) / Float(newHeight)
        cells.withUnsafeBufferPointer { src in
            out.cells.withUnsafeMutableBufferPointer { dst in
                for y in 0..<newHeight {
                    let fy = max((Float(y) + 0.5) * sy - 0.5, 0)
                    let y0 = min(Int(fy), height - 1), y1 = min(y0 + 1, height - 1), ty = fy - Float(y0)
                    for x in 0..<newWidth {
                        let fx = max((Float(x) + 0.5) * sx - 0.5, 0)
                        let x0 = min(Int(fx), width - 1), x1 = min(x0 + 1, width - 1), tx = fx - Float(x0)
                        let top = src[y0 * width + x0] * (1 - tx) + src[y0 * width + x1] * tx
                        let bottom = src[y1 * width + x0] * (1 - tx) + src[y1 * width + x1] * tx
                        dst[y * newWidth + x] = top * (1 - ty) + bottom * ty
                    }
                }
            }
        }
        return out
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
        switch template {
        case .analogClock:
            seedRing(&field, using: &rng)
            return field
        case .tiledWaves:
            Lattice.seed(&field, using: &rng)
            return field
        case .cellularMembrane:
            seedBlob(&field, using: &rng)
            return field
        case .reactionWaves:
            return WavesLattice.seed(layer: 0, plan: WavesLattice.plan(using: &rng), width: width, height: height)
        case .digitalClock:
            break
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

extension InitialField {
    /// Cellular Membrane grows out of one blob near the centre, moved and
    /// resized a little each start. Sizes are shares of the field's height.
    public static let blobOffset: Float = 0.05
    public static let blobRadius: ClosedRange<Float> = 0.035...0.055

    static func seedBlob(_ field: inout Field, using rng: inout some RandomNumberGenerator) {
        let centre = SIMD2<Float>(0.5 + Float.random(in: -blobOffset...blobOffset, using: &rng),
                                  0.5 + Float.random(in: -blobOffset...blobOffset, using: &rng))
        let radius = Float.random(in: blobRadius, using: &rng)
        let aspect = Float(field.width) / Float(field.height)
        for y in 0..<field.height {
            for x in 0..<field.width {
                let px = (Float(x) / Float(field.width) - centre.x) * aspect
                let py = Float(y) / Float(field.height) - centre.y
                let shade = smoothstep(radius, radius * 0.6, hypot(px, py))
                if shade > 0 { field.cells[y * field.width + x] = SIMD2(1 - shade, shade) }
            }
        }
    }
}

extension InitialField {
    /// Every layer's starting field: one for most templates, two for Reaction
    /// Waves (layer B staggered from layer A).
    public static func makeLayers(for template: PatternTemplate, width: Int, height: Int,
                                  using rng: inout some RandomNumberGenerator) -> [Field] {
        guard template == .reactionWaves else { return [make(for: template, width: width, height: height, using: &rng)] }
        let plan = WavesLattice.plan(using: &rng)
        return [WavesLattice.seed(layer: 0, plan: plan, width: width, height: height),
                WavesLattice.seed(layer: 1, plan: plan, width: width, height: height)]
    }
}

/// Reaction Waves' starting lattices: rows of blobs, every other row shifted
/// half a cell, the whole grid turned by a random angle and scaled. Layer B's
/// grid is shifted half a cell from layer A's, so its seed lands in A's gaps:
/// on the same grid it sat where A is strong, in its own lethal zone, and died.
public enum WavesLattice {
    public static let scale: ClosedRange<Float> = 2.4...3.6
    public static let radius: ClosedRange<Float> = 0.17...0.28
    /// Layer B's grid shift from layer A's, in cells.
    public static let layerShift: Float = 0.5

    public struct Plan: Sendable {
        public let angle: Float
        public let scale: Float
        public let offset: SIMD2<Float>
        public let radiusSeed: UInt64
    }

    public static func plan(using rng: inout some RandomNumberGenerator) -> Plan {
        Plan(angle: Float.random(in: 0..<(2 * .pi), using: &rng),
             scale: Float.random(in: scale, using: &rng),
             offset: SIMD2(Float.random(in: 0..<10, using: &rng), Float.random(in: 0..<10, using: &rng)),
             radiusSeed: rng.next())
    }

    /// Lattice coordinates of a point for a layer (0 = A, 1 = B): which cell, and where in it.
    public static func cellPosition(x: Float, y: Float, width: Int, height: Int, layer: Int, plan: Plan)
        -> (cell: SIMD2<Float>, inCell: SIMD2<Float>) {
        var q = SIMD2(x / Float(width) - 0.5, y / Float(height) - 0.5)
        q.x *= Float(width) / Float(height)
        let (c, s) = (cos(plan.angle), sin(plan.angle))
        q = SIMD2(q.x * c - q.y * s, q.x * s + q.y * c)
        var p = q * plan.scale + plan.offset
        p.x += 0.5 * p.y.rounded(.down)
        if layer == 1 { p += SIMD2(repeating: layerShift) }
        let cell = SIMD2(p.x.rounded(.down), p.y.rounded(.down))
        return (cell, p - cell)
    }

    public static func seed(layer: Int, plan: Plan, width: Int, height: Int) -> Field {
        var field = Field(width: width, height: height)
        for y in 0..<height {
            for x in 0..<width {
                let (cell, inCell) = cellPosition(x: Float(x), y: Float(y), width: width, height: height,
                                                  layer: layer, plan: plan)
                // A repeatable radius per cell and layer, from the plan's seed.
                var cellRng = SplitMix64(seed: plan.radiusSeed
                    ^ UInt64(bitPattern: Int64(cell.x)) &* 0x9E37_79B9 ^ UInt64(bitPattern: Int64(cell.y)) &* 0x85EB_CA6B
                    ^ UInt64(layer))
                let r = Float.random(in: radius, using: &cellRng)
                let shade = smoothstep(r, r - 0.10, simd_length(inCell - 0.5))
                if shade > 0 { field.cells[y * width + x] = SIMD2(1 - shade, shade) }
            }
        }
        return field
    }
}

/// Tiled Waves' starting lattice: soft round blobs in a grid of cells, with a
/// random offset and a random radius per cell. V = 0 is an absorbing state, so
/// a sparsely seeded region dies and never restarts: with a fifth of the cells
/// empty and small radii, the centre (whose chemistry sits near the edge of
/// viability) burned out into a permanent hole. So few cells are left empty,
/// and no blob is small.
public enum Lattice {
    public static let cellsAcross = 5
    /// The share of cells left empty, at most.
    public static let emptyShare = 0.08
    /// Blob radius as a share of the cell.
    public static let radius: ClosedRange<Float> = 0.22...0.32

    /// The cells in the grid, and which of them are empty, for a field.
    public struct Plan: Sendable {
        public let columns: Int
        public let rows: Int
        public let offset: SIMD2<Float>
        public let empty: Set<Int>
        public let radii: [Float]
    }

    public static func plan(using rng: inout some RandomNumberGenerator) -> Plan {
        let columns = cellsAcross + 1, rows = cellsAcross + 1   // one more: the offset shifts the grid
        let count = columns * rows
        let emptyCount = Int((Double(count) * emptyShare).rounded(.down))
        let empty = Set((0..<count).shuffled(using: &rng).prefix(emptyCount))
        let radii = (0..<count).map { _ in Float.random(in: radius, using: &rng) }
        let offset = SIMD2(Float.random(in: 0..<1, using: &rng), Float.random(in: 0..<1, using: &rng))
        return Plan(columns: columns, rows: rows, offset: offset, empty: empty, radii: radii)
    }

    static func seed(_ field: inout Field, using rng: inout some RandomNumberGenerator) {
        let plan = plan(using: &rng)
        let scale = Float(cellsAcross)
        for y in 0..<field.height {
            for x in 0..<field.width {
                let p = SIMD2(Float(x) / Float(field.width), Float(y) / Float(field.height)) * scale + plan.offset
                let cx = Int(p.x), cy = Int(p.y)
                let index = cy * plan.columns + cx
                guard !plan.empty.contains(index) else { continue }
                let r = plan.radii[index]
                let d = hypot(p.x - Float(cx) - 0.5, p.y - Float(cy) - 0.5)
                let shade = smoothstep(r, r - 0.10, d)
                field.cells[y * field.width + x] = SIMD2(1 - shade, shade)
            }
        }
    }
}

/// GLSL's smoothstep, including the reversed-edge form the seeds use.
func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
    let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
    return t * t * (3 - 2 * t)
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
