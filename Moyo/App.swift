import AppKit
import MoyoKit
import SwiftUI

// Moyo
//   Moyo                          the app
//   APP_SETTINGS=<dir> Moyo       keep settings in another folder (tests, snapshots)
//   APP_SNAPSHOT=<dir> Moyo       save a PNG of every page and Settings tab in light and dark mode, then quit
//   Moyo --selftest               run the self-test and quit with 0 or 1 (tools/selftest.sh)
//   APP_ACCENT=<id> Moyo          run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Moyo               draw the 4 pt grid and the layout probes over the window

@main
struct MoyoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Moyo", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 480, minHeight: 320)
                // Full screen shows only the pattern; the toolbar comes back with the menu bar.
                .windowToolbarFullScreenVisibility(.onHover)
        }
        .defaultSize(width: 960, height: 600)
        .windowToolbarStyle(.unified)
        .commands {
            ToolbarCommands()
            TemplateCommands(model: model)
            PaletteCommands(model: model)
            OpenMoyoCommand()
        }

        MenuBarExtra("Moyo", systemImage: "circle.hexagongrid") {
            MenuBarMenu(model: model)
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Read now: the launch event is gone once launching finishes.
        openedAtLogin = LaunchReason.openedAtLogin
    }

    private var openedAtLogin = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if openedAtLogin {
            // Opened at login: start in the menu bar, with no window.
            DockPolicy.shared.start()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    for window in DockPolicy.openWindows { window.close() }
                    NSApp.setActivationPolicy(.accessory)
                }
            }
            return
        }
        // Started from a terminal, the process is not a foreground app yet.
        // The menu bar-only mode comes with S-011.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        DockPolicy.shared.start()
    }

    /// Closing the last window leaves Moyo running in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Where settings live: `/Users/Shared/Moyo/settings.json`, which the
/// screensaver can read too. Tests and snapshots point APP_SETTINGS at a
/// folder in /tmp so they never touch it.
enum SettingsLocation {
    /// True when APP_SETTINGS points somewhere else (tests, snapshots).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_SETTINGS"] ?? "").isEmpty
    }

    static var folder: URL {
        if let path = ProcessInfo.processInfo.environment["APP_SETTINGS"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return URL(fileURLWithPath: "/Users/Shared/Moyo", isDirectory: true)
    }
}

/// App-wide state that menus, toolbars and views share.
@Observable
final class AppModel {
    /// `settings.json` in SettingsLocation.folder: what Moyo shows survives a restart.
    let store = SettingsStore(folder: SettingsLocation.folder)

    /// The template shown in the Moyo window.
    var template: PatternTemplate {
        didSet { if template != oldValue { store.update { $0.template = template } } }
    }

    /// The colours the pattern is drawn in.
    var palette: PatternPalette {
        didSet { if palette != oldValue { store.update { $0.palette = palette } } }
    }

    /// Cycle Colours: the palette sweeps through the Macintosh tints.
    var cycleColours: Bool {
        didSet { if cycleColours != oldValue { store.update { $0.cycleColours = cycleColours } } }
    }

    /// Show Clock: the Digital Clock's digits and the Analog Clock's hands.
    var showClock: Bool {
        didSet { if showClock != oldValue { store.update { $0.showClock = showClock } } }
    }

    init() {
        let saved = store.current
        showClock = saved.showClock
        template = saved.template
        palette = saved.palette
        cycleColours = saved.cycleColours
    }

    /// The page the Moyo window shows. Only snapshot mode changes it.
    var page: WindowPage = .viewer

    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !SettingsLocation.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }
}
