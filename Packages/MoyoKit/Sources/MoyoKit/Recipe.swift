/// How a template runs: its chemistry, how many steps per frame, which
/// Laplacian stencil, and which way its colour ramp reads. The engine copies
/// these into the shader uniforms, so they are the values that run.
public struct Recipe: Sendable, Equatable {
    /// The Laplacian a kernel uses.
    public enum Stencil: Sendable { case wide, fourNeighbour }

    /// Feed and kill in open space.
    public var feed: Float
    public var kill: Float
    /// A second preset the template blends towards (near the hands, at the
    /// edge, or where another layer is strong). Same as feed and kill if none.
    public var feed2: Float
    public var kill2: Float
    /// Simulation steps per displayed frame. More steps, faster growth.
    public var stepsPerFrame: Int
    public var stencil: Stencil
    /// True when the ramp runs dark to bright (structures bright, background dark).
    public var inverted: Bool
}

extension PatternTemplate {
    public var recipe: Recipe {
        switch self {
        // "Default" preset: a clean flowing labyrinth behind the clock. Four steps
        // per frame (not eight) keep it a calm background.
        case .digitalClock, .tiledWaves, .cellularMembrane, .reactionWaves:
            Recipe(feed: 0.037, kill: 0.060, feed2: 0.037, kill2: 0.060,
                   stepsPerFrame: 4, stencil: .wide, inverted: false)
        // "Default" in open space, shifting to "Moving spots" (0.014 / 0.054)
        // near the hands, so the clock reads as a calmer zone.
        case .analogClock:
            Recipe(feed: 0.037, kill: 0.060, feed2: 0.014, kill2: 0.054,
                   stepsPerFrame: 24, stencil: .wide, inverted: false)
        }
    }
}
