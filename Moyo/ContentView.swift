import AppKit
import MoyoKit
import SwiftUI

/// The Moyo window: the running pattern, edge to edge.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    /// In full screen the toolbar hides, so the pattern fills the display.
    @State private var isFullScreen = false

    var body: some View {
        Group {
            if model.page == .unavailable || MetalContext.shared == nil {
                PatternUnavailable()
            } else {
                // Below the toolbar at rest (docs/DESIGN.md); edge to edge in full screen.
                PatternCanvas(model: model, ramp: model.palette.ramp)
                    .ignoresSafeArea(edges: isFullScreen ? .all : [])
                    .accessibilityElement()
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel("Pattern: \(model.template.title), \(model.cycleColours ? "Cycle Colours" : "\(model.palette.title) palette")")
            }
        }
        .navigationTitle(model.template.title)
        // The Template pop-up says where you are; long template names would
        // break the 15-character title rule. See docs/DESIGN.md.
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItemGroup(placement: .principal) {
                TemplatePicker(model: model)
                PalettePicker(model: model)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in
            isFullScreen = false
        }
        .task {
            SelfTest.runIfRequested(model: model, openWindow: openWindow)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}

/// The pages snapshot mode captures in the main window.
enum WindowPage: String, CaseIterable {
    /// The running pattern.
    case viewer
    /// The message shown when Metal cannot start.
    case unavailable = "viewer-unavailable"
    /// The pattern in full screen.
    case fullScreen = "viewer-fullscreen"
}
