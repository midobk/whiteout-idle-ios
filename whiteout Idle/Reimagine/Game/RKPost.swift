//
//  RKPost.swift
//  whiteout Idle
//
//  Metal post-process chain for the RealityKit camp (see PostShader.swift). The
//  view hands us the rendered colour and depth; we write fog, depth of field /
//  tilt-shift, bloom and the grade into its target texture.
//

import Metal
import RealityKit

/// Mirrors `PostParams` in Post.metal (float4x4 + eight float4, 192 bytes).
struct PostParams {
    var projection = matrix_identity_float4x4
    var texel = SIMD4<Float>(0, 0, 0, 0)
    /// x focus distance, y far range, z max blur (px), w near range.
    var dof = SIMD4<Float>(30, 40, 12, 12)
    /// x band centre (uv y), y band half width, z falloff, w strength.
    var tilt = SIMD4<Float>(0.5, 0.2, 0.3, 0)
    /// x start, y end, z power, w amount on sky.
    var fog = SIMD4<Float>(50, 170, 1.4, 0)
    var fogColor = SIMD4<Float>(0.9, 0.93, 0.97, 1)
    /// x threshold, y knee, z strength.
    var bloom = SIMD4<Float>(1.0, 0.4, 0.6, 0)
    /// x exposure, y saturation, z contrast, w vignette.
    var grade = SIMD4<Float>(1, 1.08, 0.05, 0.25)
    /// x time, y encode sRGB, z debug view (1 depth, 2 CoC).
    var misc = SIMD4<Float>(0, 0, 0, 0)
}

final class PostFX {
    /// Compiler message when the shader source fails to build, for diagnostics.
    static var compileError: String?
    private let device: MTLDevice
    private var prefilter: MTLComputePipelineState?
    private var gather: MTLComputePipelineState?
    private var down: MTLComputePipelineState?
    private var up: MTLComputePipelineState?
    private var composite: MTLComputePipelineState?
    private var copy: MTLComputePipelineState?
    private var texA: MTLTexture?
    private var texB: MTLTexture?
    private var mips: [(down: MTLTexture, up: MTLTexture)] = []
    private var fullW = 0
    private var fullH = 0
    private let levels = 5

    var params = PostParams()
    var debugView: Float = 0
    var isReady: Bool { prefilter != nil && gather != nil && down != nil && up != nil && composite != nil }

    init(device: MTLDevice) {
        self.device = device
        // Compiled at runtime: see PostShader.swift.
        let lib: MTLLibrary
        do {
            lib = try device.makeLibrary(source: PostShader.source, options: nil)
        } catch {
            PostFX.compileError = "\(error)"
            return
        }
        func make(_ name: String) -> MTLComputePipelineState? {
            guard let f = lib.makeFunction(name: name) else { return nil }
            return try? device.makeComputePipelineState(function: f)
        }
        prefilter = make("post_prefilter")
        gather = make("post_gather")
        down = make("post_down")
        up = make("post_up")
        composite = make("post_composite")
        copy = make("post_copy")
    }

    private func makeTexture(_ w: Int, _ h: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                                                         width: max(1, w), height: max(1, h), mipmapped: false)
        d.usage = [.shaderRead, .shaderWrite]
        d.storageMode = .private
        return device.makeTexture(descriptor: d)
    }

    private func ensureTextures(w: Int, h: Int) {
        guard w != fullW || h != fullH || texA == nil || mips.count != levels else { return }
        fullW = w
        fullH = h
        texA = makeTexture(w, h)
        texB = makeTexture(w, h)
        mips = []
        var mw = w / 2, mh = h / 2
        for _ in 0..<levels {
            guard let d = makeTexture(mw, mh), let u = makeTexture(mw, mh) else { break }
            mips.append((d, u))
            mw = max(1, mw / 2)
            mh = max(1, mh / 2)
        }
    }

    private func dispatch(_ pso: MTLComputePipelineState, _ enc: MTLComputeCommandEncoder, _ w: Int, _ h: Int) {
        let tw = pso.threadExecutionWidth
        let th = max(1, pso.maxTotalThreadsPerThreadgroup / tw)
        enc.dispatchThreadgroups(MTLSize(width: (w + tw - 1) / tw, height: (h + th - 1) / th, depth: 1),
                                 threadsPerThreadgroup: MTLSize(width: tw, height: th, depth: 1))
    }

    func render(_ ctx: ARView.PostProcessContext) {
        let w = ctx.sourceColorTexture.width
        let h = ctx.sourceColorTexture.height
        guard w > 0, h > 0, let prefilter, let gather, let down, let up, let composite else {
            copyThrough(ctx)
            return
        }
        ensureTextures(w: w, h: h)
        guard let texA, let texB, !mips.isEmpty, let enc = ctx.commandBuffer.makeComputeCommandEncoder() else {
            copyThrough(ctx)
            return
        }

        var p = params
        p.projection = ctx.projection
        p.texel = SIMD4(1 / Float(w), 1 / Float(h), Float(w), Float(h))
        p.misc.x = Float(ctx.time.truncatingRemainder(dividingBy: 1000))
        p.misc.y = (ctx.targetColorTexture.pixelFormat == .bgra8Unorm
                    || ctx.targetColorTexture.pixelFormat == .rgba8Unorm) ? 1 : 0
        p.misc.z = debugView
        withUnsafeBytes(of: &p) { enc.setBytes($0.baseAddress!, length: $0.count, index: 0) }

        enc.setComputePipelineState(prefilter)
        enc.setTexture(ctx.sourceColorTexture, index: 0)
        enc.setTexture(ctx.sourceDepthTexture, index: 1)
        enc.setTexture(texA, index: 2)
        dispatch(prefilter, enc, w, h)

        enc.setComputePipelineState(gather)
        enc.setTexture(texA, index: 0)
        enc.setTexture(texB, index: 1)
        dispatch(gather, enc, w, h)

        var src = texB
        for i in 0..<mips.count {
            var first: Float = i == 0 ? 1 : 0
            enc.setComputePipelineState(down)
            enc.setTexture(src, index: 0)
            enc.setTexture(mips[i].down, index: 1)
            enc.setBytes(&first, length: MemoryLayout<Float>.size, index: 1)
            dispatch(down, enc, mips[i].down.width, mips[i].down.height)
            src = mips[i].down
        }
        var low = mips[mips.count - 1].down
        for i in stride(from: mips.count - 2, through: 0, by: -1) {
            enc.setComputePipelineState(up)
            enc.setTexture(low, index: 0)
            enc.setTexture(mips[i].down, index: 1)
            enc.setTexture(mips[i].up, index: 2)
            dispatch(up, enc, mips[i].up.width, mips[i].up.height)
            low = mips[i].up
        }

        enc.setComputePipelineState(composite)
        enc.setTexture(texB, index: 0)
        enc.setTexture(low, index: 1)
        enc.setTexture(ctx.targetColorTexture, index: 2)
        dispatch(composite, enc, w, h)
        enc.endEncoding()
    }

    /// Used only when the chain cannot run, so the view is never black.
    private func copyThrough(_ ctx: ARView.PostProcessContext) {
        guard let copy, let enc = ctx.commandBuffer.makeComputeCommandEncoder() else { return }
        enc.setComputePipelineState(copy)
        enc.setTexture(ctx.sourceColorTexture, index: 0)
        enc.setTexture(ctx.targetColorTexture, index: 1)
        dispatch(copy, enc, ctx.sourceColorTexture.width, ctx.sourceColorTexture.height)
        enc.endEncoding()
    }
}
