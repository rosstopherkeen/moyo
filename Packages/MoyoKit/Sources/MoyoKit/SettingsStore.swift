import CoreFoundation
import Foundation
import Synchronization

/// What Moyo remembers. Every field has a default, so a file from an older
/// or newer Moyo, or a damaged one, still loads.
public struct MoyoSettings: Codable, Sendable, Equatable {
    public var template: PatternTemplate = .standard
    public var palette: PatternPalette = .standard
    /// Cycle Colours: the palette sweeps through the Macintosh tints.
    public var cycleColours = false
    /// Show Clock: the Digital Clock's digits and the Analog Clock's hands.
    public var showClock = true

    public init(template: PatternTemplate = .standard, palette: PatternPalette = .standard, cycleColours: Bool = false) {
        self.template = template
        self.palette = palette
        self.cycleColours = cycleColours
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        template = (try? c.decode(PatternTemplate.self, forKey: .template)) ?? .standard
        palette = (try? c.decode(PatternPalette.self, forKey: .palette)) ?? .standard
        cycleColours = (try? c.decode(Bool.self, forKey: .cycleColours)) ?? false
        showClock = (try? c.decode(Bool.self, forKey: .showClock)) ?? true
    }
}

/// Reads and writes `settings.json` in one folder (normally /Users/Shared/Moyo,
/// where the app writes and the screensaver reads). Safe to use from any
/// thread: with one view per display, the old screensaver's views raced on
/// its settings and tore values.
public final class SettingsStore: Sendable {
    /// Posted (as a Darwin notification, which crosses processes) after every save.
    public static let changedNotification = "com.rosskeen.moyo.settings-changed"
    public static let fileName = "settings.json"

    public let fileURL: URL
    private let state: Mutex<MoyoSettings>

    public init(folder: URL) {
        fileURL = folder.appendingPathComponent(Self.fileName)
        state = Mutex(Self.read(from: fileURL))
    }

    /// The settings as last loaded or saved.
    public var current: MoyoSettings { state.withLock { $0 } }

    /// Reads the file again (after another process changed it).
    @discardableResult
    public func reload() -> MoyoSettings {
        let fresh = Self.read(from: fileURL)
        state.withLock { $0 = fresh }
        return fresh
    }

    /// Changes the settings, writes the file, then announces the change.
    public func update(_ change: (inout MoyoSettings) -> Void) {
        let data: Data? = state.withLock { settings in
            change(&settings)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try? encoder.encode(settings)
            // Written under the lock, so two writers never interleave.
            if let data { Self.write(data, to: fileURL) }
            return data
        }
        if data != nil { Self.postChanged() }
    }

    /// The file's settings, or the defaults when it is missing or damaged.
    static func read(from url: URL) -> MoyoSettings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(MoyoSettings.self, from: data) else { return MoyoSettings() }
        return settings
    }

    private static func write(_ data: Data, to url: URL) {
        let folder = url.deletingLastPathComponent()
        // Everyone may read and write the shared folder: the screensaver runs as
        // a different process and must be able to read it.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o777])
        try? data.write(to: url, options: .atomic)
    }

    static func postChanged() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(changedNotification as CFString), nil, nil, true)
    }
}
