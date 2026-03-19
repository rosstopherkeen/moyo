import AppKit
import ScreenSaver
import CoreText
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
// PreferencesManager
// ---------------------------------------------------------------------------

final class PreferencesManager {

    static let shared = PreferencesManager()

    private let defaults: UserDefaults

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

    // -----------------------------------------------------------------------
    private init() {
        // ScreenSaverDefaults requires a bundle ID; fall back to standard if unavailable
        if let ssDefaults = ScreenSaverDefaults(forModuleWithName: "com.example.ReactionDiffusionSaver") {
            defaults = ssDefaults
        } else {
            defaults = UserDefaults.standard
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

        load()
    }

    // -----------------------------------------------------------------------
    // MARK: - Persistence
    // -----------------------------------------------------------------------

    func save() {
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
    }

    func load() {
        if let flat = defaults.array(forKey: Key.gradientRGBA) as? [Double], flat.count == 16 {
            gradientStops = (0..<4).map { i in
                let r = flat[i*4]; let g = flat[i*4+1]; let b = flat[i*4+2]; let t = flat[i*4+3]
                return (NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1), Float(t))
            }
        }

        if let fc = defaults.array(forKey: Key.fontColorRGBA) as? [Double], fc.count == 4 {
            fontColor = NSColor(srgbRed: CGFloat(fc[0]), green: CGFloat(fc[1]),
                                blue: CGFloat(fc[2]), alpha: CGFloat(fc[3]))
        }

        if let fn = defaults.string(forKey: Key.fontName) { selectedFontName = fn }
        if let fcat = defaults.string(forKey: Key.fontCategory),
           let cat = FontCategory(rawValue: fcat) { selectedFontCategory = cat }

        let storedFeed = defaults.double(forKey: Key.feed)
        if storedFeed != 0 { feed = Float(storedFeed) }
        let storedKill = defaults.double(forKey: Key.kill)
        if storedKill != 0 { kill = Float(storedKill) }
        if let tRaw = defaults.string(forKey: Key.template),
           let t = SaverTemplate(rawValue: tRaw) { selectedTemplate = t }
        if defaults.object(forKey: Key.clockVisible) != nil {
            clockVisible = defaults.bool(forKey: Key.clockVisible)
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Build Metal uniform from prefs
    // -----------------------------------------------------------------------

    func makeDisplayUniforms() -> DisplayUniforms {
        func toSIMD(_ color: NSColor, threshold: Float) -> SIMD4<Float> {
            var r: CGFloat = 0; var g: CGFloat = 0; var b: CGFloat = 0; var a: CGFloat = 0
            (color.usingColorSpace(.sRGB) ?? color).getRed(&r, green: &g, blue: &b, alpha: &a)
            return SIMD4<Float>(Float(r), Float(g), Float(b), threshold)
        }

        let stops = gradientStops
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
