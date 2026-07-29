import AppKit
import ScreenSaver
import CoreText
import QuartzCore
import Foundation

// ---------------------------------------------------------------------------
// Template
// ---------------------------------------------------------------------------

enum SaverTemplate: String, CaseIterable {
    case digitalClock      = "Digital Clock"
    case analogClock       = "Analog Clock"
    case tiledRD           = "Tiled Waves"
    case cellularMembrane  = "Cellular Membrane"
    case reactionWaves     = "Reaction Waves"
}

// ---------------------------------------------------------------------------
// Font category
// ---------------------------------------------------------------------------

enum FontCategory: String, CaseIterable {
    case serif      = "Serif"
    case sansSerif  = "Sans-Serif"
    case monospace  = "Monospace"
}

// ---------------------------------------------------------------------------
// Curated Google Fonts (category → [(display name, Google Fonts family ID)])
// Download URLs use the Google Fonts CSS API v2 — we extract the TTF link.
// ---------------------------------------------------------------------------

struct GoogleFontEntry {
    let displayName: String
    let familyID:    String          // e.g. "Aleo", "Open+Sans"
    let category:    FontCategory
}

let curatedFonts: [GoogleFontEntry] = [
    // Serif
    GoogleFontEntry(displayName: "Aleo",            familyID: "Aleo",            category: .serif),
    GoogleFontEntry(displayName: "Lora",            familyID: "Lora",            category: .serif),
    GoogleFontEntry(displayName: "Merriweather",    familyID: "Merriweather",    category: .serif),
    GoogleFontEntry(displayName: "Playfair Display",familyID: "Playfair+Display",category: .serif),
    GoogleFontEntry(displayName: "Crimson Text",    familyID: "Crimson+Text",    category: .serif),
    // Sans-Serif
    GoogleFontEntry(displayName: "Open Sans",       familyID: "Open+Sans",       category: .sansSerif),
    GoogleFontEntry(displayName: "Roboto",          familyID: "Roboto",          category: .sansSerif),
    GoogleFontEntry(displayName: "Lato",            familyID: "Lato",            category: .sansSerif),
    GoogleFontEntry(displayName: "Montserrat",      familyID: "Montserrat",      category: .sansSerif),
    GoogleFontEntry(displayName: "Raleway",         familyID: "Raleway",         category: .sansSerif),
    // Monospace
    GoogleFontEntry(displayName: "JetBrains Mono",  familyID: "JetBrains+Mono",  category: .monospace),
    GoogleFontEntry(displayName: "Fira Mono",       familyID: "Fira+Mono",       category: .monospace),
    GoogleFontEntry(displayName: "Source Code Pro", familyID: "Source+Code+Pro", category: .monospace),
    GoogleFontEntry(displayName: "Inconsolata",     familyID: "Inconsolata",     category: .monospace),
    GoogleFontEntry(displayName: "IBM Plex Mono",   familyID: "IBM+Plex+Mono",   category: .monospace),
]

// ---------------------------------------------------------------------------
// Gradient presets — macOS Tahoe "Macintosh" wallpaper palette
// ---------------------------------------------------------------------------
// WallpaperMacintoshExtension.appex exposes a MacintoshWallpaperColorScheme with
// the tints MACINTOSH_COLOR_{RED,ORANGE,YELLOW,GREEN,BLUE,PURPLE,GRAY,DARK_GRAY,
// SPECTRUM}, each driven by the corresponding NSColor.system*Color. The RGB
// values below are those system colors resolved in the dark appearance on
// macOS 26.5, which is what a fullscreen screensaver renders against.
// ---------------------------------------------------------------------------

struct GradientPreset {
    let name:  String
    let stops: [(color: NSColor, threshold: Float)]
}

enum MacintoshPalette {

    // NSColor.system* resolved through NSAppearance(named: .darkAqua), sRGB.
    static let red    = NSColor(srgbRed: 1.0000, green: 0.2588, blue: 0.2706, alpha: 1)
    static let orange = NSColor(srgbRed: 1.0000, green: 0.5725, blue: 0.1882, alpha: 1)
    static let yellow = NSColor(srgbRed: 1.0000, green: 0.8392, blue: 0.0000, alpha: 1)
    static let green  = NSColor(srgbRed: 0.1882, green: 0.8196, blue: 0.3451, alpha: 1)
    static let blue   = NSColor(srgbRed: 0.0000, green: 0.5686, blue: 1.0000, alpha: 1)
    static let purple = NSColor(srgbRed: 0.8588, green: 0.2039, blue: 0.9490, alpha: 1)
    static let gray   = NSColor(srgbRed: 0.5961, green: 0.5961, blue: 0.6157, alpha: 1)

