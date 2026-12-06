import Metal
import os

/// Engine log: `log stream --predicate 'subsystem == "com.rosskeen.moyo"'`.
/// A screensaver has nowhere to show an error, so every failure is logged here.
let engineLog = Logger(subsystem: "com.rosskeen.moyo", category: "engine")

/// The Metal device, command queue, shaders and pipelines. Made once per
/// process and shared by every pattern view, so a Mac with several displays
/// still has one device and one queue.
final class MetalContext {
    /// nil when Metal cannot start; views then show a message instead.
    static let shared: MetalContext? = MetalContext(bundle: Bundle(for: MetalContext.self))

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    /// The bundle the shaders were loaded from: the code's own, never
    /// `Bundle.main`, which in a screensaver is the system's host process.
    let shaderBundle: Bundle
    let pixelFormat: MTLPixelFormat = .bgra8Unorm
    let sampler: any MTLSamplerState
    private let kernels: [String: any MTLComputePipelineState]
    private let displays: [String: any MTLRenderPipelineState]

    static let kernelNames = ["digitalKernel", "analogKernel", "tiledKernel", "cellularKernel", "wavesKernel"]
    static let fragmentNames = ["rampFragment", "invertedRampFragment", "wavesFragment"]

    /// Fails, and logs why, rather than trapping: a crash would take the
    /// screensaver host down with it.
    init?(bundle: Bundle) {
        guard let device = MTLCreateSystemDefaultDevice() else {
            engineLog.error("No Metal device")
            return nil
        }
        guard let queue = device.makeCommandQueue() else {
            engineLog.error("Could not create a Metal command queue")
            return nil
        }
        let library: any MTLLibrary
        do {
            library = try device.makeDefaultLibrary(bundle: bundle)
        } catch {
            engineLog.error("No shaders in \(bundle.bundlePath, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }

        var kernels: [String: any MTLComputePipelineState] = [:]
        for name in Self.kernelNames {
            guard let function = library.makeFunction(name: name),
                  let pipeline = try? device.makeComputePipelineState(function: function) else {
                engineLog.error("Could not build kernel \(name, privacy: .public)")
                return nil
            }
            kernels[name] = pipeline
        }

        var displays: [String: any MTLRenderPipelineState] = [:]
        for name in Self.fragmentNames {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "vertexShader")
            descriptor.fragmentFunction = library.makeFunction(name: name)
            descriptor.colorAttachments[0].pixelFormat = pixelFormat
            guard descriptor.vertexFunction != nil, descriptor.fragmentFunction != nil,
                  let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else {
                engineLog.error("Could not build display pass \(name, privacy: .public)")
                return nil
            }
            displays[name] = pipeline
        }

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else {
            engineLog.error("Could not create a sampler")
            return nil
        }

        self.device = device
        self.queue = queue
        self.shaderBundle = bundle
        self.sampler = sampler
        self.kernels = kernels
        self.displays = displays
    }

    func kernel(_ name: String) -> any MTLComputePipelineState { kernels[name]! }
    func display(_ name: String) -> any MTLRenderPipelineState { displays[name]! }
}
