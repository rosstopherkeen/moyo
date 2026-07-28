import ScreenSaver
import Metal
import QuartzCore
import AppKit
import CoreVideo
import CoreText

// ---------------------------------------------------------------------------
// ReactionDiffusionSaver — ScreenSaverView driving Metal via CVDisplayLink
//
// Black-screen root-fix: do NOT override makeBackingLayer(). Instead add a
// CAMetalLayer as a plain sublayer in startAnimation(). CVDisplayLink drives
// rendering on a background thread; we hop to main for nextDrawable().
// ---------------------------------------------------------------------------

@objc(ReactionDiffusionSaver)
final class ReactionDiffusionSaver: ScreenSaverView {

    // Metal
    private var metalLayer:    CAMetalLayer?
    private var renderer:      Renderer?
    private var displayLink:   CVDisplayLink?

    // Renderer creation is attempted from both the main thread and the display
    // link thread; this keeps the two from racing to build one.
    private let rendererLock = NSLock()
    private var rendererFailed = false

    // Clock (digital template)
    private var lastClockText   = ""
    private var lastClockUpdate = Date.distantPast
    private var lastTemplate:   SaverTemplate?

    // Config sheet
    private var configSheetCtrl: ConfigSheetController?

    // -----------------------------------------------------------------------
    // MARK: - Init
    // -----------------------------------------------------------------------

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    deinit {
        // The display link callback holds an unretained pointer to self; it must
        // not be able to fire after we go away.
        if let dl = displayLink { CVDisplayLinkStop(dl) }
    }

    // -----------------------------------------------------------------------
    // MARK: - Lifecycle
    // -----------------------------------------------------------------------

    override func startAnimation() {
        super.startAnimation()
        setupMetalLayerIfNeeded()
        setupRendererIfNeeded()
        startDisplayLink()
        PreferencesManager.shared.registerCachedFonts()
    }

    override func stopAnimation() {
        stopDisplayLink()
        super.stopAnimation()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Resize the metal sublayer whenever we move to a new window
        DispatchQueue.main.async { [weak self] in
            self?.resizeMetalLayer()
            self?.setupRendererIfNeeded()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        resizeMetalLayer()
        setupRendererIfNeeded()
    }

    // -----------------------------------------------------------------------
    // MARK: - Metal setup
    // -----------------------------------------------------------------------

    /// Creates and attaches the CAMetalLayer. Main thread only, runs once.
    private func setupMetalLayerIfNeeded() {
        guard metalLayer == nil else { return }
        guard let device = MTLCreateSystemDefaultDevice() else {
            saverLog.error("No Metal device available")
            return
        }

        let ml = CAMetalLayer()
        ml.device             = device
        ml.pixelFormat        = .bgra8Unorm
        ml.framebufferOnly    = true
        ml.displaySyncEnabled = true
        ml.contentsScale      = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        metalLayer = ml

        // Add as sublayer — NOT as backing layer. The screensaver framework
        // manages the view's backing layer; adding Metal as a sublayer avoids
        // any compositing conflicts that cause a black screen.
        layer?.addSublayer(ml)
        resizeMetalLayer()
    }

    /// Creates the Renderer once the layer has a real drawable size. Safe to call
    /// repeatedly and from any thread — startAnimation() often runs before the
    /// view has been laid out, so the drawable is 0x0 on the first few attempts
    /// and the display link retries until it isn't.
    private func setupRendererIfNeeded() {
        rendererLock.lock()
        defer { rendererLock.unlock() }
        guard renderer == nil, let ml = metalLayer, let device = ml.device else { return }

        let dw = Int(ml.drawableSize.width)
        let dh = Int(ml.drawableSize.height)
        guard dw > 0, dh > 0 else { return }

        guard let r = Renderer(device: device,
                               drawableWidth:  dw,
                               drawableHeight: dh,
                               pixelFormat:    .bgra8Unorm) else {
            // Renderer already logged the specific failure. Back off so we don't
            // retry a hard failure (e.g. missing metallib) on every single frame.
            rendererFailed = true
            return
        }
        renderer     = r
        lastTemplate = nil
        saverLog.info("Renderer ready at \(dw)x\(dh)")
    }

    private func resizeMetalLayer() {
        guard let ml = metalLayer, let layer else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        let pw = max(Int(layer.bounds.width  * scale), 1)
        let ph = max(Int(layer.bounds.height * scale), 1)
        // Implicit CALayer animations would lag the drawable behind the view.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ml.frame         = layer.bounds
        ml.contentsScale = scale
        ml.drawableSize  = CGSize(width: pw, height: ph)
        CATransaction.commit()
    }

    // -----------------------------------------------------------------------
    // MARK: - CVDisplayLink
    // -----------------------------------------------------------------------

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        CVDisplayLinkCreateWithActiveCGDisplays(&displayLink)
        guard let dl = displayLink else { return }

        CVDisplayLinkSetOutputCallback(dl, { _, _, _, _, _, ctx -> CVReturn in
            let saver = Unmanaged<ReactionDiffusionSaver>.fromOpaque(ctx!).takeUnretainedValue()
            saver.renderFrame()
            return kCVReturnSuccess
        }, Unmanaged.passUnretained(self).toOpaque())

        CVDisplayLinkStart(dl)
    }

