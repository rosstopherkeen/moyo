import Foundation
import Metal
import MoyoKit

/// Mirrors `StepUniforms` in Shaders.metal: sixteen floats.
struct StepUniforms {
    var delta: Float = 0
    var time: Float = 0
    var feed: Float = 0
    var kill: Float = 0
    var feed2: Float = 0
    var kill2: Float = 0
    var driftFeed: Float = 0
    var driftKill: Float = 0
    var hourAngle: Float = 0
    var minuteAngle: Float = 0
    var secondAngle: Float = 0
    var diffusionU: Float = Chemistry.diffusionU
    var diffusionV: Float = Chemistry.diffusionV
    var layer: Float = 0
    var showClock: Float = 1
    var pad1: Float = 0
}

/// Mirrors `RampUniforms` in Shaders.metal: four stops, rgb plus threshold.
struct RampUniforms {
    var stops: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var gain: SIMD4<Float>   // x: the inverted ramp's V scale; yzw padding

    init(_ ramp: ColorRamp) {
        let s = ramp.stops.map { SIMD4($0.red, $0.green, $0.blue, $0.threshold) }
        stops = (s[0], s[1], s[2], s[3])
        gain = SIMD4(ramp.stops[3].threshold / Recipe.invertedPeak, 0, 0, 0)
    }
}

/// One running pattern: the field textures at simulation size, the steps that
/// advance it, and the pass that draws it. A view owns one; the Metal device,
/// queue and pipelines come from the shared `MetalContext`.
final class PatternEngine {
    let context: MetalContext
    /// Simulation size: half the drawable in each direction.
    let width: Int
    let height: Int
    private(set) var template: PatternTemplate
    var ramp: ColorRamp = .classic

    /// Ping-pong texture pairs, one pair per layer. Layer 1 (Reaction Waves'
    /// layer B) is made the first time a template needs it.
    private var layers: [[any MTLTexture]]
    /// Which texture of each pair holds the latest state.
    private var current = [0, 0]
    private let mask: any MTLTexture
    /// Steps run since the last start.
    private(set) var stepCount = 0
    /// Seconds of pattern time since the last start.
    private(set) var time: Double = 0
    /// How many times the field was started (each start reseeds).
    private(set) var starts = 0
    /// The last command buffer sent to the GPU. CPU writes to the textures
    /// wait for it, so a frame never mixes old and new data.
    private var inFlight: (any MTLCommandBuffer)?

    /// A new engine at another size that carries on with `old`'s pattern,
    /// stretched to fit: a resize or a move to full screen shows no black
    /// frame and no restart.
    convenience init?(resizing old: PatternEngine, width: Int, height: Int) {
        self.init(context: old.context, width: width, height: height, template: old.template, seeded: false)
        for layer in old.layers.indices {
            load(old.readField(layer: layer).resampled(width: self.width, height: self.height), layer: layer)
        }
        ramp = old.ramp
        showClock = old.showClock
        time = old.time
        stepCount = old.stepCount
        starts = old.starts
    }

    init?(context: MetalContext, width: Int, height: Int, template: PatternTemplate, seeded: Bool = true) {
        self.context = context
        self.width = max(width, 1)
        self.height = max(height, 1)
        self.template = template
        guard let a = Self.makeTexture(context, .rg32Float, self.width, self.height),
              let b = Self.makeTexture(context, .rg32Float, self.width, self.height),
              let m = Self.makeTexture(context, .r8Unorm, self.width, self.height) else {
            engineLog.error("Could not allocate \(width)x\(height) field textures")
            return nil
        }
        layers = [[a, b]]
        mask = m
        if seeded { start(template) } else { clearMask() }
    }

    /// Restarts the field with `template` and a new random seed.
    func start(_ template: PatternTemplate) {
        var rng = SystemRandomNumberGenerator()
        start(template, using: &rng)
    }

    func start(_ template: PatternTemplate, using rng: inout some RandomNumberGenerator) {
        self.template = template
        let fields = InitialField.makeLayers(for: template, width: width, height: height, using: &rng)
        for (layer, field) in fields.enumerated() { load(field, layer: layer) }
        stepCount = 0
        time = 0
        clearMask()
        clockText = nil
        starts += 1
    }

