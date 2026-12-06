/// The Gray-Scott numbers every template shares. The engine passes them to the
/// shaders (Engine/Shaders.metal) through uniforms, so these values are the
/// ones that run.
public enum Chemistry {
    /// Diffusion rates for U and V (pmneila's reference pair).
    public static let diffusionU: Float = 0.2097
    public static let diffusionV: Float = 0.105

    /// The largest timestep. Explicit Euler with a Laplacian whose centre
    /// weight is -4 stays stable while delta × D × 4 < 1. Higher caps (the old
    /// screensaver tried 1.5) made the analog field diverge to NaN.
    public static let maxDelta: Float = 0.8

    /// True when the largest timestep keeps the fastest diffusion stable.
    public static var isStable: Bool { maxDelta * diffusionU * 4 < 1 }

    /// The timestep for a frame that took `elapsed` seconds:
    /// `min(elapsed × 60 × 0.8, 0.8)`, so a slow frame or a return from sleep
    /// never takes one giant, unstable step.
    public static func delta(elapsed: Double) -> Float {
        Float(min(max(elapsed, 0) * 60 * 0.8, Double(maxDelta)))
    }

    /// The simulation runs at half the drawable size in each direction:
    /// a quarter of the work, and the linear upscale keeps edges soft.
    public static func simulationSize(width: Int, height: Int) -> (width: Int, height: Int) {
        (max(width / 2, 1), max(height / 2, 1))
    }
}
