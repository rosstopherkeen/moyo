import Foundation
import Testing
@testable import MoyoKit

private func tempFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("moyo-test-\(UUID().uuidString)")
}

@Test("Settings are written to settings.json and read back identically")
func roundTrip() throws {
    let folder = tempFolder()
    let store = SettingsStore(folder: folder)
    store.update { $0 = MoyoSettings(template: .reactionWaves, palette: .darkGray) }
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings.json").path))
    #expect(SettingsStore(folder: folder).current == MoyoSettings(template: .reactionWaves, palette: .darkGray))
}

@Test("A missing file gives the defaults: Digital Clock, Classic")
func missingFile() {
    #expect(SettingsStore(folder: tempFolder()).current == MoyoSettings(template: .digitalClock, palette: .classic))
}

@Test("A damaged file, or one with unknown values, falls back to the defaults")
func damagedFile() throws {
    let folder = tempFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent("settings.json")
    try Data("{ not json".utf8).write(to: file)
    #expect(SettingsStore(folder: folder).current == MoyoSettings())
    try Data(#"{"template": "tiledWaves", "palette": "chartreuse"}"#.utf8).write(to: file)
    #expect(SettingsStore(folder: folder).current == MoyoSettings(template: .tiledWaves, palette: .classic))
}

@Test("Four threads reading and writing at once never tear a value")
func concurrent() async {
    let store = SettingsStore(folder: tempFolder())
    // Each writer writes a matching pair, so a torn read shows a mismatch.
    let pairs: [(PatternTemplate, PatternPalette)] = [
        (.digitalClock, .classic), (.analogClock, .red), (.tiledWaves, .blue), (.reactionWaves, .spectrum),
    ]
    let valid = Set(pairs.map { "\($0.0)-\($0.1)" })
    await withTaskGroup(of: Bool.self) { group in
        for pair in pairs {
            group.addTask {
                var ok = true
                for _ in 0..<200 {
                    store.update { $0 = MoyoSettings(template: pair.0, palette: pair.1) }
                    let now = store.current
                    ok = ok && valid.contains("\(now.template)-\(now.palette)")
                    let disk = store.reload()
                    ok = ok && valid.contains("\(disk.template)-\(disk.palette)")
                }
                return ok
            }
        }
        for await ok in group { #expect(ok) }
    }
}