    /// Blend towards white (t > 0) or black (t < 0) in sRGB.
    private static func shade(_ c: NSColor, _ t: CGFloat) -> NSColor {
        guard let s = c.usingColorSpace(.sRGB) else { return c }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        s.getRed(&r, green: &g, blue: &b, alpha: &a)
        let target: CGFloat = t >= 0 ? 1 : 0
        let k = abs(t)
        return NSColor(srgbRed: r + (target - r) * k,
                       green:   g + (target - g) * k,
                       blue:    b + (target - b) * k,
                       alpha:   1)
    }

    /// The six hue tints, in wheel order, for the auto-cycle option.
    static let cycleTints: [NSColor] = [red, orange, yellow, green, blue, purple]

    /// Blend two tints in sRGB.
    static func lerp(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
        guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return a }
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        x.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        y.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return NSColor(srgbRed: r1 + (r2 - r1) * t,
                       green:   g1 + (g2 - g1) * t,
                       blue:    b1 + (b2 - b1) * t,
                       alpha:   1)
    }

    /// Seconds spent travelling from one tint to the next.
    static let cycleSecondsPerTint: Double = 15

    /// The tint for a given wall-clock time, easing between adjacent tints and
    /// wrapping around the wheel. Interpolating the tint and rebuilding the ramp
    /// (rather than blending two finished ramps) keeps the gradient's shape fixed
    /// and guarantees the cycle passes exactly through each Macintosh colour.
    static func cyclingRamp(at time: Double) -> [(color: NSColor, threshold: Float)] {
        let n   = Double(cycleTints.count)
        let pos = (time / cycleSecondsPerTint).truncatingRemainder(dividingBy: n)
        let i   = Int(pos)
        let f   = CGFloat(pos - Double(i))
        let eased = f * f * (3 - 2 * f)          // smoothstep — no velocity jump at the seams
        return ramp(lerp(cycleTints[i], cycleTints[(i + 1) % cycleTints.count], eased))
    }

    /// A phosphor ramp: bright core → tint → dimmed tint → black background.
    static func ramp(_ tint: NSColor) -> [(color: NSColor, threshold: Float)] {
        [(shade(tint,  0.55), 0.00),
         (tint,               0.14),
         (shade(tint, -0.55), 0.32),
         (.black,             0.50)]
    }

    static let presets: [GradientPreset] = [
        GradientPreset(name: "Classic (default)", stops: [
            (.white, 0.00), (.black, 0.20), (.black, 0.40), (.black, 0.50),
        ]),
        GradientPreset(name: "Macintosh Red",    stops: ramp(red)),
        GradientPreset(name: "Macintosh Orange", stops: ramp(orange)),
        GradientPreset(name: "Macintosh Yellow", stops: ramp(yellow)),
        GradientPreset(name: "Macintosh Green",  stops: ramp(green)),
        GradientPreset(name: "Macintosh Blue",   stops: ramp(blue)),
        GradientPreset(name: "Macintosh Purple", stops: ramp(purple)),
        GradientPreset(name: "Macintosh Gray",   stops: [
            (.white, 0.00), (gray, 0.14), (shade(gray, -0.6), 0.32), (.black, 0.50),
        ]),
        GradientPreset(name: "Macintosh Dark Gray", stops: [
            (shade(gray, 0.2), 0.00), (shade(gray, -0.35), 0.14),
            (shade(gray, -0.75), 0.32), (.black, 0.50),
        ]),
        // MACINTOSH_COLOR_SPECTRUM sweeps the whole tint set rather than one hue.
        GradientPreset(name: "Macintosh Spectrum", stops: [
            (yellow, 0.00), (orange, 0.14), (purple, 0.32), (.black, 0.50),
        ]),
    ]
}

// ---------------------------------------------------------------------------
// PreferencesManager
// ---------------------------------------------------------------------------

final class PreferencesManager {

    static let shared = PreferencesManager()

    private let defaults: UserDefaults
    /// ByHost CFPreferences domain, when ScreenSaverDefaults is available.
    private let moduleName: String?
    private var isLoading = false
    private var lastSaveOrLoad = Date.distantPast

    /// This singleton is touched from every display link thread (macOS creates
    /// one ScreenSaverView per display) as well as the main thread's config
    /// sheet. Unsynchronised, two overlapping load() calls clobber each other's
    /// isLoading flag through its `defer`, so one thread's didSet slips past the
    /// guard and writes to CFPreferences while another is still mutating the
    /// same objects — CFPreferences then deep-copies a torn object and traps.
    /// Recursive because save() legitimately re-enters via didSet during load().
    private let lock = NSRecursiveLock()

