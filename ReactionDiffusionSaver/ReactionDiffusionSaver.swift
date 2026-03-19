import ScreenSaver
import Metal
import QuartzCore
import AppKit
import CoreText

// ---------------------------------------------------------------------------
// ReactionDiffusionSaver — main ScreenSaverView subclass
// ---------------------------------------------------------------------------

@objc(ReactionDiffusionSaver)
final class ReactionDiffusionSaver: ScreenSaverView {

    private var renderer: Renderer?
    private var metalLayer: CAMetalLayer!

    // Clock
    private var lastClockText    = ""
    private var lastClockUpdate  = Date.distantPast  // force update on first frame
    private var lastActiveTemplate: SaverTemplate?

    // Mouse brush
    private var brushUV          = SIMD2<Float>(-1, -1)
    private var trackingArea:    NSTrackingArea?

    // Config sheet
    private var configSheetCtrl: ConfigSheetController?

    // -----------------------------------------------------------------------
    // MARK: - Initialisation
    // -----------------------------------------------------------------------

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        wantsLayer = true
        animationTimeInterval = 1.0 / 60.0
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        animationTimeInterval = 1.0 / 60.0
    }

    override func makeBackingLayer() -> CALayer {
        let ml = CAMetalLayer()
        ml.pixelFormat        = .bgra8Unorm
        ml.framebufferOnly    = false
        ml.displaySyncEnabled = true
        metalLayer = ml
        return ml
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        setupMetal()
        setupMouseTracking()
        PreferencesManager.shared.registerCachedFonts()
    }

    private func setupMetal() {
        guard renderer == nil else { return }
        guard let device = MTLCreateSystemDefaultDevice() else { return }

        // Drawable size = backing pixel dimensions
        let scale  = window?.backingScaleFactor ?? 1.0
        let dw     = Int(bounds.width  * scale)
        let dh     = Int(bounds.height * scale)
        guard dw > 0, dh > 0 else { return }

        metalLayer.device      = device
        metalLayer.drawableSize = CGSize(width: dw, height: dh)

        renderer = Renderer(device: device,
                            drawableWidth:  dw,
                            drawableHeight: dh,
                            pixelFormat:    .bgra8Unorm)
    }

    private func setupMouseTracking() {
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.activeAlways, .mouseMoved,
                                            .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // -----------------------------------------------------------------------
    // MARK: - Animation
    // -----------------------------------------------------------------------

    override func startAnimation() {
        super.startAnimation()
    }

    override func stopAnimation() {
        super.stopAnimation()
    }

    override func animateOneFrame() {
        guard let renderer else { return }

        let prefs    = PreferencesManager.shared
        let template = prefs.selectedTemplate

        // --- Re-initialise simulation if the template changed ----------------
        if template != lastActiveTemplate {
            renderer.initializeSimulation()
            lastClockText   = ""        // force mask rebuild on next tick
            lastClockUpdate = .distantPast
            lastActiveTemplate = template
        }

        // --- Clock update (every 60 s, digital template only) ----------------
        if template == .digitalClock {
            let now = Date()
            if now.timeIntervalSince(lastClockUpdate) >= 60 {
                let cal  = Calendar.current
                let hour = cal.component(.hour,   from: now)
                let min  = cal.component(.minute, from: now)
                let text = String(format: "%02d:%02d", hour, min)

                if text != lastClockText {
                    let scale    = window?.backingScaleFactor ?? 1.0
                    let dw       = bounds.width  * scale
                    let dh       = bounds.height * scale
                    let fontSize = dh * 0.12
                    let font     = prefs.loadFontForClock(size: fontSize)

                    renderer.updateClockMask(
                        text:        text,
                        fontName:    font.fontName,
                        fontSize:    fontSize,
                        displaySize: CGSize(width: dw, height: dh),
                        fontColor:   prefs.fontColor)

                    lastClockText = text
                }
                lastClockUpdate = now
            }
        }

        // --- Metal frame -----------------------------------------------------
        guard let drawable = metalLayer.nextDrawable() else { return }
        renderer.renderFrame(drawable:        drawable,
                             brushUV:         brushUV,
                             displayUniforms: PreferencesManager.shared.makeDisplayUniforms())
    }

    // -----------------------------------------------------------------------
    // MARK: - Mouse tracking
    // -----------------------------------------------------------------------

    override func mouseMoved(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        // AppKit: origin bottom-left → matches GLSL UV convention, no Y flip needed
        brushUV = SIMD2<Float>(
            Float(loc.x / bounds.width),
            Float(loc.y / bounds.height))
    }

    override func mouseEntered(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        brushUV = SIMD2<Float>(
            Float(loc.x / bounds.width),
            Float(loc.y / bounds.height))
    }

    override func mouseExited(with event: NSEvent) {
        brushUV = SIMD2<Float>(-1, -1)
    }

    // -----------------------------------------------------------------------
    // MARK: - Configuration sheet
    // -----------------------------------------------------------------------

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        if configSheetCtrl == nil {
            configSheetCtrl = ConfigSheetController()
        }
        return configSheetCtrl?.window
    }
}
