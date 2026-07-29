import Metal
import QuartzCore
import CoreGraphics
import CoreText
import AppKit
import os.log

// ---------------------------------------------------------------------------
// Logging
//
// A screensaver runs inside legacyScreenSaver.appex, where there is nowhere to
// surface an error to the user — a failure just looks like "the screensaver
// doesn't work". Log to a dedicated subsystem instead so problems are visible:
//
//   log stream --predicate 'subsystem == "com.rosskeen.ReactionDiffusionSaver"'
// ---------------------------------------------------------------------------

let saverLog = Logger(subsystem: "com.rosskeen.ReactionDiffusionSaver", category: "saver")

// ---------------------------------------------------------------------------
// Uniform structs — must mirror Shaders.metal exactly
// ---------------------------------------------------------------------------

struct AnalogUniforms {
    var screenWidth:  Float
    var screenHeight: Float
    var delta:        Float
    var hoursAngle:   Float
    var minutesAngle: Float
    var secondsAngle: Float
    var brush:        SIMD2<Float>
}

struct GsUniforms {
    var screenWidth:  Float
    var screenHeight: Float
    var delta:        Float
    var feed:         Float  = 0.034
    var kill:         Float  = 0.056
    var brush:        SIMD2<Float> = SIMD2<Float>(-1, -1)
}

struct ThemeUniforms {
    var time:  Float
    var delta: Float
    var frame: Float
    var seed:  Float
}

struct WavesUniforms {
    var time:  Float
    var delta: Float
    var frame: Float
    var seed:  Float
    var step:  Int32
}

struct DisplayUniforms {
    var color1: SIMD4<Float>
    var color2: SIMD4<Float>
    var color3: SIMD4<Float>
    var color4: SIMD4<Float>
}

// ---------------------------------------------------------------------------
// Renderer
// ---------------------------------------------------------------------------

final class Renderer {

    let device:       MTLDevice
    let commandQueue: MTLCommandQueue

    // Compute pipelines
    private var digitalPipeline:   MTLComputePipelineState!
    private var analogPipeline:    MTLComputePipelineState!
    private var tiledPipeline:     MTLComputePipelineState!
    private var cellularPipeline:  MTLComputePipelineState!
    private var wavesPipeline:     MTLComputePipelineState!

    // Render pipelines
    private var standardRenderPipeline: MTLRenderPipelineState!
    private var wavesRenderPipeline:    MTLRenderPipelineState!
    private var invertedRenderPipeline: MTLRenderPipelineState!

    // Ping-pong textures for main simulation
    private var texA: [MTLTexture] = []   // pair for layer A / all single-layer themes
    private var texB: [MTLTexture] = []   // pair for Reaction Waves layer B

    // Clock-text wall mask (.r8Unorm)
    private(set) var maskTexture: MTLTexture!

    private var pingA: Int = 0
    private var pingB: Int = 0

    let drawableWidth:  Int
    let drawableHeight: Int
    let simWidth:       Int
    let simHeight:      Int

    private var lastFrameTime: CFTimeInterval = 0
    private var elapsedTime:   Float = 0
    private var frameCount:    Float = 0

    /// Regenerated on every initializeSimulation so each run starts from a
    /// different field. Drives both the CPU-side blob scatter below and the
    /// lattice the theme kernels write during their own init frames.
    private var runSeed: Float = 0

    // Cached sampler
    private var linearSampler: MTLSamplerState!

    // -----------------------------------------------------------------------
    /// Fails (returns nil) rather than trapping if any Metal resource cannot be
    /// created. Trapping here would take down legacyScreenSaver, which the user
    /// only ever sees as a screensaver that silently refuses to run.
    init?(device: MTLDevice, drawableWidth: Int, drawableHeight: Int, pixelFormat: MTLPixelFormat) {
        guard let queue = device.makeCommandQueue() else {
            saverLog.error("Could not create Metal command queue")
            return nil
        }
        self.device         = device
        self.commandQueue   = queue
        self.drawableWidth  = drawableWidth
        self.drawableHeight = drawableHeight
        // Run simulation at half resolution — cheaper and still beautiful
        self.simWidth  = max(drawableWidth  / 2, 1)
        self.simHeight = max(drawableHeight / 2, 1)

        guard buildPipelines(pixelFormat: pixelFormat),
              buildTextures(),
              buildSampler() else { return nil }
        initializeSimulation()
    }