    // -----------------------------------------------------------------------
    // Reads go through CFPreferences rather than the UserDefaults object.
    //
    // The Options sheet and the running animation are separate processes. A
    // UserDefaults instance caches values above CFPreferences and will not drop
    // that cache for a ByHost write made by another process, so the animation
    // keeps serving the values it read at launch — which is exactly "my settings
    // don't apply". CFPreferencesCopyValue consults cfprefsd every time.
    // -----------------------------------------------------------------------

    private func rawValue(forKey key: String) -> Any? {
        guard let moduleName else { return defaults.object(forKey: key) }
        return CFPreferencesCopyValue(key as CFString, moduleName as CFString,
                                      kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }

    private func doubleArray(forKey key: String) -> [Double]? {
        (rawValue(forKey: key) as? [NSNumber])?.map(\.doubleValue)
    }

    private func string(forKey key: String) -> String? { rawValue(forKey: key) as? String }
    private func double(forKey key: String) -> Double  { (rawValue(forKey: key) as? NSNumber)?.doubleValue ?? 0 }
    private func bool(forKey key: String) -> Bool      { (rawValue(forKey: key) as? NSNumber)?.boolValue ?? false }

    // Keys
    private enum Key {
        static let gradientRGBA  = "rdGradientRGBA"   // [Double] — 4×4 = 16 values
        static let fontColorRGBA = "rdFontColorRGBA"  // [Double] — 4 values
        static let fontName      = "rdFontName"
        static let fontCategory  = "rdFontCategory"
        static let feed          = "rdFeed"
        static let kill          = "rdKill"
        static let template      = "rdTemplate"
        static let clockVisible  = "rdClockVisible"
        static let cycleColors   = "rdCycleColors"
    }

    // --- Gradient: up to 4 stops, each (r, g, b, threshold) -----------------
    var gradientStops: [(color: NSColor, threshold: Float)] {
        didSet { save() }
    }

    // --- Font color ----------------------------------------------------------
    var fontColor: NSColor {
        didSet { save() }
    }

    // --- Clock font ----------------------------------------------------------
    var selectedFontName: String {
        didSet { save() }
    }
    var selectedFontCategory: FontCategory {
        didSet { save() }
    }

    // --- GS parameters -------------------------------------------------------
    var feed: Float { didSet { save() } }
    var kill: Float { didSet { save() } }
    var selectedTemplate: SaverTemplate { didSet { save() } }
    var clockVisible: Bool { didSet { save() } }
    /// Ignore the saved stops and sweep the Macintosh tints continuously.
    var cycleColors: Bool { didSet { save() } }

    // -----------------------------------------------------------------------
    private init() {
        // Derive the defaults domain from the saver bundle itself — a hardcoded
        // identifier silently drifts from CFBundleIdentifier and then reads and
        // writes a domain nothing else touches.
        let bundleID = Bundle(for: PreferencesManager.self).bundleIdentifier
        if let bundleID, let ssDefaults = ScreenSaverDefaults(forModuleWithName: bundleID) {
            defaults   = ssDefaults
            moduleName = bundleID
            saverLog.info("Using ScreenSaverDefaults domain \(bundleID, privacy: .public) in \(ProcessInfo.processInfo.processName, privacy: .public)")
        } else {
            saverLog.error("ScreenSaverDefaults unavailable for \(bundleID ?? "<no bundle id>", privacy: .public); falling back to UserDefaults.standard")
            defaults   = UserDefaults.standard
            moduleName = nil
        }

        // Defaults before loading
        gradientStops = [
            (NSColor.white,                      0.0),
            (NSColor.black,                      0.2),
            (NSColor.black,                      0.4),
            (NSColor.black,                      0.5),
        ]
        fontColor            = NSColor.white
        selectedFontName     = "Aleo"
        selectedFontCategory = .serif
        feed                 = 0.034
        kill                 = 0.056
        selectedTemplate     = .digitalClock
        clockVisible         = true
        cycleColors          = false

        load()
    }

    // -----------------------------------------------------------------------
    // MARK: - Persistence
    // -----------------------------------------------------------------------

    func save() {
        lock.lock(); defer { lock.unlock() }
        // load() assigns the same stored properties this method reads, and each
        // of them has a didSet that calls save(). Without this guard a reload
        // writes back half-applied state on top of what it is loading.
        guard !isLoading else { return }

        // Gradient: flatten to [Double] (r,g,b,threshold) × 4
        var flat = [Double]()
        for stop in gradientStops {
            var r: CGFloat = 0; var g: CGFloat = 0; var b: CGFloat = 0; var a: CGFloat = 0
            stop.color.usingColorSpace(.sRGB)?.getRed(&r, green: &g, blue: &b, alpha: &a)
            flat += [Double(r), Double(g), Double(b), Double(stop.threshold)]
        }
        // Pad to exactly 16 values if fewer stops
        while flat.count < 16 { flat += [0, 0, 0, 1] }
        defaults.set(flat, forKey: Key.gradientRGBA)

        // Font color
        var fr: CGFloat = 0; var fg: CGFloat = 0; var fb: CGFloat = 0; var fa: CGFloat = 0
        fontColor.usingColorSpace(.sRGB)?.getRed(&fr, green: &fg, blue: &fb, alpha: &fa)
        defaults.set([Double(fr), Double(fg), Double(fb), Double(fa)], forKey: Key.fontColorRGBA)

        defaults.set(selectedFontName,         forKey: Key.fontName)
        defaults.set(selectedFontCategory.rawValue, forKey: Key.fontCategory)
        defaults.set(Double(feed), forKey: Key.feed)
        defaults.set(Double(kill), forKey: Key.kill)
        defaults.set(selectedTemplate.rawValue, forKey: Key.template)
        defaults.set(clockVisible, forKey: Key.clockVisible)
        defaults.set(cycleColors,  forKey: Key.cycleColors)

        // ScreenSaverDefaults writes through CFPreferences, which flushes lazily.
        // The config sheet's host process is frequently torn down immediately
        // after the sheet closes, so an unflushed write is simply lost — which
        // looks exactly like "my settings don't apply". Force it out now.
        defaults.synchronize()
        lastSaveOrLoad = Date()
        saverLog.info("Preferences saved (template=\(self.selectedTemplate.rawValue, privacy: .public))")
    }

    /// Re-read from disk if the on-disk copy may have changed. The config sheet
    /// often runs in a different process instance from the animation, so the
    /// running saver has to pick changes up rather than trusting its own cache.
    func reloadIfStale(interval: TimeInterval = 1.0) {
        lock.lock(); defer { lock.unlock() }
        guard Date().timeIntervalSince(lastSaveOrLoad) >= interval else { return }
        lastSaveOrLoad = Date()
        if let moduleName {
            // Drop the CFPreferences client-side cache so the next read hits cfprefsd.
            CFPreferencesSynchronize(moduleName as CFString,
                                     kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        }
        load()
    }

    func load() {
        lock.lock(); defer { lock.unlock() }
        isLoading = true
        defer { isLoading = false }

        if let flat = doubleArray(forKey: Key.gradientRGBA), flat.count == 16 {
            gradientStops = (0..<4).map { i in
                let r = flat[i*4]; let g = flat[i*4+1]; let b = flat[i*4+2]; let t = flat[i*4+3]
                return (NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1), Float(t))
            }
        }

        if let fc = doubleArray(forKey: Key.fontColorRGBA), fc.count == 4 {
            fontColor = NSColor(srgbRed: CGFloat(fc[0]), green: CGFloat(fc[1]),
                                blue: CGFloat(fc[2]), alpha: CGFloat(fc[3]))
        }

        if let fn = string(forKey: Key.fontName) { selectedFontName = fn }
        if let fcat = string(forKey: Key.fontCategory),
           let cat = FontCategory(rawValue: fcat) { selectedFontCategory = cat }

        let storedFeed = double(forKey: Key.feed)
        if storedFeed != 0 { feed = Float(storedFeed) }
        let storedKill = double(forKey: Key.kill)
        if storedKill != 0 { kill = Float(storedKill) }
        if let tRaw = string(forKey: Key.template),
           let t = SaverTemplate(rawValue: tRaw) { selectedTemplate = t }
        if rawValue(forKey: Key.clockVisible) != nil {
            clockVisible = bool(forKey: Key.clockVisible)
        }
        if rawValue(forKey: Key.cycleColors) != nil {
            cycleColors = bool(forKey: Key.cycleColors)
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Build Metal uniform from prefs
    // -----------------------------------------------------------------------

    func makeDisplayUniforms() -> DisplayUniforms {
        lock.lock(); defer { lock.unlock() }
        func toSIMD(_ color: NSColor, threshold: Float) -> SIMD4<Float> {
            var r: CGFloat = 0; var g: CGFloat = 0; var b: CGFloat = 0; var a: CGFloat = 0
            (color.usingColorSpace(.sRGB) ?? color).getRed(&r, green: &g, blue: &b, alpha: &a)
            return SIMD4<Float>(Float(r), Float(g), Float(b), threshold)
        }

        // When cycling, the saved stops are ignored and the ramp is driven off a
        // wall clock. CACurrentMediaTime is monotonic and independent of the
        // simulation, so the colour keeps drifting smoothly across template
        // changes and renderer rebuilds instead of snapping back.
        let stops = cycleColors
            ? MacintoshPalette.cyclingRamp(at: CACurrentMediaTime())
            : gradientStops
        return DisplayUniforms(
            color1: toSIMD(stops[safe: 0]?.color ?? .white,  threshold: stops[safe: 0]?.threshold ?? 0.0),
            color2: toSIMD(stops[safe: 1]?.color ?? .black,  threshold: stops[safe: 1]?.threshold ?? 0.2),
            color3: toSIMD(stops[safe: 2]?.color ?? .black,  threshold: stops[safe: 2]?.threshold ?? 0.4),
            color4: toSIMD(stops[safe: 3]?.color ?? .black,  threshold: stops[safe: 3]?.threshold ?? 0.5)
        )
    }

    // -----------------------------------------------------------------------
    // MARK: - Font loading
    // -----------------------------------------------------------------------

    /// Note: under the legacyScreenSaver sandbox this resolves inside the host's
    /// container, not the real home directory. That is fine — the config sheet and
    /// the renderer both run in that same process, so they agree on the path.
    var fontsDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("ReactionDiffusionSaver/fonts", isDirectory: true)
    }

    func fontFileURL(for name: String) -> URL {
        return fontsDirectory.appendingPathComponent("\(name).ttf")
    }

    func isFontDownloaded(_ name: String) -> Bool {
        return FileManager.default.fileExists(atPath: fontFileURL(for: name).path)
    }

    /// Download a Google Font's regular-weight TTF to the local cache.
    func downloadFont(_ entry: GoogleFontEntry, completion: @escaping (Bool) -> Void) {
        try? FileManager.default.createDirectory(at: fontsDirectory,
                                                  withIntermediateDirectories: true)

        // Google Fonts CSS2 API — parse to find a TTF/woff URL
        let cssURLString = "https://fonts.googleapis.com/css2?family=\(entry.familyID)&display=swap"
        guard let cssURL = URL(string: cssURLString) else { completion(false); return }

        var request = URLRequest(url: cssURL)
        // Request TTF (older user-agent receives TTF instead of woff2)
        request.setValue("Mozilla/4.0 (compatible)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self, let data, let css = String(data: data, encoding: .utf8) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            // Extract first src: url(...) from CSS
            guard let range = css.range(of: #"url\(([^)]+\.ttf)\)"#,
                                        options: .regularExpression),
                  let fontURL = URL(string: String(css[range])
                    .replacingOccurrences(of: "url(", with: "")
                    .replacingOccurrences(of: ")", with: "")) else {
                // Fallback: try direct fonts.gstatic.com path
                DispatchQueue.main.async { completion(false) }
                return
            }

            URLSession.shared.downloadTask(with: fontURL) { [weak self] tmpURL, _, _ in
                guard let self, let tmpURL else {
                    DispatchQueue.main.async { completion(false) }
                    return
                }
                let dest = self.fontFileURL(for: entry.displayName)
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.copyItem(at: tmpURL, to: dest)
                    self.registerFont(at: dest)
                    DispatchQueue.main.async { completion(true) }
                } catch {
                    DispatchQueue.main.async { completion(false) }
                }
            }.resume()
        }.resume()
    }

    func registerFont(at url: URL) {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    /// Load all previously cached fonts (called at screensaver launch).
    func registerCachedFonts() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: fontsDirectory, includingPropertiesForKeys: nil) else { return }
        for url in urls where url.pathExtension == "ttf" {
            registerFont(at: url)
        }
    }

    func loadFontForClock(size: CGFloat) -> NSFont {
        // Try the selected font by PostScript name (registered above)
        if let f = NSFont(name: selectedFontName, size: size) { return f }
        // Try display name as PostScript name variants
        let candidates = [
            selectedFontName,
            selectedFontName.replacingOccurrences(of: " ", with: "-"),
            selectedFontName.replacingOccurrences(of: " ", with: ""),
        ]
        for name in candidates {
            if let f = NSFont(name: name, size: size) { return f }
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }
}

// ---------------------------------------------------------------------------
// Safe array subscript helper
// ---------------------------------------------------------------------------
private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
