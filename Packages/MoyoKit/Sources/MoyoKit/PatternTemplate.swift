/// The five pattern styles (see docs/GLOSSARY.md, "Template").
/// Named `PatternTemplate` in code only because `Template` is too generic a
/// type name; people always see "Template".
public enum PatternTemplate: String, CaseIterable, Identifiable, Sendable, Codable {
    case digitalClock
    case analogClock
    case tiledWaves
    case cellularMembrane
    case reactionWaves

    public var id: String { rawValue }

    /// The name people see in menus, pickers and the window title.
    public var title: String {
        switch self {
        case .digitalClock: "Digital Clock"
        case .analogClock: "Analog Clock"
        case .tiledWaves: "Tiled Waves"
        case .cellularMembrane: "Cellular Membrane"
        case .reactionWaves: "Reaction Waves"
        }
    }

    /// The template Moyo starts with (docs/STORIES.md, S-001).
    public static let standard: PatternTemplate = .digitalClock
}
