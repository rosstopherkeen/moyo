import AppKit
import MoyoKit
import SwiftUI

/// View > PatternPalette: Classic, then the Macintosh palettes. The current one is checked.
struct PaletteCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            PaletteMenu(model: model)
            CycleColoursToggle(model: model)
            Divider()
        }
    }
}

/// Cycle Colours as a checkmark item: in View and in the menu bar item.
struct CycleColoursToggle: View {
    var model: AppModel

    var body: some View {
        Toggle("Cycle Colours", isOn: Binding(get: { model.cycleColours }, set: { model.cycleColours = $0 }))
    }
}

/// The Palette submenu: in View and in the menu bar item.
struct PaletteMenu: View {
    var model: AppModel

    var body: some View {
        Menu("Palette") {
            PaletteToggle(palette: .classic, model: model)
                .disabled(model.cycleColours)
            Section("Macintosh") {
                ForEach(PatternPalette.macintosh) { PaletteToggle(palette: $0, model: model) }
            }
            .disabled(model.cycleColours)
        }
    }
}

private struct PaletteToggle: View {
    var palette: PatternPalette
    var model: AppModel

    var body: some View {
        Toggle(isOn: Binding(get: { model.palette == palette }, set: { if $0 { model.palette = palette } })) {
            PaletteLabel(palette: palette)
        }
    }
}

/// The PatternPalette pop-up: in the toolbar and on the Look page of Settings.
struct PalettePicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Picker("Palette", selection: $model.palette) {
            PaletteLabel(palette: .classic).tag(PatternPalette.classic)
            Section("Macintosh") {
                ForEach(PatternPalette.macintosh) { PaletteLabel(palette: $0).tag($0) }
            }
        }
        .pickerStyle(.menu)
        .help("Choose the pattern's colours")
        // Cycle Colours chooses the colours while it is on.
        .disabled(model.cycleColours)
    }
}

/// A palette's swatch and name together, so the choice never rests on colour alone.
struct PaletteLabel: View {
    var palette: PatternPalette

    var body: some View {
        Label { Text(palette.title) } icon: { Image(nsImage: PaletteSwatch.image(for: palette)) }
            .labelStyle(.titleAndIcon)
    }
}

/// A small round swatch of a palette's tint. Classic is half white, half black.
/// Drawn as a bitmap, so menus show it in colour (they render SF Symbols in one colour).
enum PaletteSwatch {
    private static var cache: [PatternPalette: NSImage] = [:]

    static func image(for palette: PatternPalette) -> NSImage {
        if let image = cache[palette] { return image }
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size, flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            let tint = palette.swatch
            NSColor(srgbRed: CGFloat(tint.red), green: CGFloat(tint.green), blue: CGFloat(tint.blue), alpha: 1).setFill()
            circle.fill()
            if palette == .classic {
                NSGraphicsContext.saveGraphicsState()
                circle.addClip()
                NSColor.black.setFill()
                NSRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            NSColor.separatorColor.setStroke()
            circle.lineWidth = 1
            circle.stroke()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = palette.title
        cache[palette] = image
        return image
    }
}
