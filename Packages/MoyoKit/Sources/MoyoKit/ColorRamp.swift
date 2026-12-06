/// One colour stop of a ramp: an sRGB colour and the V value where it sits.
public struct RampStop: Sendable, Equatable {
    public var red: Float
    public var green: Float
    public var blue: Float
    public var threshold: Float

    public init(_ red: Float, _ green: Float, _ blue: Float, at threshold: Float) {
        self.red = red
        self.green = green
        self.blue = blue
        self.threshold = threshold
    }

    public static func gray(_ white: Float, at threshold: Float) -> RampStop {
        RampStop(white, white, white, at: threshold)
    }
}

/// The four-stop colour ramp that turns V into a colour. Below the first
/// threshold the first colour, above the last the last, linear in between.
public struct ColorRamp: Sendable, Equatable {
    public var stops: [RampStop]

    public init(_ stops: [RampStop]) {
        precondition(stops.count == 4, "a ramp has four stops")
        self.stops = stops
    }

    /// Classic: white where nothing reacts, black inside the pattern.
    public static let classic = ColorRamp([
        .gray(1, at: 0.00), .gray(0, at: 0.20), .gray(0, at: 0.40), .gray(0, at: 0.50),
    ])

    /// True when every threshold is above the one before it.
    public var isAscending: Bool {
        zip(stops, stops.dropFirst()).allSatisfy { $0.threshold < $1.threshold }
    }
}
