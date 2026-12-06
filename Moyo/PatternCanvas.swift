import MoyoKit
import SwiftUI

/// The running pattern in SwiftUI: a `PatternView` that follows the model's
/// template and colour ramp.
struct PatternCanvas: NSViewRepresentable {
    var template: PatternTemplate
    var ramp: ColorRamp

    func makeNSView(context: Context) -> PatternView {
        let view = PatternView(frame: .zero)
        view.template = template
        view.ramp = ramp
        return view
    }

    func updateNSView(_ view: PatternView, context: Context) {
        view.template = template
        view.ramp = ramp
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
