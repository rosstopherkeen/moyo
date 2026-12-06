import Foundation
import Testing
@testable import MoyoKit

private let utc = TimeZone(identifier: "UTC")!
private func at(_ h: Int, _ m: Int, _ s: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: Double(h * 3600 + m * 60) + s)
}

@Test("Wall pixels are 255, never 1, so the shader's > 0.5 test passes")
func maskBytes() {
    let mask = ClockFace.mask(text: "12:34", width: 400, height: 240)
    #expect(Set(mask).isSubset(of: [0, 255]))
    #expect(mask.contains(255))
}

@Test("The digits are centred")
func maskCentred() {
    let w = 400, h = 240
    let mask = ClockFace.mask(text: "88:88", width: w, height: h)
    var xs: [Int] = [], ys: [Int] = []
    for y in 0..<h { for x in 0..<w where mask[y * w + x] == 255 { xs.append(x); ys.append(y) } }
    let cx = Double(xs.min()! + xs.max()!) / 2, cy = Double(ys.min()! + ys.max()!) / 2
    #expect(abs(cx - Double(w) / 2) < 4)
    #expect(abs(cy - Double(h) / 2) < 4)
}

@Test("The digits change on the minute, not before")
func changesOnMinute() {
    let en24 = Locale(identifier: "en_GB")
    #expect(ClockFace.text(for: at(9, 41, 0), locale: en24, timeZone: utc) == "09:41")
    #expect(ClockFace.text(for: at(9, 41, 59.9), locale: en24, timeZone: utc) == "09:41")
    #expect(ClockFace.text(for: at(9, 42, 0), locale: en24, timeZone: utc) == "09:42")
    #expect(ClockFace.nextChange(after: at(9, 41, 12.5)) == at(9, 42, 0))
    #expect(ClockFace.nextChange(after: at(9, 42, 0)) == at(9, 43, 0))
}

@Test("A 12-hour Mac shows no AM or PM")
func twelveHour() {
    let text = ClockFace.text(for: at(21, 5, 0), locale: Locale(identifier: "en_US"), timeZone: utc)
    #expect(text == "9:05")
}
