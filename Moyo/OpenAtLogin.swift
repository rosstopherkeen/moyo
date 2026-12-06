import AppKit
import ServiceManagement
import SwiftUI

/// Settings > General > Open at Login. The switch always shows what macOS
/// says (`SMAppService.mainApp.status`), so turning it off in System
/// Settings shows here as off.
struct OpenAtLoginRow: View {
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?

    var body: some View {
        Toggle("Open at Login", isOn: Binding(get: { status == .enabled || status == .requiresApproval },
                                              set: { change(to: $0) }))
            .onAppear { refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        if status == .requiresApproval {
            LabeledContent {
                Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
            } label: {
                Text("Allow Moyo in System Settings > General > Login Items.")
                    .foregroundStyle(.secondary)
            }
        }
        if let failure {
            Text(failure).foregroundStyle(.secondary)
        }
    }

    private func refresh() { status = SMAppService.mainApp.status }

    private func change(to on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            failure = nil
        } catch {
            failure = "Unable to change Open at Login. \(error.localizedDescription)"
        }
        refresh()
    }
}

/// True when macOS opened Moyo at login: then it starts in the menu bar only.
enum LaunchReason {
    static var openedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
