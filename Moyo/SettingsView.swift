import MoyoKit
import SwiftUI

/// The Settings window (Command-Comma). One tab per topic from the brief,
/// each a grouped Form that sizes to its content. Tabs are empty until their
/// stories are built; each says which story fills it.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.settingsTab) {
            ForEach(SettingsTab.allCases) { tab in
                page(tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .tag(tab)
            }
        }
        .noInitialFocus()
    }

    private func page(_ tab: SettingsTab) -> some View {
        Form {
            switch tab {
            case .look:
                Section {
                    PalettePicker(model: model)
                    Toggle(isOn: Binding(get: { model.cycleColours }, set: { model.cycleColours = $0 })) {
                        Text("Cycle Colours")
                        Text("Sweeps through the Macintosh colours, 15 seconds each.")
                    }
                }
                Section {
                    Toggle("Show Clock", isOn: Binding(get: { model.showClock }, set: { model.showClock = $0 }))
                }
            case .general:
                Section {
                    OpenAtLoginRow()
                }
            default:
                Section {
                    Text(tab.placeholder)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .fitsContent()
        .frame(width: 520)
    }
}

/// The Settings tabs. Snapshot mode walks through every case.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, look, displays, screensaver, power

    var id: String { rawValue }

    var title: String {
        switch self {
        case .look: "Look"
        case .displays: "Displays"
        case .screensaver: "Screensaver"
        case .power: "Power"
        case .general: "General"
        }
    }

    var symbol: String {
        switch self {
        case .look: "paintpalette"
        case .displays: "display.2"
        case .screensaver: "moon.stars"
        case .power: "bolt"
        case .general: "gearshape"
        }
    }

    /// What the tab will hold, until its stories are built.
    var placeholder: String {
        switch self {
        case .look: "Clock Font (S-015)."
        case .displays: "Live Wallpaper and a template for each display (S-024, S-025)."
        case .screensaver: "Use as Screensaver, Classic Screensaver, idle time and hot corners (S-018 to S-022)."
        case .power: "Pause rules (S-027 to S-030)."
        case .general: "Open at Login (S-016)."
        }
    }
}
