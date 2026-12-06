import AppKit
import MoyoKit
import SwiftUI

/// The menu bar item's menu: what is showing, Open Moyo, Settings and Quit.
struct MenuBarMenu: View {
    var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text("\(model.template.title), \(model.cycleColours ? "Cycle Colours" : model.palette.title)")
        Divider()
        TemplateMenu(model: model)
        PaletteMenu(model: model)
        CycleColoursToggle(model: model)
        Divider()
        Button("Open Moyo") { MoyoWindows.openMain(openWindow) }
            .keyboardShortcut("0")
        Button("Settings…") { MoyoWindows.openSettings(openSettings) }
            .keyboardShortcut(",")
        Divider()
        Button("Quit Moyo") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// Moyo has a Dock icon only while one of its windows is open; otherwise it
/// lives in the menu bar alone (docs/research/platform.md, decision 3).
@MainActor
final class DockPolicy {
    static let shared = DockPolicy()
    private var observers: [any NSObjectProtocol] = []

    /// The windows that count: titled ones (the Moyo window, Settings), not
    /// the menu bar item's own windows.
    static var openWindows: [NSWindow] {
        NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
    }

    func start() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { _ in
            // The closing window is still visible now; decide on the next turn.
            DispatchQueue.main.async { MainActor.assumeIsolated { DockPolicy.update() } }
        })
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { DockPolicy.update() }
        })
    }

    static func update() {
        let wanted: NSApplication.ActivationPolicy = openWindows.isEmpty ? .accessory : .regular
        if NSApp.activationPolicy() != wanted { NSApp.setActivationPolicy(wanted) }
    }
}

/// Opening a window from the menu bar: Moyo gets its Dock icon back and
/// comes to the front, so the window is key even when another app was active.
@MainActor
enum MoyoWindows {
    static func openMain(_ openWindow: OpenWindowAction) {
        NSApp.setActivationPolicy(.regular)
        openWindow(id: "main")
        NSApp.activate()
    }

    static func openSettings(_ openSettings: OpenSettingsAction) {
        NSApp.setActivationPolicy(.regular)
        openSettings()
        NSApp.activate()
    }
}

/// Window > Open Moyo (Command-0), for when the window was closed.
struct OpenMoyoCommand: Commands {
    var body: some Commands {
        CommandGroup(before: .windowList) {
            OpenMoyoButton()
            Divider()
        }
    }
}

private struct OpenMoyoButton: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Open Moyo") { MoyoWindows.openMain(openWindow) }
            .keyboardShortcut("0")
    }
}
