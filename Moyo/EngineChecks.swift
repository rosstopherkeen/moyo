import AppKit
import ServiceManagement
import Metal
import MoyoKit
import SwiftUI

/// Self-test checks for the pattern engine (S-001 and on). They run the real
/// shaders on the GPU, so they catch what a unit test of MoyoKit cannot.
@MainActor
enum EngineChecks {
    static func run(model: AppModel) async {
        func check(_ name: String, _ ok: Bool, _ detail: String = "") { SelfTest.check(name, ok, detail) }
        guard let context = MetalContext.shared else {
            check("Metal starts", false, "MetalContext.shared is nil")
            return
        }
        check("shaders load from the code's own bundle",
              context.shaderBundle == Bundle(for: MetalContext.self))
        // A bundle with no shaders must fail cleanly, not fall back to Bundle.main.
        let empty = Bundle(path: "/System/Library/Frameworks/Foundation.framework")!
        check("a bundle without shaders fails cleanly", MetalContext(bundle: empty) == nil)

        // The live view in the Moyo window.
        guard let view = patternView() else {
            check("the Moyo window shows a pattern view", false)
            return
        }
        let before = view.framesDrawn
        try? await Task.sleep(for: .seconds(0.5))
        check("frames come from NSView.displayLink",
              view.displayLink != nil && view.framesDrawn > before,
              "frames \(before) -> \(view.framesDrawn)")
        if let engine = view.engine {
            check("every view shares one device and command queue", engine.context === context)
            let drawable = view.layer?.sublayers?.compactMap { $0 as? CAMetalLayer }.first?.drawableSize ?? .zero
            check("the simulation runs at half the drawable size",
                  engine.width == Int(drawable.width) / 2 && engine.height == Int(drawable.height) / 2,
                  "\(engine.width)x\(engine.height) for \(drawable)")
            let first = engine.readField()
            try? await Task.sleep(for: .seconds(0.2))
            check("the pattern moves", engine.readField() != first)
        } else {
            check("the pattern view has an engine", false)
        }

        // Clamping: start far out of range; one step must bring every cell into 0...1.
        for template in PatternTemplate.allCases {
            guard let engine = PatternEngine(context: context, width: 64, height: 48, template: template) else {
                check("\(template.title) engine starts", false)
                continue
            }
            var wild = Field(width: 64, height: 48)
            for i in wild.cells.indices { wild.cells[i] = SIMD2(i.isMultiple(of: 2) ? -3 : 4, i.isMultiple(of: 3) ? 5 : -2) }
            engine.load(wild)
            engine.runSteps(1)
            let cells = engine.readField().cells
            check("\(template.title) clamps U and V to 0...1",
                  cells.allSatisfy { $0.x >= 0 && $0.x <= 1 && $0.y >= 0 && $0.y <= 1 })
        }
    }

    static func patternView() -> PatternView? {
        func find(_ view: NSView) -> PatternView? {
            if let view = view as? PatternView { return view }
            for sub in view.subviews { if let found = find(sub) { return found } }
            return nil
        }
        for window in NSApp.windows {
            if let content = window.contentView, let found = find(content) { return found }
        }
        return nil
    }
}

/// S-002: switching templates restarts the field within one frame.
@MainActor
enum SwitchChecks {
    static func run(model: AppModel) async {
        guard let view = EngineChecks.patternView(), let before = view.engine?.starts else {
            SelfTest.check("switching templates restarts the field", false, "no pattern view")
            return
        }
        let frames = view.framesDrawn
        model.template = .tiledWaves
        // Wait for SwiftUI to pass the change on, then count the frames drawn meanwhile.
        for _ in 0..<200 where view.engine?.template != .tiledWaves {
            try? await Task.sleep(for: .milliseconds(1))
        }
        let engine = view.engine
        SelfTest.check("switching templates restarts the field within one frame",
                       engine?.template == .tiledWaves && (engine?.starts ?? 0) > before && view.lastStartFrame - frames <= 1,
                       "template \(engine?.template.title ?? "none"), frames \(view.lastStartFrame - frames)")
        model.template = .standard
    }
}

/// S-003: the Digital Clock's walls.
@MainActor
enum ClockChecks {
    static func run() {
        guard let context = MetalContext.shared,
              let engine = PatternEngine(context: context, width: 320, height: 200, template: .digitalClock) else {
            SelfTest.check("the Digital Clock starts", false)
            return
        }
        engine.updateWalls()
        let mask = engine.readMask()
        SelfTest.check("the clock mask on the GPU holds 255 for walls", mask.contains(255) && Set(mask).isSubset(of: [0, 255]))
        engine.runSteps(400)
        let field = engine.readField()
        let walls = mask.indices.filter { mask[$0] == 255 }
        SelfTest.check("the pattern never grows into the digits",
                       walls.allSatisfy { field.cells[$0].y == 0 && field.cells[$0].x == 1 })
        SelfTest.check("the walls show the current time", engine.clockText == ClockFace.text(for: Date()))
    }
}

