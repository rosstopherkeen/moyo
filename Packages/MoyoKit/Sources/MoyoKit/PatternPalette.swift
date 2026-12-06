/// The palettes people pick from (docs/GLOSSARY.md, "Palette"): Classic and
/// the nine Macintosh palettes, after macOS's Macintosh wallpaper tints.
public enum PatternPalette: String, CaseIterable, Identifiable, Sendable, Codable {
    case classic
    case red, orange, yellow, green, blue, purple, gray, darkGray, spectrum

    public var id: String { rawValue }

    public static let standard: PatternPalette = .classic

    /// The Macintosh palettes, in menu order.
    public static let macintosh: [PatternPalette] = [.red, .orange, .yellow, .green, .blue, .purple, .gray, .darkGray, .spectrum]

    public var title: String {
        switch self {
        case .classic: "Classic"
        case .red: "Red"
        case .orange: "Orange"
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .gray: "Gray"
        case .darkGray: "Dark Gray"
        case .spectrum: "Spectrum"
        }
    }

    /// The colour a swatch shows: the palette's main tint.
    public var swatch: RampStop { self == .classic ? .gray(1, at: 0) : ramp.stops[1] }

    public var ramp: ColorRamp {
        switch self {
        case .classic: .classic
        case .red: Self.phosphor(Tint.red)
        case .orange: Self.phosphor(Tint.orange)
        case .yellow: Self.phosphor(Tint.yellow)
        case .green: Self.phosphor(Tint.green)
        case .blue: Self.phosphor(Tint.blue)
        case .purple: Self.phosphor(Tint.purple)
        case .gray:
            ColorRamp([.gray(1, at: 0), Tint.gray.at(0.14), Tint.gray.shade(-0.6).at(0.32), .gray(0, at: 0.50)])
        case .darkGray:
            ColorRamp([Tint.gray.shade(0.2).at(0), Tint.gray.shade(-0.35).at(0.14),
                       Tint.gray.shade(-0.75).at(0.32), .gray(0, at: 0.50)])
        // Spectrum sweeps across tints instead of staying on one.
        case .spectrum:
            ColorRamp([Tint.yellow.at(0), Tint.orange.at(0.14), Tint.purple.at(0.32), .gray(0, at: 0.50)])
        }
    }

    /// A phosphor ramp: bright core, the tint, a dimmed tint, black background.
    static func phosphor(_ tint: Tint) -> ColorRamp {
        ColorRamp([tint.shade(0.55).at(0), tint.at(0.14), tint.shade(-0.55).at(0.32), .gray(0, at: 0.50)])
    }
}

/// An sRGB colour, for building ramps.
public struct Tint: Sendable, Equatable {
    public var red: Float, green: Float, blue: Float

    // macOS's system colours in the dark appearance, sRGB: the tints the
    // Macintosh wallpaper uses, resolved the way a full-screen pattern sees them.
    static let red = Tint(red: 1.0000, green: 0.2588, blue: 0.2706)
    static let orange = Tint(red: 1.0000, green: 0.5725, blue: 0.1882)
    static let yellow = Tint(red: 1.0000, green: 0.8392, blue: 0.0000)
    static let green = Tint(red: 0.1882, green: 0.8196, blue: 0.3451)
    static let blue = Tint(red: 0.0000, green: 0.5686, blue: 1.0000)
    static let purple = Tint(red: 0.8588, green: 0.2039, blue: 0.9490)
    static let gray = Tint(red: 0.5961, green: 0.5961, blue: 0.6157)

    /// Blended towards white (t > 0) or black (t < 0).
    func shade(_ t: Float) -> Tint {
        let target: Float = t >= 0 ? 1 : 0, k = abs(t)
        return Tint(red: red + (target - red) * k, green: green + (target - green) * k, blue: blue + (target - blue) * k)
    }

    func at(_ threshold: Float) -> RampStop { RampStop(red, green, blue, at: threshold) }
}

/// Cycle Colours: the palette sweeps red, orange, yellow, green, blue,
/// purple and round again, 15 seconds from one tint to the next.
public enum ColorCycle {
    public static let tints: [PatternPalette] = [.red, .orange, .yellow, .green, .blue, .purple]
    public static let secondsPerTint: Double = 15

    /// The ramp at `time`, in seconds on a monotonic clock (CACurrentMediaTime
    /// or systemUptime). It depends on nothing else, so switching template
    /// does not restart the sweep. The tint eases between neighbours
    /// (smoothstep) and passes exactly through each Macintosh colour.
    public static func ramp(at time: Double) -> ColorRamp {
        let count = Double(tints.count)
        var position = (time / secondsPerTint).truncatingRemainder(dividingBy: count)
        if position < 0 { position += count }
        let index = Int(position)
        let f = Float(position - Double(index))
        let eased = f * f * (3 - 2 * f)
        let a = tint(tints[index]), b = tint(tints[(index + 1) % tints.count])
        return PatternPalette.phosphor(Tint(red: a.red + (b.red - a.red) * eased,
                                            green: a.green + (b.green - a.green) * eased,
                                            blue: a.blue + (b.blue - a.blue) * eased))
    }

    static func tint(_ palette: PatternPalette) -> Tint {
        switch palette {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        default: .purple
        }
    }
}
