import AppKit
import MoyoKit
import SwiftUI

/// Self-test for agents: runs the app's real functions with settings in /tmp,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   APP_SETTINGS=/tmp/Moyo-self ~/Applications/Moyo.app/Contents/MacOS/Moyo --selftest
/// (tools/selftest.sh does this.) Add a check for every story with logic.
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel, openWindow: OpenWindowAction) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard SettingsLocation.isOverridden else {
            print("SELFTEST refused: set APP_SETTINGS to a folder in /tmp")
            finish(code: 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))

            check("the Moyo window is open", NSApp.windows.contains { $0.isVisible && $0.canBecomeMain })
            check("Moyo starts with the Digital Clock", model.template == .digitalClock)
            check("settings stay out of /Users/Shared during tests",
                  !SettingsLocation.folder.path.hasPrefix("/Users/Shared"))
            check("the build is Apple Silicon", isAppleSilicon())
            await EngineChecks.run(model: model)
            await SwitchChecks.run(model: model)
            await PaletteChecks.run(model: model)
            await CycleChecks.run(model: model)
            await ResizeChecks.run()
            await SettingsChecks.run(model: model)
            await MenuBarChecks.run()
            await OpenChecks.run(openWindow: openWindow)
            ClockChecks.run()
            UploadChecks.run()
            ShowClockChecks.run()
            LoginChecks.run()
            AliveChecks.run()

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func isAppleSilicon() -> Bool {
        #if arch(arm64)
        true
        #else
        false
        #endif
    }

    static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
