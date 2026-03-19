import Metal
import QuartzCore
import CoreGraphics
import CoreText
import AppKit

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

    let device: MTLDevice
    let commandQueue: MTLCommandQueue

    private var computePipeline:       MTLComputePipelineState!
    private var analogComputePipeline: MTLComputePipelineState!
    private var renderPipeline:        MTLRenderPipelineState!

    // Ping-pong simulation textures (.rgba32Float)
    private var textures: [MTLTexture] = []
    // Clock-text wall mask (.r8Unorm)
    private(set) var maskTexture: MTLTexture!

    private var pingIndex: Int = 0

    let simWidth:  Int
    let simHeight: Int

    private var lastFrameTime: CFTimeInterval = 0

    // -----------------------------------------------------------------------
    init(device: MTLDevice, drawableWidth: Int, drawableHeight: Int, pixelFormat: MTLPixelFormat) {
        self.device       = device
        self.commandQueue = device.makeCommandQueue()!

        // Half-resolution simulation (matches reference canvas/2)
        simWidth  = max(drawableWidth  / 2, 1)
        simHeight = max(drawableHeight / 2, 1)

        buildPipelines(pixelFormat: pixelFormat)
        buildTextures()
        initializeSimulation()
    }

    // -----------------------------------------------------------------------
    // MARK: - Setup
    // -----------------------------------------------------------------------

    private func buildPipelines(pixelFormat: MTLPixelFormat) {
        guard let lib = device.makeDefaultLibrary() else {
            fatalError("ReactionDiffusionSaver: could not load default Metal library")
        }

        // Compute — digital (mask-based) and analog (clock-parameter-based)
        let computeFn = lib.makeFunction(name: "gsKernel")!
        computePipeline = try! device.makeComputePipelineState(function: computeFn)

        let analogFn = lib.makeFunction(name: "gsAnalogKernel")!
        analogComputePipeline = try! device.makeComputePipelineState(function: analogFn)

        // Render
        let vertFn = lib.makeFunction(name: "vertexShader")!
        let fragFn = lib.makeFunction(name: "fragmentShader")!
        let rpd = MTLRenderPipelineDescriptor()
        rpd.vertexFunction   = vertFn
        rpd.fragmentFunction = fragFn
        rpd.colorAttachments[0].pixelFormat = pixelFormat
        renderPipeline = try! device.makeRenderPipelineState(descriptor: rpd)
    }

    private func makeSimTexture() -> MTLTexture {
        let td = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float,
            width:  simWidth,
            height: simHeight,
            mipmapped: false)
        td.usage = [.shaderRead, .shaderWrite]
        td.storageMode = .private
        return device.makeTexture(descriptor: td)!
    }

    private func buildTextures() {
        textures = [makeSimTexture(), makeSimTexture()]

        let md = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm,
            width:  simWidth,
            height: simHeight,
            mipmapped: false)
        md.usage = [.shaderRead, .shaderWrite]
        md.storageMode = .managed
        maskTexture = device.makeTexture(descriptor: md)!

        // Mask starts all-zero (no walls)
        let zeroes = [UInt8](repeating: 0, count: simWidth * simHeight)
        zeroes.withUnsafeBytes { ptr in
            maskTexture.replace(
                region: MTLRegionMake2D(0, 0, simWidth, simHeight),
                mipmapLevel: 0,
                withBytes: ptr.baseAddress!,
                bytesPerRow: simWidth)
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Simulation initialisation
    // -----------------------------------------------------------------------

    func initializeSimulation() {
        let count  = simWidth * simHeight
        var pixels = [Float](repeating: 0, count: count * 4)

        // All pixels: u=1, v=0
        for i in 0..<count {
            pixels[i * 4 + 0] = 1.0
            pixels[i * 4 + 1] = 0.0
            pixels[i * 4 + 2] = 0.0
            pixels[i * 4 + 3] = 1.0
        }

        // Seed a small centred cluster with v=0.9
        let cx = simWidth  / 2
        let cy = simHeight / 2
        let radius = 6
        for dy in -radius...radius {
            for dx in -radius...radius {
                let x = cx + dx; let y = cy + dy
                guard x >= 0, x < simWidth, y >= 0, y < simHeight else { continue }
                pixels[(y * simWidth + x) * 4 + 1] = 0.9
            }
        }

        let region      = MTLRegionMake2D(0, 0, simWidth, simHeight)
        let bytesPerRow = simWidth * 4 * MemoryLayout<Float>.size

        // We need CPU-accessible staging textures to upload, then blit to private
        let stagingDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float,
            width:  simWidth,
            height: simHeight,
            mipmapped: false)
        stagingDescriptor.storageMode = .managed

        for tex in textures {
            let staging = device.makeTexture(descriptor: stagingDescriptor)!
            pixels.withUnsafeBytes { ptr in
                staging.replace(region: region, mipmapLevel: 0,
                                withBytes: ptr.baseAddress!, bytesPerRow: bytesPerRow)
            }
            // Blit managed → private
            let cb = commandQueue.makeCommandBuffer()!
            let blit = cb.makeBlitCommandEncoder()!
            blit.copy(from: staging, sourceSlice: 0, sourceLevel: 0,
                      sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                      sourceSize: MTLSize(width: simWidth, height: simHeight, depth: 1),
                      to: tex, destinationSlice: 0, destinationLevel: 0,
                      destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
        }

        pingIndex = 0
    }

    // -----------------------------------------------------------------------
    // MARK: - Analog clock angle computation
    // -----------------------------------------------------------------------

    static func clockAngles() -> (hours: Float, minutes: Float, seconds: Float) {
        let d   = Date()
        let cal = Calendar.current
        let h   = Float(cal.component(.hour,        from: d)) // 0-23
        let m   = Float(cal.component(.minute,       from: d)) // 0-59
        let s   = Float(cal.component(.second,       from: d)) // 0-59
        let ns  = Float(cal.component(.nanosecond,   from: d)) / 1_000_000_000.0

        let pi     = Float.pi
        let halfPi = pi * 0.5

        // Continuous (smooth) angles — same formula as gist
        let sec = -(s + ns) / 60.0 * 2.0 * pi + halfPi
        let min = -(m / 60.0 + s / 3600.0) * 2.0 * pi + halfPi
        let hr  = -((h.truncatingRemainder(dividingBy: 12)) / 12.0
                     + m / 720.0) * 2.0 * pi + halfPi

        return (hours: hr, minutes: min, seconds: sec)
    }

    // -----------------------------------------------------------------------
    // MARK: - Clock-text wall mask
    // -----------------------------------------------------------------------

    /// Rasterises `text` at `displaySize`, maps to sim resolution, uploads to maskTexture.
    /// Also resets wall pixels in both ping-pong textures to the background state (u=1, v=0).
    func updateClockMask(text: String, fontName: String, fontSize: CGFloat,
                         displaySize: CGSize, fontColor: NSColor) {
        // --- Rasterise text at full display size into a grayscale context ----
        let dW = Int(displaySize.width)
        let dH = Int(displaySize.height)
        guard dW > 0, dH > 0 else { return }

        guard let ctx = CGContext(
            data: nil,
            width: dW, height: dH,
            bitsPerComponent: 8,
            bytesPerRow: dW,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }

        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: dW, height: dH))

        // Build attributed string
        let font = NSFont(name: fontName, size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line    = CTLineCreateWithAttributedString(attrStr)
        let bounds  = CTLineGetBoundsWithOptions(line, [.useOpticalBounds])

        let tx = (CGFloat(dW) - bounds.width)  / 2.0 - bounds.origin.x
        let ty = (CGFloat(dH) - bounds.height) / 2.0 - bounds.origin.y
        ctx.textPosition = CGPoint(x: tx, y: ty)
        CTLineDraw(line, ctx)

        // --- Downscale rasterised pixels to sim resolution -------------------
        guard let displayBytes = ctx.data else { return }
        let displayPixels = displayBytes.assumingMemoryBound(to: UInt8.self)

        var maskBytes = [UInt8](repeating: 0, count: simWidth * simHeight)
        // Also build RGBA float arrays for wall patches in ping-pong textures
        var wallPatch = [Float](repeating: 0, count: simWidth * simHeight * 4)

        for sy in 0..<simHeight {
            for sx in 0..<simWidth {
                // Map sim pixel → display pixel (nearest)
                let dx = sx * dW / simWidth
                let dy = sy * dH / simHeight
                let val = displayPixels[dy * dW + dx]
                let isWall: UInt8 = val > 127 ? 1 : 0
                maskBytes[sy * simWidth + sx] = isWall
                let idx = (sy * simWidth + sx) * 4
                wallPatch[idx + 0] = isWall == 1 ? 1.0 : 0.0  // placeholder; we patch below
                wallPatch[idx + 3] = 1.0
            }
        }

        // Upload mask
        maskBytes.withUnsafeBytes { ptr in
            maskTexture.replace(
                region: MTLRegionMake2D(0, 0, simWidth, simHeight),
                mipmapLevel: 0,
                withBytes: ptr.baseAddress!,
                bytesPerRow: simWidth)
        }

        // --- Patch wall pixels in sim textures to background state -----------
        // Read current sim pixel data, overwrite wall pixels, re-upload
        patchWallPixels(maskBytes: maskBytes)
    }

    private func patchWallPixels(maskBytes: [UInt8]) {
        // We need to read back the current state of each texture, set wall pixels
        // to (1,0,0,1), then re-upload. Use managed staging textures.
        let region      = MTLRegionMake2D(0, 0, simWidth, simHeight)
        let bytesPerRow = simWidth * 4 * MemoryLayout<Float>.size
        let count       = simWidth * simHeight * 4

        let stagingDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float,
            width:  simWidth,
            height: simHeight,
            mipmapped: false)
        stagingDesc.storageMode = .managed

        for tex in textures {
            // Blit private → managed staging for readback
            let readStaging = device.makeTexture(descriptor: stagingDesc)!
            var cb = commandQueue.makeCommandBuffer()!
            var blit = cb.makeBlitCommandEncoder()!
            blit.copy(from: tex, sourceSlice: 0, sourceLevel: 0,
                      sourceOrigin: MTLOrigin(x:0,y:0,z:0),
                      sourceSize: MTLSize(width: simWidth, height: simHeight, depth: 1),
                      to: readStaging, destinationSlice: 0, destinationLevel: 0,
                      destinationOrigin: MTLOrigin(x:0,y:0,z:0))
            blit.synchronize(resource: readStaging)
            blit.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()

            // Patch on CPU
            var pixels = [Float](repeating: 0, count: count)
            pixels.withUnsafeMutableBytes { ptr in
                readStaging.getBytes(ptr.baseAddress!, bytesPerRow: bytesPerRow,
                                     from: region, mipmapLevel: 0)
            }
            for i in 0..<(simWidth * simHeight) {
                if maskBytes[i] > 0 {
                    pixels[i*4+0] = 1.0
                    pixels[i*4+1] = 0.0
                    pixels[i*4+2] = 0.0
                    pixels[i*4+3] = 1.0
                }
            }

            // Upload patched data
            let writeStaging = device.makeTexture(descriptor: stagingDesc)!
            pixels.withUnsafeBytes { ptr in
                writeStaging.replace(region: region, mipmapLevel: 0,
                                     withBytes: ptr.baseAddress!, bytesPerRow: bytesPerRow)
            }
            cb = commandQueue.makeCommandBuffer()!
            blit = cb.makeBlitCommandEncoder()!
            blit.copy(from: writeStaging, sourceSlice: 0, sourceLevel: 0,
                      sourceOrigin: MTLOrigin(x:0,y:0,z:0),
                      sourceSize: MTLSize(width: simWidth, height: simHeight, depth: 1),
                      to: tex, destinationSlice: 0, destinationLevel: 0,
                      destinationOrigin: MTLOrigin(x:0,y:0,z:0))
            blit.endEncoding()
            cb.commit()
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Frame rendering
    // -----------------------------------------------------------------------

    func renderFrame(drawable: CAMetalDrawable, brushUV: SIMD2<Float>,
                     displayUniforms: DisplayUniforms) {
        let now = CACurrentMediaTime()
        let elapsed = now - lastFrameTime
        let delta: Float
        if lastFrameTime == 0 {
            delta = 0.8
        } else {
            delta = min(max(Float(elapsed * 1000.0 / 10.0), 0.01), 0.8)
        }
        lastFrameTime = now

        guard let cb = commandQueue.makeCommandBuffer() else { return }

        let prefs    = PreferencesManager.shared
        let template = prefs.selectedTemplate

        let threadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let threadgroups    = MTLSize(
            width:  (simWidth  + 15) / 16,
            height: (simHeight + 15) / 16,
            depth:  1)

        if template == .analogClock {
            // --- Analog: 24 iterations, spatially-varying GS params ----------
            let angles = Self.clockAngles()
            var au = AnalogUniforms(
                screenWidth:  Float(simWidth),
                screenHeight: Float(simHeight),
                delta:        min(delta * 1.875, 1.5),   // scale to gist's t=1.5
                hoursAngle:   angles.hours,
                minutesAngle: angles.minutes,
                secondsAngle: angles.seconds,
                brush:        brushUV)

            for i in 0..<24 {
                let src = textures[pingIndex]
                let dst = textures[1 - pingIndex]
                if i > 0 { au.brush = SIMD2<Float>(-1, -1) }

                guard let enc = cb.makeComputeCommandEncoder() else { continue }
                enc.setComputePipelineState(analogComputePipeline)
                enc.setTexture(src, index: 0)
                enc.setTexture(dst, index: 1)
                enc.setBytes(&au, length: MemoryLayout<AnalogUniforms>.size, index: 0)
                enc.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
                enc.endEncoding()
                pingIndex = 1 - pingIndex
            }

        } else {
            // --- Digital: 8 iterations, mask-based walls ---------------------
            var gsUniforms = GsUniforms(
                screenWidth:  Float(simWidth),
                screenHeight: Float(simHeight),
                delta:        delta,
                feed:         prefs.feed,
                kill:         prefs.kill,
                brush:        brushUV)

            for i in 0..<8 {
                let src = textures[pingIndex]
                let dst = textures[1 - pingIndex]
                if i > 0 { gsUniforms.brush = SIMD2<Float>(-1, -1) }

                guard let enc = cb.makeComputeCommandEncoder() else { continue }
                enc.setComputePipelineState(computePipeline)
                enc.setTexture(src,         index: 0)
                enc.setTexture(dst,         index: 1)
                enc.setTexture(maskTexture, index: 2)
                enc.setBytes(&gsUniforms, length: MemoryLayout<GsUniforms>.size, index: 0)
                enc.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
                enc.endEncoding()
                pingIndex = 1 - pingIndex
            }
        }

        // --- Display pass -----------------------------------------------------
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture     = drawable.texture
        rpd.colorAttachments[0].loadAction  = .clear
        rpd.colorAttachments[0].storeAction = .store
        rpd.colorAttachments[0].clearColor  = MTLClearColorMake(0, 0, 0, 1)

        guard let renderEncoder = cb.makeRenderCommandEncoder(descriptor: rpd) else { return }
        renderEncoder.setRenderPipelineState(renderPipeline)
        renderEncoder.setFragmentTexture(textures[pingIndex], index: 0)
        var du = displayUniforms
        renderEncoder.setFragmentBytes(&du, length: MemoryLayout<DisplayUniforms>.size, index: 0)

        let samplerDesc = MTLSamplerDescriptor()
        samplerDesc.minFilter    = .linear
        samplerDesc.magFilter    = .linear
        samplerDesc.sAddressMode = .clampToEdge
        samplerDesc.tAddressMode = .clampToEdge
        let sampler = device.makeSamplerState(descriptor: samplerDesc)!
        renderEncoder.setFragmentSamplerState(sampler, index: 0)

        renderEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        renderEncoder.endEncoding()

        cb.present(drawable)
        cb.commit()
    }
}