    // MARK: - Clock walls

    /// The time the Digital Clock's walls show, nil when there are none.
    private(set) var clockText: String?
    private var nextClockChange = Date.distantPast

    /// Redraws the Digital Clock's walls when the minute has changed.
    /// Show Clock: false clears the Digital Clock's digits at once and removes
    /// the Analog Clock's hands from the next step.
    var showClock = true {
        didSet {
            guard showClock != oldValue else { return }
            clockText = nil
            if showClock { updateWalls() } else { clearMask() }
        }
    }

    func updateWalls(now: Date = Date()) {
        guard showClock, template == .digitalClock, clockText == nil || now >= nextClockChange else { return }
        let text = ClockFace.text(for: now)
        nextClockChange = ClockFace.nextChange(after: now)
        guard text != clockText else { return }
        clockText = text
        setMask(ClockFace.mask(text: text, width: width, height: height))
    }

    /// The wall mask as the GPU sees it (self-test).
    func readMask() -> [UInt8] {
        waitForGPU()
        var bytes = [UInt8](repeating: 0, count: width * height)
        bytes.withUnsafeMutableBytes {
            mask.getBytes($0.baseAddress!, bytesPerRow: width, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return bytes
    }

    /// Replaces a layer's field (both ping-pong textures) with `field`.
    func load(_ field: Field, layer: Int = 0) {
        waitForGPU()
        precondition(field.width == width && field.height == height)
        if layer >= layers.count {
            guard let a = Self.makeTexture(context, .rg32Float, width, height),
                  let b = Self.makeTexture(context, .rg32Float, width, height) else {
                engineLog.error("Could not allocate a second layer")
                return
            }
            layers.append([a, b])
        }
        field.cells.withUnsafeBytes { bytes in
            for texture in layers[layer] {
                texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                                withBytes: bytes.baseAddress!, bytesPerRow: width * MemoryLayout<SIMD2<Float>>.stride)
            }
        }
        current[layer] = 0
    }

    /// A layer's field as it stands after the last completed command buffer.
    func readField(layer: Int = 0) -> Field {
        waitForGPU()
        var field = Field(width: width, height: height)
        field.cells.withUnsafeMutableBytes { bytes in
            layers[layer][current[layer]].getBytes(bytes.baseAddress!, bytesPerRow: width * MemoryLayout<SIMD2<Float>>.stride,
                                                   from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return field
    }

    // MARK: - Steps

    /// Encodes one frame's worth of steps (`recipe.stepsPerFrame`).
    func encodeFrame(_ commandBuffer: any MTLCommandBuffer, elapsed: Double) {
        let delta = Chemistry.delta(elapsed: elapsed)
        time += elapsed
        updateWalls()
        encodeSteps(commandBuffer, count: template.recipe.stepsPerFrame, delta: delta)
    }

    func encodeSteps(_ commandBuffer: any MTLCommandBuffer, count: Int, delta: Float) {
        let recipe = template.recipe
        var uniforms = StepUniforms(delta: delta, time: Float(time), feed: recipe.feed, kill: recipe.kill,
                                    feed2: recipe.feed2, kill2: recipe.kill2,
                                    driftFeed: recipe.driftFeed, driftKill: recipe.driftKill)
        uniforms.showClock = showClock ? 1 : 0
        if template == .analogClock {
            let hands = ClockFace.handAngles(for: Date())
            (uniforms.hourAngle, uniforms.minuteAngle, uniforms.secondAngle) = (hands.hour, hands.minute, hands.second)
        }
        guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(context.kernel(kernelName))
        if template == .reactionWaves {
            // Layer A first, then layer B steered by A's finished state.
            uniforms.layer = 0
            encodeLayer(encoder, layer: 0, count: count, uniforms: &uniforms, other: layers[1][current[1]])
            uniforms.layer = 1
            (uniforms.feed, uniforms.kill) = ReactionWaves.chaos
            (uniforms.feed2, uniforms.kill2) = ReactionWaves.waves
            encodeLayer(encoder, layer: 1, count: count, uniforms: &uniforms, other: layers[0][current[0]])
        } else {
            encodeLayer(encoder, layer: 0, count: count, uniforms: &uniforms, other: mask)
        }
        encoder.endEncoding()
        stepCount += count
    }

    /// Steps one layer `count` times. `other` is bound at index 2: the wall
    /// mask, or for Reaction Waves the other layer.
    private func encodeLayer(_ encoder: any MTLComputeCommandEncoder, layer: Int, count: Int,
                             uniforms: inout StepUniforms, other: any MTLTexture) {
        encoder.setBytes(&uniforms, length: MemoryLayout<StepUniforms>.stride, index: 0)
        encoder.setTexture(other, index: 2)
        let threads = MTLSize(width: width, height: height, depth: 1)
        let group = MTLSize(width: 16, height: 16, depth: 1)
        for _ in 0..<count {
            encoder.setTexture(layers[layer][current[layer]], index: 0)
            encoder.setTexture(layers[layer][1 - current[layer]], index: 1)
            encoder.dispatchThreads(threads, threadsPerThreadgroup: group)
            current[layer] = 1 - current[layer]
        }
    }

    /// The compute kernel in Shaders.metal that steps this template.
    private var kernelName: String {
        switch template {
        case .analogClock: "analogKernel"
        case .tiledWaves: "tiledKernel"
        case .cellularMembrane: "cellularKernel"
        case .reactionWaves: "wavesKernel"
        case .digitalClock: "digitalKernel"
        }
    }

    /// Runs `count` steps now and waits for them (self-test and tests only).
    func runSteps(_ count: Int, delta: Float = Chemistry.maxDelta) {
        guard let commandBuffer = context.queue.makeCommandBuffer() else { return }
        var left = count
        while left > 0 {
            let batch = min(left, 64)
            encodeSteps(commandBuffer, count: batch, delta: delta)
            // Pattern time moves on as it would at 60 frames a second.
            time += Double(batch) / Double(template.recipe.stepsPerFrame * 60)
            left -= batch
        }
        commit(commandBuffer)
        waitForGPU()
    }

    // MARK: - Display

    /// Draws the field through the colour ramp into `target`.
    func encodeDisplay(_ commandBuffer: any MTLCommandBuffer, into target: any MTLTexture) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = RampUniforms(ramp)
        if template == .reactionWaves {
            encoder.setRenderPipelineState(context.display("wavesFragment"))
            encoder.setFragmentTexture(layers[1][current[1]], index: 0)
        } else {
            encoder.setRenderPipelineState(context.display(template.recipe.inverted ? "invertedRampFragment" : "rampFragment"))
            encoder.setFragmentTexture(layers[0][current[0]], index: 0)
        }
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RampUniforms>.stride, index: 0)
        encoder.setFragmentSamplerState(context.sampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // MARK: - GPU

    /// Sends a command buffer that uses this engine's textures.
    func commit(_ commandBuffer: any MTLCommandBuffer) {
        commandBuffer.commit()
        inFlight = commandBuffer
    }

    /// Blocks until the GPU has finished the last command buffer. Writes and
    /// read-backs call it; it returns at once when nothing is running.
    private func waitForGPU() {
        inFlight?.waitUntilCompleted()
        inFlight = nil
    }

    // MARK: - Textures

    private func clearMask() {
        setMask([UInt8](repeating: 0, count: width * height))
    }

    private func setMask(_ bytes: [UInt8]) {
        waitForGPU()
        bytes.withUnsafeBytes {
            mask.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                         withBytes: $0.baseAddress!, bytesPerRow: width)
        }
    }

    /// Shared storage: Apple Silicon has one memory for CPU and GPU, so
    /// uploads and read-backs need no staging copies.
    private static func makeTexture(_ context: MetalContext, _ format: MTLPixelFormat,
                                    _ width: Int, _ height: Int) -> (any MTLTexture)? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        return context.device.makeTexture(descriptor: descriptor)
    }
}
