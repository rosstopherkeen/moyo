import AppKit
import MoyoKit
import SwiftUI

/// The menu bar item's menu: what is showing, Open Moyo, Settings and Quit.
struct MenuBarMenu: View {
    var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("\(model.template.title), \(model.palette.title)")
        Divider()
        Button("Open Moyo") { openWindow(id: "main") }
            .keyboardShortcut("0")
        SettingsLink { Text("Settings…") }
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
