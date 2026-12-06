import CoreGraphics
import CoreText
import Foundation

/// The Digital Clock's walls: the current time drawn as a mask, one byte per
/// simulation cell. 255 marks a wall, 0 open space.
public enum ClockFace {
    /// The font size as a share of the field's height (the old screensaver's value).
    public static let sizeShare: CGFloat = 0.12

    /// Hours and minutes, following the Mac's 12- or 24-hour setting, without AM or PM.
    public static func text(for date: Date, locale: Locale = .autoupdatingCurrent,
                            timeZone: TimeZone = .autoupdatingCurrent) -> String {
        // Like the menu bar clock: "09:41" on a 24-hour Mac, "9:41" on a 12-hour one.
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "H"
        let uses24Hour = pattern.contains("H") || pattern.contains("k")
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone)
            .hour(uses24Hour ? .twoDigits(amPM: .omitted) : .defaultDigits(amPM: .omitted))
            .minute(.twoDigits)
        style.calendar = Calendar(identifier: .gregorian)
        return date.formatted(style)
    }

    /// The start of the next minute: when the digits next change.
    public static func nextChange(after date: Date) -> Date {
        let seconds = date.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: (seconds / 60).rounded(.down) * 60 + 60)
    }

    /// `text` drawn centred in a `width` × `height` mask, rows from the top.
    /// The mask texture is r8Unorm, so the shader sees each byte divided by
    /// 255: a wall must be 255, not 1, or it reads as 0.004 and fails the
    /// shader's `> 0.5` test, and the digits dissolve.
    public static func mask(text: String, width: Int, height: Int) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard width > 0, height > 0,
              let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return pixels }
        let size = CGFloat(height) * sizeShare
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        // Tabular digits, so the clock does not shift sideways as the time changes.
        let tabular = CTFontCreateCopyWithFeatures(font: font)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): tabular,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
        context.setFillColor(gray: 1, alpha: 1)
        context.textPosition = CGPoint(x: (CGFloat(width) - bounds.width) / 2 - bounds.minX,
                                       y: (CGFloat(height) - bounds.height) / 2 - bounds.minY)
        CTLineDraw(line, context)
        // The bitmap's first row is the top row, as the texture expects.
        return pixels.map { $0 > 127 ? 255 : 0 }
    }

    private static func CTFontCreateCopyWithFeatures(font: CTFont) -> CTFont {
        let descriptor = CTFontDescriptorCreateCopyWithFeature(
            CTFontCopyFontDescriptor(font),
            NSNumber(value: kNumberSpacingType), NSNumber(value: kMonospacedNumbersSelector))
        return CTFontCreateWithFontDescriptor(descriptor, CTFontGetSize(font), nil)
    }

    // MARK: - Analog hands

    /// Hand lengths as a share of the field's shorter side.
    public static let hourLength: Float = 0.20
    public static let minuteLength: Float = 0.30
    public static let secondLength: Float = 0.38

    /// Hand angles in radians, counter-clockwise from 3 o'clock (so 12 is π/2).
    /// The second hand sweeps: it includes the fraction of the current second.
    public static func handAngles(for date: Date, calendar: Calendar = .autoupdatingCurrent)
        -> (hour: Float, minute: Float, second: Float) {
        let parts = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let h = Float((parts.hour ?? 0) % 12), m = Float(parts.minute ?? 0)
        let s = Float(parts.second ?? 0) + Float(parts.nanosecond ?? 0) / 1_000_000_000
        let turn = 2 * Float.pi, top = Float.pi / 2
        return (top - (h / 12 + m / 720) * turn, top - (m / 60 + s / 3600) * turn, top - s / 60 * turn)
    }
}
