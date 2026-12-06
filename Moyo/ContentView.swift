import SwiftUI

/// The Moyo window. For now a dark stand-in where the pattern will run;
/// the pattern itself comes with S-001.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Rectangle()
            .fill(.black)
            .ignoresSafeArea()
            .accessibilityLabel("Pattern: \(model.template.title)")
            .navigationTitle(model.template.title)
            // The Template pop-up (S-002) says where you are; long template names
            // would break the 15-character title rule. See docs/DESIGN.md.
            .toolbar(removing: .title)
            .task {
                SelfTest.runIfRequested(model: model)
                Snapshot.runIfRequested(model: model, openSettings: openSettings)
            }
    }
}

/// The pages snapshot mode captures in the main window.
enum WindowPage: String, CaseIterable {
    case viewer
}