/// S-004 to S-007: each template's field is still alive after a long run.
@MainActor
enum AliveChecks {
    /// Mean V of a field that has flooded solid (Holes fills to about 0.25 everywhere).
    static let floodLevel: Float = 0.2
    static func run(_ template: PatternTemplate, steps: Int = 2000, check: (Field) -> (Bool, String)) {
        guard let context = MetalContext.shared,
              let engine = PatternEngine(context: context, width: 480, height: 300, template: template) else {
            SelfTest.check("\(template.title) starts", false)
            return
        }
        engine.runSteps(steps)
        let (ok, detail) = check(engine.readField())
        SelfTest.check("\(template.title) is still alive after \(steps) steps (\(detail))", ok)
    }

    static func run() {
        run(.analogClock) { field in
            let alive = field.count(vAbove: 0.1)
            return (alive > 0, "\(alive) cells with V above 0.1")
        }
        run(.tiledWaves) { field in
            var centre = 0
            for y in 100..<200 { for x in 160..<320 where field[x, y].y > 0.1 { centre += 1 } }
            return (centre > 0, "\(centre) live cells in the centre")
        }
        run(.cellularMembrane, steps: 5000) { field in
            let mean = field.cells.reduce(0) { $0 + $1.y } / Float(field.cells.count)
            let share = Float(field.count(vAbove: 0.1)) / Float(field.cells.count)
            return (mean < floodLevel && share > 0, "mean V \(mean), \(Int(share * 100))% above 0.1")
        }
        guard let context = MetalContext.shared,
              let waves = PatternEngine(context: context, width: 480, height: 300, template: .reactionWaves) else { return }
        waves.runSteps(2000)
        let a = waves.readField(layer: 0).count(vAbove: 0.1), b = waves.readField(layer: 1).count(vAbove: 0.1)
        SelfTest.check("Reaction Waves' layers are both alive after 2000 steps (A \(a), B \(b) cells above 0.1)", a > 0 && b > 0)
    }
}

/// S-008: a new palette recolours the next frame and leaves the field running.
@MainActor
enum PaletteChecks {
    static func run(model: AppModel) async {
        guard let view = EngineChecks.patternView(), let engine = view.engine else {
            SelfTest.check("changing the palette recolours the pattern", false, "no pattern view")
            return
        }
        // Let any template change still on its way land first.
        for _ in 0..<200 where engine.template != model.template {
            try? await Task.sleep(for: .milliseconds(1))
        }
        let starts = engine.starts, steps = engine.stepCount
        model.palette = .blue
        for _ in 0..<200 where engine.ramp != PatternPalette.blue.ramp {
            try? await Task.sleep(for: .milliseconds(1))
        }
        SelfTest.check("changing the palette recolours without restarting the field",
                       engine.ramp == PatternPalette.blue.ramp && engine.starts == starts && engine.stepCount >= steps)
        model.palette = .standard
    }
}

/// S-009: a new size carries the pattern over instead of starting again.
@MainActor
enum ResizeChecks {
    static func run() async {
        guard let view = EngineChecks.patternView(), let window = view.window, let before = view.engine else {
            SelfTest.check("resizing keeps the pattern", false, "no pattern view")
            return
        }
        let size = window.frame.size
        window.setContentSize(NSSize(width: size.width + 160, height: size.height + 100))
        for _ in 0..<500 where view.engine === before { try? await Task.sleep(for: .milliseconds(2)) }
        if let after = view.engine, after !== before {
            let alive = after.readField().count(vAbove: 0.1)
            SelfTest.check("a new size rebuilds the simulation without restarting it (\(after.width)x\(after.height), \(alive) live cells)",
                           after.starts == before.starts && after.stepCount >= before.stepCount && alive > 0)
        } else {
            SelfTest.check("a new size rebuilds the simulation", false, "the engine was not rebuilt")
        }
        window.setContentSize(window.contentRect(forFrameRect: NSRect(origin: .zero, size: size)).size)
    }
}

/// S-010: every save announces itself to other processes.
@MainActor
enum SettingsChecks {
    nonisolated(unsafe) static var heard = 0

    static func run(model: AppModel) async {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in SettingsChecks.heard += 1 },
                                        SettingsStore.changedNotification as CFString, nil, .deliverImmediately)
        let before = heard
        model.palette = .green
        for _ in 0..<200 where heard == before { try? await Task.sleep(for: .milliseconds(5)) }
        SelfTest.check("saving posts com.rosskeen.moyo.settings-changed", heard > before)
        let onDisk = SettingsStore(folder: SettingsLocation.folder).current
        SelfTest.check("the palette is saved to settings.json", onDisk.palette == .green,
                       "file says \(onDisk.palette)")
        model.palette = .standard
        let start = Date()
        model.template = .cellularMembrane
        var saved = SettingsStore(folder: SettingsLocation.folder).current.template
        while saved != .cellularMembrane, Date().timeIntervalSince(start) < 1 {
            try? await Task.sleep(for: .milliseconds(10))
            saved = SettingsStore(folder: SettingsLocation.folder).current.template
        }
        SelfTest.check("a menu choice is saved for every surface within one second", saved == .cellularMembrane)
        model.template = .standard
        CFNotificationCenterRemoveEveryObserver(center, nil)
    }
}

