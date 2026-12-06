import MoyoKit
import SwiftUI

/// The running pattern in SwiftUI: a `PatternView` that follows the model's
/// template and colour ramp.
struct PatternCanvas: NSViewRepresentable {
    var model: AppModel
    var ramp: ColorRamp

    func makeNSView(context: Context) -> PatternView {
        let view = PatternView(frame: .zero)
        view.template = model.template
        view.templateSource = { [model] in model.template }
        view.ramp = ramp
        view.cycleColours = model.cycleColours
        view.showClock = model.showClock
        return view
    }

    func updateNSView(_ view: PatternView, context: Context) {
        view.template = model.template
        view.ramp = ramp
        view.cycleColours = model.cycleColours
        view.showClock = model.showClock
    }
}

/// Shown in place of the pattern when this Mac's graphics cannot start.
struct PatternUnavailable: View {
    var body: some View {
        ContentUnavailableView {
            Text("Unable to draw the pattern.")
        } description: {
            Text("This Mac's graphics could not be started.")
        }
    }
}
