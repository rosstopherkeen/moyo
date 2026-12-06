import MoyoKit
import SwiftUI

/// The Moyo window: the running pattern, edge to edge.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if model.page == .unavailable || MetalContext.shared == nil {
                PatternUnavailable()
            } else {
                // Below the toolbar at rest (docs/DESIGN.md); full screen hides the toolbar.
                PatternCanvas(model: model, ramp: model.palette.ramp)
                    .accessibilityElement()
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel("Pattern: \(model.template.title), \(model.palette.title) palette")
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
        .task {
            SelfTest.runIfRequested(model: model)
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
}
