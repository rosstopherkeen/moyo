import Foundation

/// How a template runs: its chemistry, how many steps per frame, which
/// Laplacian stencil, and which way its colour ramp reads. The engine copies
/// these into the shader uniforms, so they are the values that run.
public struct Recipe: Sendable, Equatable {
    /// The Laplacian a kernel uses.
    public enum Stencil: Sendable { case wide, fourNeighbour }

    /// Feed and kill in open space (or at the centre, or for the first layer).
    public var feed: Float
    public var kill: Float
    /// A second preset the template blends towards (near the hands, at the
    /// edge, or where another layer is strong). Same as feed and kill if none.
    public var feed2: Float
    public var kill2: Float
    /// How far feed and kill drift over time, so the field keeps changing.
    public var driftFeed: Float
    public var driftKill: Float
    /// Simulation steps per displayed frame. More steps, faster growth.
    public var stepsPerFrame: Int
    public var stencil: Stencil
    /// True when the ramp runs dark to bright (structures bright, background dark).
    public var inverted: Bool

    /// The highest V these templates' structures reach (Holes and Mazes peak
    /// near 0.35). An inverted ramp scales V by `rampTop / invertedPeak`, so
    /// the structures reach the bright end: with Classic's stops (bright only
    /// above 0.4) the unscaled field drew solid black.
    public static let invertedPeak: Float = 0.35

    public init(feed: Float, kill: Float, feed2: Float? = nil, kill2: Float? = nil,
                driftFeed: Float = 0, driftKill: Float = 0,
                stepsPerFrame: Int, stencil: Stencil = .wide, inverted: Bool = false) {
        self.feed = feed
        self.kill = kill
        self.feed2 = feed2 ?? feed
        self.kill2 = kill2 ?? kill
        self.driftFeed = driftFeed
        self.driftKill = driftKill
        self.stepsPerFrame = stepsPerFrame
        self.stencil = stencil
        self.inverted = inverted
    }
}

extension PatternTemplate {
    public var recipe: Recipe {
        switch self {
        // "Default" preset: a clean flowing labyrinth behind the clock. Four steps
        // per frame (not eight) keep it a calm background.
        case .digitalClock:
            Recipe(feed: 0.037, kill: 0.060, stepsPerFrame: 4)
        // Layer A runs "Mazes" (0.029 / 0.057), which holds its structure from
        // a tiled seed; "Waves" (0.014) collapses from it. Layer B's chemistry
        // is in ReactionWaves. Both use the four-neighbour stencil: the wide one
        // is too diffusive for low-feed presets. Eight steps per layer per frame.
        case .reactionWaves:
            Recipe(feed: 0.029, kill: 0.057, feed2: ReactionWaves.waves.feed, kill2: ReactionWaves.waves.kill,
                   stepsPerFrame: 8, stencil: .fourNeighbour)
        // "Default" in open space, shifting to "Moving spots" (0.014 / 0.054)
        // near the hands, so the clock reads as a calmer zone.
        case .analogClock:
            Recipe(feed: 0.037, kill: 0.060, feed2: 0.014, kill2: 0.054, stepsPerFrame: 24)
        // "Holes" (0.039 / 0.058) at the centre sweeping out to "Mazes"
        // (0.029 / 0.057) at the edge, drifting slowly so the lattice keeps
        // reorganising. Inverted: structures bright, background dark.
        case .tiledWaves:
            Recipe(feed: 0.039, kill: 0.058, feed2: 0.029, kill2: 0.057,
                   driftFeed: 0.003, driftKill: 0.002, stepsPerFrame: 11, inverted: true)
        // "Holes" with a one-sided drift: feed only moves down and kill only
        // up, towards the sparser side, with a phase that varies across the
        // screen. A symmetric, uniform drift pushed the whole field past the
        // point where V fills everywhere, a state it never leaves.
        case .cellularMembrane:
            Recipe(feed: 0.039, kill: 0.058, driftFeed: 0.0020, driftKill: 0.0015,
                   stepsPerFrame: 11, inverted: true)
        }
    }
}

/// Cellular Membrane's drift, as the shader runs it (Shaders.metal, cellularKernel).
public enum CellularDrift {
    /// The phase at a point (0...1 across the field) and time in seconds.
    public static func phase(x: Float, y: Float, time: Float) -> Float {
        time * 0.5 + (x + y * 0.7) * 3
    }

    /// Feed and kill at a phase: never above the preset's feed, never below its kill.
    public static func chemistry(at phase: Float, recipe: Recipe = PatternTemplate.cellularMembrane.recipe)
        -> (feed: Float, kill: Float) {
        (recipe.feed - (0.5 + 0.5 * cos(phase)) * recipe.driftFeed,
         recipe.kill + (0.5 + 0.5 * sin(phase)) * recipe.driftKill)
    }
}

/// Reaction Waves' second layer. Layer A's V steers layer B between two
/// viable presets. The old screensaver let B's kill reach 0.0819 where A was
/// strong, which no reaction survives, so B died.
public enum ReactionWaves {
    public static let chaos: (feed: Float, kill: Float) = (0.026, 0.051)
    public static let waves: (feed: Float, kill: Float) = (0.014, 0.045)

    /// How strongly layer A's V pulls layer B towards Waves (0 = Chaos, 1 = Waves).
    public static func pull(layerA v: Float) -> Float { smoothstep(0.3, 0.2, v) }

    /// Layer B's feed and kill where layer A's V is `v`.
    public static func layerB(atLayerA v: Float) -> (feed: Float, kill: Float) {
        let t = pull(layerA: v)
        return (chaos.feed + (waves.feed - chaos.feed) * t, chaos.kill + (waves.kill - chaos.kill) * t)
    }
}