    private func stopDisplayLink() {
        if let dl = displayLink {
            CVDisplayLinkStop(dl)
            displayLink = nil
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Per-frame render (called from CVDisplayLink background thread)
    // -----------------------------------------------------------------------

    private func renderFrame() {
        // All Metal work must happen here (background thread is fine for Metal,
        // but CAMetalLayer.nextDrawable() must be called without holding the
        // main thread lock — which it isn't since we're on the DL thread).
        guard let ml = metalLayer else { return }

        // The view is frequently not laid out yet when startAnimation() runs, so
        // the renderer may still be pending. Keep retrying until the layer has a
        // real drawable size (or the renderer has hard-failed).
        if renderer == nil {
            guard !rendererFailed else { return }
            setupRendererIfNeeded()
        }
        guard let renderer else { return }

        // Rebuild renderer if drawable size changed (e.g. window resize)
        let curSize = ml.drawableSize
        let curW = Int(curSize.width), curH = Int(curSize.height)
        if curW > 0, curH > 0,
           curW != renderer.drawableWidth || curH != renderer.drawableHeight,
           let device = ml.device {
            rendererLock.lock()
            self.renderer = Renderer(device: device,
                                     drawableWidth:  curW,
                                     drawableHeight: curH,
                                     pixelFormat: .bgra8Unorm)
            rendererLock.unlock()
            self.lastClockText   = ""
            self.lastClockUpdate = .distantPast
            self.lastTemplate    = nil
            return
        }

        let prefs = PreferencesManager.shared
        // The Options sheet may be running in another process; pick up its writes.
        prefs.reloadIfStale()
        let template = prefs.selectedTemplate

        // Template change → re-init simulation
        if template != lastTemplate {
            renderer.initializeSimulation()
            lastClockText   = ""
            lastClockUpdate = .distantPast
            lastTemplate    = template
        }

        // Clock mask update (digital template, every 60 s)
        if template == .digitalClock, prefs.clockVisible {
            let now  = Date()
            if now.timeIntervalSince(lastClockUpdate) >= 60 {
                let cal  = Calendar.current
                let h    = cal.component(.hour,   from: now)
                let m    = cal.component(.minute, from: now)
                let text = String(format: "%02d:%02d", h, m)
                if text != lastClockText {
                    let size     = ml.drawableSize
                    let fontSize = size.height * 0.12
                    let font     = prefs.loadFontForClock(size: fontSize)
                    renderer.updateClockMask(text:        text,
                                             fontName:    font.fontName,
                                             fontSize:    fontSize,
                                             displaySize: size,
                                             fontColor:   prefs.fontColor)
                    lastClockText = text
                }
                lastClockUpdate = now
            }
        }

        guard let drawable = ml.nextDrawable() else { return }
        renderer.renderFrame(drawable:        drawable,
                             displayUniforms: prefs.makeDisplayUniforms())
    }

    // -----------------------------------------------------------------------
    // MARK: - animateOneFrame (unused — CVDisplayLink drives rendering)
    // -----------------------------------------------------------------------

    override func animateOneFrame() {
        // intentionally empty; CVDisplayLink owns the frame loop
    }

    // -----------------------------------------------------------------------
    // MARK: - Configuration sheet
    // -----------------------------------------------------------------------

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        if configSheetCtrl == nil { configSheetCtrl = ConfigSheetController() }
        return configSheetCtrl?.window
    }
}