    // -----------------------------------------------------------------------
    // MARK: - Setup
    // -----------------------------------------------------------------------

    private func buildPipelines(pixelFormat: MTLPixelFormat) -> Bool {
        // Load default.metallib from *this* bundle. The no-argument
        // makeDefaultLibrary() searches Bundle.main, which for a .saver is the
        // host process (legacyScreenSaver.appex) and never contains our shaders.
        let ownBundle = Bundle(for: Renderer.self)
        let lib = (try? device.makeDefaultLibrary(bundle: ownBundle)) ?? device.makeDefaultLibrary()
        guard let lib else {
            saverLog.error("No Metal library in \(ownBundle.bundlePath, privacy: .public)")
            return false
        }

        func compute(_ name: String) -> MTLComputePipelineState? {
            guard let fn = lib.makeFunction(name: name) else {
                saverLog.error("Missing compute function \(name, privacy: .public)")
                return nil
            }
            do { return try device.makeComputePipelineState(function: fn) }
            catch {
                saverLog.error("Compute pipeline \(name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        func render(_ vert: String, _ frag: String) -> MTLRenderPipelineState? {
            guard let vfn = lib.makeFunction(name: vert),
                  let ffn = lib.makeFunction(name: frag) else {
                saverLog.error("Missing render function \(vert, privacy: .public)/\(frag, privacy: .public)")
                return nil
            }
            let rpd = MTLRenderPipelineDescriptor()
            rpd.vertexFunction   = vfn
            rpd.fragmentFunction = ffn
            rpd.colorAttachments[0].pixelFormat = pixelFormat
            do { return try device.makeRenderPipelineState(descriptor: rpd) }
            catch {
                saverLog.error("Render pipeline \(frag, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }

        guard let digital  = compute("gsKernel"),
              let analog   = compute("gsAnalogKernel"),
              let tiled    = compute("gsTiledKernel"),
              let cellular = compute("gsCellularKernel"),
              let waves    = compute("gsWavesKernel"),
              let standardRender = render("vertexShader", "fragmentShader"),
              let invertedRender = render("vertexShader", "invertedFragmentShader"),
              let wavesRender    = render("vertexShader", "wavesFragmentShader") else { return false }

        digitalPipeline  = digital
        analogPipeline   = analog
        tiledPipeline    = tiled
        cellularPipeline = cellular
        wavesPipeline    = waves

        standardRenderPipeline = standardRender
        invertedRenderPipeline = invertedRender
        wavesRenderPipeline    = wavesRender
        return true
    }

    private func makeSimTex(storageMode: MTLStorageMode = .private) -> MTLTexture? {
        let td = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: simWidth, height: simHeight, mipmapped: false)
        td.usage       = [.shaderRead, .shaderWrite]
        td.storageMode = storageMode
        return device.makeTexture(descriptor: td)
    }

    private func buildTextures() -> Bool {
        guard let a0 = makeSimTex(), let a1 = makeSimTex(),
              let b0 = makeSimTex(), let b1 = makeSimTex() else {
            saverLog.error("Could not allocate \(self.simWidth)x\(self.simHeight) simulation textures")
            return false
        }
        texA = [a0, a1]
        texB = [b0, b1]

        let md = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm, width: simWidth, height: simHeight, mipmapped: false)
        md.usage       = [.shaderRead, .shaderWrite]
        md.storageMode = .managed
        guard let mask = device.makeTexture(descriptor: md) else {
            saverLog.error("Could not allocate clock mask texture")
            return false
        }
        maskTexture = mask
        let zeros = [UInt8](repeating: 0, count: simWidth * simHeight)
        zeros.withUnsafeBytes {
            maskTexture.replace(region: MTLRegionMake2D(0,0,simWidth,simHeight),
                                mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: simWidth)
        }
        return true
    }

    private func buildSampler() -> Bool {
        let sd = MTLSamplerDescriptor()
        sd.minFilter    = .linear
        sd.magFilter    = .linear
        sd.sAddressMode = .clampToEdge
        sd.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: sd) else {
            saverLog.error("Could not create linear sampler")
            return false
        }
        linearSampler = sampler
        return true
    }

    // -----------------------------------------------------------------------
    // MARK: - Simulation init
    // -----------------------------------------------------------------------

    func initializeSimulation(template: SaverTemplate = PreferencesManager.shared.selectedTemplate) {
        frameCount  = 0
        elapsedTime = 0
        lastFrameTime = 0
        pingA = 0; pingB = 0

        let count  = simWidth * simHeight
        var pixels = [Float](repeating: 0, count: count * 4)
        for i in 0..<count {
            pixels[i*4+0] = 1.0; pixels[i*4+3] = 1.0
        }

        func seed(cx: Int, cy: Int, r: Int) {
            for dy in -r...r { for dx in -r...r {
                let x = cx+dx; let y = cy+dy
                guard x>=0,x<simWidth,y>=0,y<simHeight else { continue }
                pixels[(y*simWidth+x)*4+1] = 0.9
            }}
        }

        var rng = SystemRandomNumberGenerator()
        runSeed = Float.random(in: 0..<997, using: &rng)

        let cx = simWidth/2, cy = simHeight/2
        if template == .analogClock {
            // The analog clock's hands and hub are a hard wall that is rewritten
            // every iteration (see gsAnalogKernel). A centre seed sits inside that
            // wall and is erased before it can grow, leaving V=0 everywhere — an
            // absorbing state the simulation never escapes. Seed a ring outside
            // the outermost hand instead (the seconds hand reaches 0.38 · minDim),
            // with a random phase and per-blob jitter so no two runs match.
            let minDim = Float(min(simWidth, simHeight))
            let phase  = Float.random(in: 0..<(2 * .pi), using: &rng)
            let count  = Int.random(in: 6...10, using: &rng)
            for i in 0..<count {
                let a = phase + Float(i) / Float(count) * 2.0 * .pi
                      + Float.random(in: -0.18...0.18, using: &rng)
                let radius = minDim * Float.random(in: 0.42...0.48, using: &rng)
                seed(cx: cx + Int(cos(a) * radius),
                     cy: cy + Int(sin(a) * radius),
                     r: Int.random(in: 5...8, using: &rng))
            }
        } else {
            // Scatter blobs rather than a single fixed centre cluster, so the
            // digital clock and any theme reaching this path differ per launch.
            for _ in 0..<Int.random(in: 5...9, using: &rng) {
                seed(cx: Int.random(in: 0..<simWidth,  using: &rng),
                     cy: Int.random(in: 0..<simHeight, using: &rng),
                     r: Int.random(in: 4...8, using: &rng))
            }
        }

        upload(pixels: pixels, to: texA)
        upload(pixels: pixels, to: texB)
    }

    private func upload(pixels: [Float], to pair: [MTLTexture]) {
        let region = MTLRegionMake2D(0,0,simWidth,simHeight)
        let bpr    = simWidth * 4 * MemoryLayout<Float>.size
        let sd     = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: simWidth, height: simHeight, mipmapped: false)
        sd.storageMode = .managed
        for tex in pair {
            guard let staging = device.makeTexture(descriptor: sd) else { return }
            pixels.withUnsafeBytes { staging.replace(region: region, mipmapLevel: 0,
                                                     withBytes: $0.baseAddress!, bytesPerRow: bpr) }
            guard let cb   = commandQueue.makeCommandBuffer(),
                  let blit = cb.makeBlitCommandEncoder() else { return }
            blit.copy(from: staging, sourceSlice:0, sourceLevel:0,
                      sourceOrigin: .init(x:0,y:0,z:0),
                      sourceSize: .init(width:simWidth,height:simHeight,depth:1),
                      to: tex, destinationSlice:0, destinationLevel:0,
                      destinationOrigin: .init(x:0,y:0,z:0))
            blit.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Clock angles
    // -----------------------------------------------------------------------

    static func clockAngles() -> (hours: Float, minutes: Float, seconds: Float) {
        let d = Date(); let cal = Calendar.current
        let h  = Float(cal.component(.hour,       from: d))
        let m  = Float(cal.component(.minute,     from: d))
        let s  = Float(cal.component(.second,     from: d))
        let ns = Float(cal.component(.nanosecond, from: d)) / 1_000_000_000.0
        let π  = Float.pi
        return (
            hours:   -((h.truncatingRemainder(dividingBy:12))/12.0 + m/720.0) * 2*π + π*0.5,
            minutes: -(m/60.0 + s/3600.0) * 2*π + π*0.5,
            seconds: -(s+ns)/60.0 * 2*π + π*0.5
        )
    }

    // -----------------------------------------------------------------------
    // MARK: - Clock mask
    // -----------------------------------------------------------------------

    func updateClockMask(text: String, fontName: String, fontSize: CGFloat,
                         displaySize: CGSize, fontColor: NSColor) {
        let dW = Int(displaySize.width); let dH = Int(displaySize.height)
        guard dW > 0, dH > 0 else { return }
        guard let ctx = CGContext(data: nil, width: dW, height: dH,
                                  bitsPerComponent: 8, bytesPerRow: dW,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
        ctx.setFillColor(gray: 0, alpha: 1); ctx.fill(CGRect(x:0,y:0,width:dW,height:dH))
        let font = NSFont(name: fontName, size: fontSize)
                   ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let line   = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white]))
        let bounds = CTLineGetBoundsWithOptions(line, [.useOpticalBounds])
        ctx.textPosition = CGPoint(x: (CGFloat(dW)-bounds.width)/2  - bounds.origin.x,
                                   y: (CGFloat(dH)-bounds.height)/2 - bounds.origin.y)
        CTLineDraw(line, ctx)
        guard let raw = ctx.data else { return }
        let ptr = raw.assumingMemoryBound(to: UInt8.self)
        var mask = [UInt8](repeating: 0, count: simWidth*simHeight)
        for sy in 0..<simHeight { for sx in 0..<simWidth {
            let dx = sx*dW/simWidth; let dy = sy*dH/simHeight
            // 255, not 1: maskTexture is .r8Unorm, so the shader sees the byte
            // normalised to [0,1]. A byte of 1 reads as 0.0039 and never passes
            // gsKernel's `> 0.5` wall test, so the digits were stamped into the
            // field once by patchWallPixels and then dissolved by the reaction.
            mask[sy*simWidth+sx] = ptr[dy*dW+dx] > 127 ? 255 : 0
        }}
        mask.withUnsafeBytes {
            maskTexture.replace(region: MTLRegionMake2D(0,0,simWidth,simHeight),
                                mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: simWidth)
        }
        patchWallPixels(mask: mask)
    }

    private func patchWallPixels(mask: [UInt8]) {
        let region = MTLRegionMake2D(0,0,simWidth,simHeight)
        let bpr    = simWidth * 4 * MemoryLayout<Float>.size
        let count  = simWidth * simHeight * 4
        let sd     = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width:simWidth, height:simHeight, mipmapped:false)
        sd.storageMode = .managed
        for tex in texA {
            guard let read = device.makeTexture(descriptor: sd),
                  var cb = commandQueue.makeCommandBuffer(),
                  var bl = cb.makeBlitCommandEncoder() else { return }
            bl.copy(from:tex,sourceSlice:0,sourceLevel:0,sourceOrigin:.init(x:0,y:0,z:0),
                    sourceSize:.init(width:simWidth,height:simHeight,depth:1),
                    to:read,destinationSlice:0,destinationLevel:0,destinationOrigin:.init(x:0,y:0,z:0))
            bl.synchronize(resource: read); bl.endEncoding(); cb.commit(); cb.waitUntilCompleted()
            var px = [Float](repeating:0, count:count)
            px.withUnsafeMutableBytes { read.getBytes($0.baseAddress!,bytesPerRow:bpr,from:region,mipmapLevel:0) }
            for i in 0..<(simWidth*simHeight) { if mask[i]>0 {
                px[i*4+0]=1; px[i*4+1]=0; px[i*4+2]=0; px[i*4+3]=1
            }}
            guard let write = device.makeTexture(descriptor: sd) else { return }
            px.withUnsafeBytes { write.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:bpr) }
            guard let cb2 = commandQueue.makeCommandBuffer(),
                  let bl2 = cb2.makeBlitCommandEncoder() else { return }
            cb = cb2; bl = bl2
            bl.copy(from:write,sourceSlice:0,sourceLevel:0,sourceOrigin:.init(x:0,y:0,z:0),
                    sourceSize:.init(width:simWidth,height:simHeight,depth:1),
                    to:tex,destinationSlice:0,destinationLevel:0,destinationOrigin:.init(x:0,y:0,z:0))
            bl.endEncoding(); cb.commit()
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Frame rendering
    // -----------------------------------------------------------------------

    func renderFrame(drawable: CAMetalDrawable, displayUniforms: DisplayUniforms) {
        let now = CACurrentMediaTime()
        let elapsed: Float
        if lastFrameTime == 0 { elapsed = 1.0/60.0 } else { elapsed = Float(now - lastFrameTime) }
        lastFrameTime = now
        elapsedTime  += elapsed
        frameCount   += 1

        // Clamp delta so the sim doesn't explode on tab-back / slow frames.
        // 0.8 is the cap pmneila's reference implementation uses
        // (https://pmneila.github.io/jsexp/grayscott/). Explicit Euler with a
        // Laplacian of centre weight -4 is stable while delta * d * 4 < 1, and
        // the largest diffusion rate here is 0.2097 → 0.67. The previous cap of
        // 1.5 exceeded that for the analog kernel, which diverged to NaN.
        let delta = min(elapsed * 60.0 * 0.8, 0.8)

        guard let cb = commandQueue.makeCommandBuffer() else { return }

        let prefs    = PreferencesManager.shared
        let template = prefs.selectedTemplate
        let tg16     = MTLSize(width:16, height:16, depth:1)
        let groups   = MTLSize(width:(simWidth+15)/16, height:(simHeight+15)/16, depth:1)

        switch template {

        case .digitalClock:
            var u = GsUniforms(screenWidth:Float(simWidth), screenHeight:Float(simHeight),
                               delta:Float(delta), feed:prefs.feed, kill:prefs.kill,
                               brush: SIMD2(-1,-1))
            // 4 iterations per frame rather than 8: the pattern evolves at about
            // half the rate, which reads as a calmer background behind the clock.
            for _ in 0..<4 {
                encode(cb:cb, pipeline:digitalPipeline,
                       src:texA[pingA], dst:texA[1-pingA], mask:maskTexture, uniforms:&u)
                pingA = 1 - pingA
                u.brush = SIMD2(-1,-1)  // only first iter uses brush (none for screensaver)
            }

        case .analogClock:
            let ang = Self.clockAngles()
            var u = AnalogUniforms(screenWidth:Float(simWidth), screenHeight:Float(simHeight),
                                   delta:Float(delta),
                                   hoursAngle:ang.hours, minutesAngle:ang.minutes,
                                   secondsAngle:ang.seconds, brush:SIMD2(-1,-1))
            for _ in 0..<24 {
                let src = texA[pingA]; let dst = texA[1-pingA]
                guard let enc = cb.makeComputeCommandEncoder() else { break }
                enc.setComputePipelineState(analogPipeline)
                enc.setTexture(src, index:0); enc.setTexture(dst, index:1)
                enc.setBytes(&u, length:MemoryLayout<AnalogUniforms>.size, index:0)
                enc.dispatchThreadgroups(groups, threadsPerThreadgroup:tg16)
                enc.endEncoding()
                pingA = 1 - pingA
            }

        case .tiledRD:
            var u = ThemeUniforms(time:elapsedTime, delta:Float(delta), frame:frameCount, seed:runSeed)
            for _ in 0..<11 {
                encodeTheme(cb:cb, pipeline:tiledPipeline,
                            src:texA[pingA], dst:texA[1-pingA], uniforms:&u, groups:groups, tg:tg16)
                pingA = 1 - pingA
            }

        case .cellularMembrane:
            var u = ThemeUniforms(time:elapsedTime, delta:Float(delta), frame:frameCount, seed:runSeed)
            for _ in 0..<11 {
                encodeTheme(cb:cb, pipeline:cellularPipeline,
                            src:texA[pingA], dst:texA[1-pingA], uniforms:&u, groups:groups, tg:tg16)
                pingA = 1 - pingA
            }

        case .reactionWaves:
            // Layer A: 8 iters
            var uA = WavesUniforms(time:elapsedTime, delta:Float(delta), frame:frameCount, seed:runSeed, step:1)
            for _ in 0..<8 {
                encodeWaves(cb:cb, src:texA[pingA], dst:texA[1-pingA],
                            other:texB[pingB], uniforms:&uA, groups:groups, tg:tg16)
                pingA = 1 - pingA
            }
            // Layer B: 8 iters, reads finalized layer A
            var uB = WavesUniforms(time:elapsedTime, delta:Float(delta), frame:frameCount, seed:runSeed, step:2)
            for _ in 0..<8 {
                encodeWaves(cb:cb, src:texB[pingB], dst:texB[1-pingB],
                            other:texA[pingA], uniforms:&uB, groups:groups, tg:tg16)
                pingB = 1 - pingB
            }
        }

        // Display pass
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture     = drawable.texture
        rpd.colorAttachments[0].loadAction  = .clear
        rpd.colorAttachments[0].storeAction = .store
        rpd.colorAttachments[0].clearColor  = MTLClearColorMake(0,0,0,1)

        guard let renc = cb.makeRenderCommandEncoder(descriptor: rpd) else { return }

        if template == .reactionWaves {
            renc.setRenderPipelineState(wavesRenderPipeline)
            renc.setFragmentTexture(texA[pingA], index:0)
            renc.setFragmentTexture(texB[pingB], index:1)
        } else {
            // Tiled Waves and Cellular Membrane read inverted: reaction
            // structures take the bright end of the ramp, background the dark end.
            let reversed = (template == .tiledRD || template == .cellularMembrane)
            renc.setRenderPipelineState(reversed ? invertedRenderPipeline
                                                 : standardRenderPipeline)
            renc.setFragmentTexture(texA[pingA], index:0)
        }
        // Tiled Waves reads inverted: the reaction structures take the bright end
        // of the ramp and the background the dark end, rather than the reverse.
        // Reversing the colours while leaving the thresholds ascending does that
        // without touching the shader or the user's saved palette.
        var du = displayUniforms
        renc.setFragmentBytes(&du, length:MemoryLayout<DisplayUniforms>.size, index:0)
        renc.setFragmentSamplerState(linearSampler, index:0)
        renc.drawPrimitives(type:.triangle, vertexStart:0, vertexCount:3)
        renc.endEncoding()

        cb.present(drawable)
        cb.commit()
    }

    // -----------------------------------------------------------------------
    // MARK: - Encode helpers
    // -----------------------------------------------------------------------

    private func encode<U>(cb: MTLCommandBuffer,
                           pipeline: MTLComputePipelineState,
                           src: MTLTexture, dst: MTLTexture,
                           mask: MTLTexture? = nil,
                           uniforms: inout U,
                           groups: MTLSize? = nil, tg: MTLSize? = nil) {
        let g  = groups ?? MTLSize(width:(simWidth+15)/16, height:(simHeight+15)/16, depth:1)
        let t  = tg     ?? MTLSize(width:16, height:16, depth:1)
        guard let enc = cb.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(pipeline)
        enc.setTexture(src, index:0); enc.setTexture(dst, index:1)
        if let m = mask { enc.setTexture(m, index:2) }
        enc.setBytes(&uniforms, length:MemoryLayout<U>.size, index:0)
        enc.dispatchThreadgroups(g, threadsPerThreadgroup:t)
        enc.endEncoding()
    }

    private func encodeTheme(cb: MTLCommandBuffer, pipeline: MTLComputePipelineState,
                              src: MTLTexture, dst: MTLTexture,
                              uniforms: inout ThemeUniforms,
                              groups: MTLSize, tg: MTLSize) {
        guard let enc = cb.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(pipeline)
        enc.setTexture(src, index:0); enc.setTexture(dst, index:1)
        enc.setBytes(&uniforms, length:MemoryLayout<ThemeUniforms>.size, index:0)
        enc.dispatchThreadgroups(groups, threadsPerThreadgroup:tg)
        enc.endEncoding()
    }

    private func encodeWaves(cb: MTLCommandBuffer,
                              src: MTLTexture, dst: MTLTexture, other: MTLTexture,
                              uniforms: inout WavesUniforms,
                              groups: MTLSize, tg: MTLSize) {
        guard let enc = cb.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(wavesPipeline)
        enc.setTexture(src,   index:0); enc.setTexture(dst,   index:1)
        enc.setTexture(other, index:2)
        enc.setBytes(&uniforms, length:MemoryLayout<WavesUniforms>.size, index:0)
        enc.dispatchThreadgroups(groups, threadsPerThreadgroup:tg)
        enc.endEncoding()
    }
}

// Convenience for digital pipeline with mask
private extension Renderer {
    func encode(cb: MTLCommandBuffer, pipeline: MTLComputePipelineState,
                src: MTLTexture, dst: MTLTexture, mask: MTLTexture,
                uniforms: inout GsUniforms) {
        let groups = MTLSize(width:(simWidth+15)/16, height:(simHeight+15)/16, depth:1)
        let tg     = MTLSize(width:16, height:16, depth:1)
        guard let enc = cb.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(pipeline)
        enc.setTexture(src,  index:0); enc.setTexture(dst,  index:1)
        enc.setTexture(mask, index:2)
        enc.setBytes(&uniforms, length:MemoryLayout<GsUniforms>.size, index:0)
        enc.dispatchThreadgroups(groups, threadsPerThreadgroup:tg)
        enc.endEncoding()
    }
}
