import AppKit
import MoyoKit
import QuartzCore

/// An NSView that runs a pattern. The Metal layer is a sublayer of the view's
/// own layer (a screensaver host replaces a view's backing layer), and frames
/// come from `NSView.displayLink`, which follows the display the view is on.
final class PatternView: NSView {
    private let metalLayer = CAMetalLayer()
    private(set) var engine: PatternEngine?
    private(set) var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    /// Frames drawn since the view went on screen.
    private(set) var framesDrawn = 0
    /// The frame count when the field last restarted for a new template.
    private(set) var lastStartFrame = 0

    /// The template to run. Changing it restarts the field.
    var template: PatternTemplate = .standard {
        didSet {
            if template != oldValue, engine?.template != template {
                engine?.start(template)
                lastStartFrame = framesDrawn
            }
        }
    }

    /// Read at the start of every frame, so a switch lands on the very next
    /// frame instead of waiting for the view hierarchy to update.
    var templateSource: (() -> PatternTemplate)?

    /// The colour ramp. Changing it recolours the next frame; the field keeps running.
    var ramp: ColorRamp = .classic {
        didSet { if !cycleColours { engine?.ramp = ramp } }
    }

    /// Show Clock: the Digital Clock's digits and the Analog Clock's hands.
    var showClock = true {
        didSet { engine?.showClock = showClock }
    }

    /// Cycle Colours: each frame takes its ramp from `ColorCycle` instead.
    var cycleColours = false {
        didSet { if !cycleColours { engine?.ramp = ramp } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        if let context = MetalContext.shared {
            metalLayer.device = context.device
            metalLayer.pixelFormat = context.pixelFormat
        }
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = true
        metalLayer.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull()]
        layer?.addSublayer(metalLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isOpaque: Bool { true }

    // MARK: - Size

    override func layout() {
        super.layout()
        resizeDrawable()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeDrawable()
    }

    private func resizeDrawable() {
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.frame = bounds
        metalLayer.contentsScale = scale
        CATransaction.commit()
        let width = Int(bounds.width * scale), height = Int(bounds.height * scale)
        guard width > 0, height > 0 else { return }
        metalLayer.drawableSize = CGSize(width: width, height: height)
        let size = Chemistry.simulationSize(width: width, height: height)
        if engine?.width != size.width || engine?.height != size.height {
            makeEngine(width: size.width, height: size.height)
        }
    }

    private func makeEngine(width: Int, height: Int) {
        guard let context = MetalContext.shared else { return }
        if let old = engine, old.template == template,
           let resized = PatternEngine(resizing: old, width: width, height: height) {
            engine = resized
            return
        }
        engine = PatternEngine(context: context, width: width, height: height, template: template)
        engine?.ramp = ramp
        engine?.showClock = showClock
    }

    // MARK: - Pointer

    /// In full screen the pointer hides after this many seconds without moving.
    static let pointerIdleDelay: CFTimeInterval = 2
    private var pointerLocation = NSPoint.zero
    private var pointerMoved: CFTimeInterval = 0
    /// True once the pointer was hidden; it shows again by itself when moved.
    private(set) var pointerHidden = false

    private func hidePointerWhenIdle(now: CFTimeInterval) {
        let location = NSEvent.mouseLocation
        if location != pointerLocation || pointerMoved == 0 {
            pointerLocation = location
            pointerMoved = now
            pointerHidden = false
        }
        guard window?.styleMask.contains(.fullScreen) == true, window?.isKeyWindow == true,
              !pointerHidden, now - pointerMoved >= Self.pointerIdleDelay else { return }
        NSCursor.setHiddenUntilMouseMoves(true)
        pointerHidden = true
    }

    // MARK: - Frames

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            startFrames()
        } else {
            stopFrames()
        }
    }

    private func startFrames() {
        guard displayLink == nil, MetalContext.shared != nil else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastFrame = 0
    }

    private func stopFrames() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func frame(_ link: CADisplayLink) {
        guard let engine, let context = MetalContext.shared,
              let drawable = metalLayer.nextDrawable(),
              let commandBuffer = context.queue.makeCommandBuffer() else { return }
        if let wanted = templateSource?(), wanted != template { template = wanted }
        let now = link.timestamp
        hidePointerWhenIdle(now: now)
        // The display link's clock is monotonic, so a template switch never restarts the sweep.
        if cycleColours { engine.ramp = ColorCycle.ramp(at: now) }
        let elapsed = lastFrame == 0 ? 1.0 / 60 : now - lastFrame
        lastFrame = now
        engine.encodeFrame(commandBuffer, elapsed: elapsed)
        engine.encodeDisplay(commandBuffer, into: drawable.texture)
        commandBuffer.present(drawable)
        engine.commit(commandBuffer)
        framesDrawn += 1
    }
}