/// Writes wait for the GPU: a field loaded while steps are still running
/// must not be overwritten by them.
@MainActor
enum UploadChecks {
    static func run() {
        guard let context = MetalContext.shared,
              let engine = PatternEngine(context: context, width: 480, height: 300, template: .tiledWaves),
              let commandBuffer = context.queue.makeCommandBuffer() else { return }
        engine.encodeSteps(commandBuffer, count: 2000, delta: Chemistry.maxDelta)
        engine.commit(commandBuffer)              // still running on the GPU
        var known = Field(width: 480, height: 300)
        known.cells[1234] = SIMD2(0.25, 0.75)
        engine.load(known)
        SelfTest.check("a new field waits for the frame still on the GPU", engine.readField() == known)
    }
}

/// S-011: with no window open, Moyo is a menu bar item only.
@MainActor
enum MenuBarChecks {
    static func run() async {
        let main = NSApp.windows.first { $0.identifier?.rawValue == "main" && $0.isVisible }
        main?.performClose(nil)
        for _ in 0..<200 where NSApp.activationPolicy() != .accessory { try? await Task.sleep(for: .milliseconds(5)) }
        SelfTest.check("with no window open Moyo has no Dock icon (.accessory)", NSApp.activationPolicy() == .accessory)
        let item = NSApp.windows.contains { String(describing: type(of: $0)).contains("StatusBar") }
        SelfTest.check("the menu bar item is there", item)
    }
}

/// S-012: Open Moyo brings the window back with a Dock icon.
@MainActor
enum OpenChecks {
    static func run(openWindow: OpenWindowAction) async {
        MoyoWindows.openMain(openWindow)
        var main: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == "main" && $0.isVisible } }
        for _ in 0..<400 where main?.isKeyWindow != true { try? await Task.sleep(for: .milliseconds(5)) }
        SelfTest.check("Open Moyo switches to .regular", NSApp.activationPolicy() == .regular)
        SelfTest.check("Open Moyo makes the window key", main?.isKeyWindow == true)
        main?.performClose(nil)
        for _ in 0..<200 where NSApp.activationPolicy() != .accessory { try? await Task.sleep(for: .milliseconds(5)) }
        SelfTest.check("closing it again switches back to .accessory", NSApp.activationPolicy() == .accessory)
    }
}

/// S-014: Cycle Colours drives the ramp from the clock.
@MainActor
enum CycleChecks {
    static func run(model: AppModel) async {
        guard let view = EngineChecks.patternView(), let engine = view.engine else {
            SelfTest.check("Cycle Colours recolours the pattern", false, "no pattern view")
            return
        }
        model.cycleColours = true
        try? await Task.sleep(for: .milliseconds(200))
        let first = engine.ramp
        try? await Task.sleep(for: .milliseconds(500))
        SelfTest.check("Cycle Colours keeps changing the colours", view.engine?.ramp != first && first != model.palette.ramp)
        model.cycleColours = false
        try? await Task.sleep(for: .milliseconds(100))
        SelfTest.check("turning it off brings the chosen palette back", view.engine?.ramp == model.palette.ramp)
    }
}

/// S-015: hiding the clock removes the walls at once, in both clock templates.
@MainActor
enum ShowClockChecks {
    static func run() {
        guard let context = MetalContext.shared,
              let digital = PatternEngine(context: context, width: 320, height: 200, template: .digitalClock),
              let analog = PatternEngine(context: context, width: 320, height: 200, template: .analogClock) else { return }
        digital.updateWalls()
        digital.showClock = false
        SelfTest.check("hiding the clock clears the Digital Clock's digits at once", !digital.readMask().contains(255))
        // Fill the field with V, step once: hidden hands write no walls (U = 1, V = 0).
        var full = Field(width: 320, height: 200)
        for i in full.cells.indices { full.cells[i] = SIMD2(0.5, 0.25) }
        analog.showClock = false
        analog.load(full)
        analog.runSteps(1)
        let centre = analog.readField()[160, 100]
        SelfTest.check("hiding the clock removes the Analog Clock's hands", centre.y > 0.1, "centre \(centre)")
        analog.showClock = true
        analog.load(full)
        analog.runSteps(1)
        SelfTest.check("showing it puts the hands back", analog.readField()[160, 100] == SIMD2(1, 0))
    }
}

/// S-016: the switch reads macOS's own status. The self-test never registers.
@MainActor
enum LoginChecks {
    static func run() {
        let status = SMAppService.mainApp.status
        SelfTest.check("Open at Login can read macOS's status (\(status.rawValue))",
                       [.enabled, .notRegistered, .requiresApproval, .notFound].contains(status))
        SelfTest.check("a normal launch is not taken for a login launch", !LaunchReason.openedAtLogin)
    }
}
