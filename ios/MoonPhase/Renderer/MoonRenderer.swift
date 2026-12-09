import Foundation
import Metal
import MetalKit
import QuartzCore
import simd
import CoreGraphics
import UIKit

struct MoonSceneState: Equatable {
    var lights: [SIMD3<Float>]
    var pair: Bool
    var dayIndex: Int
    var page: AppPage
    var reduceMotion: Bool
}

final class MoonRenderer: NSObject, MTKViewDelegate {
    static let moonRadius: Float = 1.16
    static let fieldOfView: Float = 40 * .pi / 180

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let sampleCount: Int
    private let pipelines: Pipelines
    private let colorTexture: MTLTexture
    private let bumpTexture: MTLTexture
    private let skyTexture: MTLTexture
    private let starSkyTexture: MTLTexture
    private let moonSampler: MTLSamplerState
    private let sphereVertexBuffer: MTLBuffer
    private let sphereIndexBuffer: MTLBuffer
    private let sphereIndexCount: Int
    private let starBuffer: MTLBuffer
    private let starCount: Int

    private struct Pipelines {
        var sky: MTLRenderPipelineState
        var stars: MTLRenderPipelineState
        var moon: MTLRenderPipelineState
    }

    private var latestState = MoonSceneState(
        lights: [SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 0, 1)],
        pair: false,
        dayIndex: 0,
        page: .observe,
        reduceMotion: false
    )
    private var hasState = false

    private var lightFrom: [SIMD3<Float>] = [SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 0, 1)]
    private var lightTo: [SIMD3<Float>] = [SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 0, 1)]
    private var lightStart: CFTimeInterval = 0
    private var lightDuration: CFTimeInterval = 0

    private var pairBlend: Float = 0
    private var pairFrom: Float = 0
    private var pairTo: Float = 0
    private var pairStart: CFTimeInterval = 0
    private var pairDuration: CFTimeInterval = 0.78

    private var skyDateFrom: Double = 0
    private var skyDateTo: Double = 0
    private var skyDateStart: CFTimeInterval = 0
    private var skyDateDuration: CFTimeInterval = 0
    private var skyAnchorDay: Int?

    private var driftAccumulated: Double = 0
    private var lastFrameTime: CFTimeInterval = 0
    private var revealStart: CFTimeInterval = 0

    private var currentBottomFraction: CGFloat = 0.29
    private var lastDrawableSize: CGSize = .zero
    private var wideLayout = false

    // MARK: Init

    init?(view: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.commandQueue = queue
        self.sampleCount = 4

        guard let library = device.makeDefaultLibrary(),
              let pipelines = Self.makePipelines(
                device: device,
                library: library,
                sampleCount: 4,
                colorFormat: .bgra8Unorm_srgb
              ),
              let resources = Self.makeResources(device: device) else { return nil }

        self.pipelines = pipelines
        self.colorTexture = resources.colorTexture
        self.bumpTexture = resources.bumpTexture
        self.skyTexture = resources.skyTexture
        self.starSkyTexture = resources.starSkyTexture
        self.moonSampler = resources.sampler
        self.sphereVertexBuffer = resources.vertexBuffer
        self.sphereIndexBuffer = resources.indexBuffer
        self.sphereIndexCount = resources.indexCount
        self.starBuffer = resources.starBuffer
        self.starCount = resources.starCount

        super.init()

        view.device = device
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = 4
        view.preferredFramesPerSecond = 60
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.clearDepth = 1
        view.delegate = self
        revealStart = CACurrentMediaTime()
        lastFrameTime = revealStart
        wideLayout = view.traitCollection.userInterfaceIdiom == .pad
            || view.traitCollection.horizontalSizeClass == .regular
        currentBottomFraction = AppPage.observe.bottomFraction(wide: wideLayout)
    }

    /// Offscreen renderer used for the share poster. It builds one-sample
    /// pipelines so the export path never depends on the live view's MSAA.
    init?(offscreen device: MTLDevice) {
        guard let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary(),
              let pipelines = Self.makePipelines(
                device: device,
                library: library,
                sampleCount: 1,
                colorFormat: .bgra8Unorm_srgb
              ),
              let resources = Self.makeResources(device: device) else { return nil }
        self.device = device
        self.commandQueue = queue
        self.sampleCount = 1
        self.pipelines = pipelines
        self.colorTexture = resources.colorTexture
        self.bumpTexture = resources.bumpTexture
        self.skyTexture = resources.skyTexture
        self.starSkyTexture = resources.starSkyTexture
        self.moonSampler = resources.sampler
        self.sphereVertexBuffer = resources.vertexBuffer
        self.sphereIndexBuffer = resources.indexBuffer
        self.sphereIndexCount = resources.indexCount
        self.starBuffer = resources.starBuffer
        self.starCount = resources.starCount
        revealStart = CACurrentMediaTime()
        lastFrameTime = revealStart
        super.init()
    }

    // MARK: State

    func apply(_ state: MoonSceneState) {
        let now = CACurrentMediaTime()
        let previousDay = skyAnchorDay
        if !hasState {
            hasState = true
            latestState = state
            lightFrom = state.lights
            lightTo = state.lights
            lightDuration = 0
            pairBlend = state.pair ? 1 : 0
            pairFrom = pairBlend
            pairTo = pairBlend
            pairDuration = 0
            skyAnchorDay = state.dayIndex
            skyDateFrom = Double(state.dayIndex) * AppPage.skyPosePerDay + AppPage.skyPoseOffset
            skyDateTo = skyDateFrom
            skyDateDuration = 0
            currentBottomFraction = state.page.bottomFraction(wide: wideLayout)
            return
        }

        latestState = state

        if state.lights != lightTo {
            lightFrom = currentLights(at: now)
            lightTo = state.lights
            lightStart = now
            let dayJump = abs(state.dayIndex - (previousDay ?? state.dayIndex))
            lightDuration = state.reduceMotion ? 0 : (dayJump >= 1 ? 1.35 : 0.68)
        }

        if (state.pair ? 1 : 0) != pairTo {
            pairFrom = pairBlend
            pairTo = state.pair ? 1 : 0
            pairStart = now
            pairDuration = state.reduceMotion ? 0 : 0.78
        }

        if state.dayIndex != skyAnchorDay {
            let pose = Double(state.dayIndex) * AppPage.skyPosePerDay + AppPage.skyPoseOffset
            let from = currentDateAngle(at: now)
            let days = abs(state.dayIndex - (skyAnchorDay ?? state.dayIndex))
            let sign: Double = state.dayIndex >= (skyAnchorDay ?? state.dayIndex) ? 1 : -1
            let nights = state.reduceMotion ? 0 : (Double(days) >= 1.5
                ? min(4, max(2, Int(round(Double(days)))))
                : 0)
            let destination = starDestination(from: from, pose: pose, sign: sign, nights: nights)
            skyDateFrom = from
            skyDateTo = destination
            skyDateStart = now
            skyDateDuration = state.reduceMotion ? 0 : (Double(days) >= 1.5 ? 1.76 : 1.1)
            if skyDateDuration == 0 {
                skyDateFrom = destination
                skyDateTo = destination
            }
            skyAnchorDay = state.dayIndex
        }
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        lastDrawableSize = size
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let drawableSize = view.drawableSize
        guard drawableSize.width > 1, drawableSize.height > 1,
              let passDescriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }

        passDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        passDescriptor.depthAttachment?.clearDepth = 1
        passDescriptor.depthAttachment?.loadAction = .clear

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else { return }

        wideLayout = view.traitCollection.userInterfaceIdiom == .pad
            || view.traitCollection.horizontalSizeClass == .regular
        updateAnimations(now: now)
        let reveal = revealAmount(at: now)
        let aspect = Float(drawableSize.width / drawableSize.height)
        let tanHalf = tan(Self.fieldOfView / 2)
        let pixelScale = Float(drawableSize.height / max(1, view.bounds.height))

        let dateAngle = currentDateAngle(at: now)
        let skyAngleValue = (dateAngle + driftAccumulated).truncatingRemainder(dividingBy: .pi * 2)
        let skyAngle = Float(skyAngleValue)
        let skyToWorld = skyRotation(angle: skyAngle)
        let worldToSky = skyToWorld.inverse

        var skyUniforms = SkyUniforms(
            worldToSky: worldToSky,
            params: SIMD4<Float>(Float(reveal), Float(now), aspect, tanHalf)
        )
        var viewport = SIMD2<Float>(Float(drawableSize.width), Float(drawableSize.height))

        encoder.setDepthStencilState(depthAlways)
        encoder.setRenderPipelineState(pipelines.sky)
        encoder.setFragmentBytes(&skyUniforms, length: MemoryLayout<SkyUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        encoder.setFragmentTexture(skyTexture, index: 0)
        encoder.setFragmentTexture(starSkyTexture, index: 1)
        encoder.setFragmentSamplerState(moonSampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        let layout = layoutFor(
            size: view.bounds.size,
            pairBlend: pairBlend,
            wide: wideLayout
        )
        let viewProjection = makeProjection(aspect: aspect, cameraZ: layout.distance)

        var starUniforms = StarUniforms(
            skyToWorld: skyToWorld,
            viewProjection: viewProjection,
            params: SIMD4<Float>(
                Float(now),
                Float(reveal),
                pixelScale,
                latestState.reduceMotion ? 0 : 1
            ),
            camera: SIMD4<Float>(0, 0, layout.distance, Float(view.bounds.height))
        )
        encoder.setDepthStencilState(depthAlways)
        encoder.setRenderPipelineState(pipelines.stars)
        encoder.setVertexBuffer(starBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&starUniforms, length: MemoryLayout<StarUniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: starCount * 6)

        encoder.setDepthStencilState(depthLessWrite)
        encoder.setRenderPipelineState(pipelines.moon)
        encoder.setVertexBuffer(sphereVertexBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(colorTexture, index: 0)
        encoder.setFragmentTexture(bumpTexture, index: 1)
        encoder.setFragmentSamplerState(moonSampler, index: 0)
        encoder.setCullMode(.none)

        let lights = currentLights(at: now)
        drawMoon(
            encoder: encoder,
            viewProjection: viewProjection,
            position: SIMD3<Float>(-layout.separation, layout.centerY, 0),
            scale: 1,
            light: lights[0],
            reveal: Float(reveal),
            cameraZ: layout.distance,
            visible: true
        )
        if pairBlend > 0.01 || pairTo > 0 {
            let secondScale = 0.3 + 0.7 * easePair(pairBlend)
            drawMoon(
                encoder: encoder,
                viewProjection: viewProjection,
                position: SIMD3<Float>(layout.separation, layout.centerY, -Self.moonRadius * 0.01),
                scale: secondScale,
                light: lights[1],
                reveal: Float(reveal),
                cameraZ: layout.distance,
                visible: true
            )
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
        lastDrawableSize = drawableSize
    }

    private func drawMoon(
        encoder: MTLRenderCommandEncoder,
        viewProjection: simd_float4x4,
        position: SIMD3<Float>,
        scale: Float,
        light: SIMD3<Float>,
        reveal: Float,
        cameraZ: Float,
        visible: Bool
    ) {
        guard visible else { return }
        var model = matrix_identity_float4x4
        model.columns.0.x = scale
        model.columns.1.y = scale
        model.columns.2.z = scale
        model.columns.3 = SIMD4<Float>(position.x, position.y, position.z, 1)

        var uniforms = MoonUniforms(
            model: model,
            viewProjection: viewProjection,
            lightDir: SIMD4<Float>(light.x, light.y, light.z, reveal),
            params: SIMD4<Float>(2.6, 0, 0, 0),
            camera: SIMD4<Float>(0, 0, cameraZ, 0)
        )
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<MoonUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MoonUniforms>.stride, index: 0)
        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: sphereIndexCount,
            indexType: .uint32,
            indexBuffer: sphereIndexBuffer,
            indexBufferOffset: 0
        )
    }

    // MARK: Animation

    private func updateAnimations(now: CFTimeInterval) {
        let delta = lastFrameTime == 0 ? 0 : min(0.1, max(0, now - lastFrameTime))
        lastFrameTime = now

        if lightDuration > 0, now - lightStart >= lightDuration {
            lightFrom = lightTo
            lightDuration = 0
        }

        if pairDuration > 0 {
            let t = Float(min(1, max(0, (now - pairStart) / pairDuration)))
            let eased = easePair(t)
            pairBlend = pairFrom + (pairTo - pairFrom) * eased
            if t >= 1 {
                pairBlend = pairTo
                pairDuration = 0
            }
        }

        if skyDateDuration > 0 {
            if Double(now - skyDateStart) / skyDateDuration >= 1 {
                skyDateFrom = skyDateTo
                skyDateDuration = 0
            }
        } else if !latestState.reduceMotion {
            driftAccumulated += delta * 0.0017
        } else {
            driftAccumulated = 0
        }

        let target = latestState.page.bottomFraction(wide: wideLayout)
        currentBottomFraction += (target - currentBottomFraction) * CGFloat(min(1, delta * 7))
    }

    private func currentDateAngle(at now: CFTimeInterval) -> Double {
        guard skyDateDuration > 0 else { return skyDateTo }
        let t = min(1, max(0, (now - skyDateStart) / skyDateDuration))
        let eased: Double
        if t < 0.5 {
            eased = 4 * t * t * t
        } else {
            eased = 1 - pow(-2 * t + 2, 3) / 2
        }
        return skyDateFrom + (skyDateTo - skyDateFrom) * eased
    }

    private func currentLights(at now: CFTimeInterval) -> [SIMD3<Float>] {
        guard lightDuration > 0, lightTo.count == 2, lightFrom.count == 2 else {
            return lightTo
        }
        let t = Float(min(1, max(0, (now - lightStart) / lightDuration)))
        let eased = easeInOutCubic(t)
        return [
            slerp(lightFrom[0], lightTo[0], eased),
            slerp(lightFrom[1], lightTo[1], eased),
        ]
    }

    private func revealAmount(at now: CFTimeInterval) -> Float {
        if latestState.reduceMotion { return 1 }
        let t = min(1, max(0, (now - revealStart) / 1.35))
        return Float(1 - pow(1 - t, 3))
    }

    // MARK: Layout

    private struct MoonLayout {
        var distance: Float
        var centerY: Float
        var separation: Float
    }

    private func layoutFor(size: CGSize, pairBlend: Float, wide: Bool) -> MoonLayout {
        let height = Float(max(1, size.height))
        let width = Float(max(1, size.width))
        let top = height * (wide ? 0.10 : 0.095)
        let bottom = height * (1 - Float(currentBottomFraction))
        let availableHeight = max(72, bottom - top)
        let widthBudget = max(80, width - (wide ? 96 : 36))
        let tanHalf = tan(Self.fieldOfView / 2)

        let singleTarget = max(64, min(widthBudget * 0.94, availableHeight * 0.9, height * 0.58))
        let dualTarget = max(64, min(widthBudget / (1 + 4.0 / 3.0) * 0.98, availableHeight * 0.9, height * 0.58))
        let target = singleTarget + (dualTarget - singleTarget) * pairBlend

        let distance = (Self.moonRadius * height) / (tanHalf * target)
        let freeCenter = top + availableHeight / 2
        let centerY = distance * tanHalf * ((height - 2 * freeCenter) / height)
        let separation = Self.moonRadius * (4.0 / 3.0) * easePair(pairBlend)
        return MoonLayout(distance: distance, centerY: centerY, separation: separation)
    }

    private func makeProjection(aspect: Float, cameraZ: Float) -> simd_float4x4 {
        let near: Float = 0.1
        let far: Float = 2400
        let yScale = 1 / tan(Self.fieldOfView / 2)
        let xScale = yScale / aspect
        let zScale = far / (near - far)
        var projection = simd_float4x4(
            SIMD4<Float>(xScale, 0, 0, 0),
            SIMD4<Float>(0, yScale, 0, 0),
            SIMD4<Float>(0, 0, zScale, -1),
            SIMD4<Float>(0, 0, zScale * near, 0)
        )
        var view = matrix_identity_float4x4
        view.columns.3.z = -cameraZ
        projection = projection * view
        return projection
    }

    // MARK: Poster

    func renderPoster(
        size: CGSize,
        lights: [SIMD3<Float>],
        pair: Bool,
        skyAngle: Double,
        reveal: Float = 1
    ) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        guard width > 0, height > 0, lights.count >= 2 else { return nil }
        let skyAngleRadians = Float(skyAngle.truncatingRemainder(dividingBy: .pi * 2))

        let colorDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm_srgb,
            width: width,
            height: height,
            mipmapped: false
        )
        colorDescriptor.usage = [.renderTarget]
        colorDescriptor.storageMode = .private
        guard let targetTexture = device.makeTexture(descriptor: colorDescriptor) else { return nil }

        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: width,
            height: height,
            mipmapped: false
        )
        depthDescriptor.usage = [.renderTarget]
        depthDescriptor.storageMode = .private
        guard let depthTexture = device.makeTexture(descriptor: depthDescriptor) else { return nil }

        let readbackDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm_srgb,
            width: width,
            height: height,
            mipmapped: false
        )
        readbackDescriptor.usage = [.shaderRead]
        readbackDescriptor.storageMode = .shared
        guard let readbackTexture = device.makeTexture(descriptor: readbackDescriptor) else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = targetTexture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }

        let aspect = Float(width) / Float(height)
        let tanHalf = tan(Self.fieldOfView / 2)
        let freeCenterFraction: Float = pair ? 0.40 : 0.38
        let targetPx: Float = pair ? Float(width) * 0.30 : Float(width) * 0.66
        let distance = (Self.moonRadius * Float(height)) / (tanHalf * targetPx)
        let freeCenter = Float(height) * freeCenterFraction
        let centerY = distance * tanHalf * ((Float(height) - 2 * freeCenter) / Float(height))
        let separation = pair ? Self.moonRadius * 4.0 / 3.0 : 0

        let skyToWorld = skyRotation(angle: skyAngleRadians)
        var skyUniforms = SkyUniforms(
            worldToSky: skyToWorld.inverse,
            params: SIMD4<Float>(reveal, 0, aspect, tanHalf)
        )
        var viewport = SIMD2<Float>(Float(width), Float(height))
        encoder.setViewport(MTLViewport(
            originX: 0, originY: 0,
            width: Double(width), height: Double(height),
            znear: 0, zfar: 1
        ))
        encoder.setDepthStencilState(depthAlways)
        encoder.setRenderPipelineState(pipelines.sky)
        encoder.setFragmentBytes(&skyUniforms, length: MemoryLayout<SkyUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        encoder.setFragmentTexture(skyTexture, index: 0)
        encoder.setFragmentTexture(starSkyTexture, index: 1)
        encoder.setFragmentSamplerState(moonSampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        let viewProjection = makeProjection(aspect: aspect, cameraZ: distance)
        var starUniforms = StarUniforms(
            skyToWorld: skyToWorld,
            viewProjection: viewProjection,
            params: SIMD4<Float>(0, reveal, Float(height) / 900.0, 0),
            camera: SIMD4<Float>(0, 0, distance, Float(height))
        )
        encoder.setDepthStencilState(depthAlways)
        encoder.setRenderPipelineState(pipelines.stars)
        encoder.setVertexBuffer(starBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&starUniforms, length: MemoryLayout<StarUniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: starCount * 6)

        encoder.setDepthStencilState(depthLessWrite)
        encoder.setRenderPipelineState(pipelines.moon)
        encoder.setVertexBuffer(sphereVertexBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(colorTexture, index: 0)
        encoder.setFragmentTexture(bumpTexture, index: 1)
        encoder.setFragmentSamplerState(moonSampler, index: 0)
        encoder.setCullMode(.none)
        drawMoon(
            encoder: encoder,
            viewProjection: viewProjection,
            position: SIMD3<Float>(-separation, centerY, 0),
            scale: 1,
            light: lights[0],
            reveal: reveal,
            cameraZ: distance,
            visible: true
        )
        if pair {
            drawMoon(
                encoder: encoder,
                viewProjection: viewProjection,
                position: SIMD3<Float>(separation, centerY, 0),
                scale: 1,
                light: lights[1],
                reveal: reveal,
                cameraZ: distance,
                visible: true
            )
        }
        encoder.endEncoding()

        if let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(
                from: targetTexture,
                sourceSlice: 0,
                sourceLevel: 0,
                sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                sourceSize: MTLSize(width: width, height: height, depth: 1),
                to: readbackTexture,
                destinationSlice: 0,
                destinationLevel: 0,
                destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
            )
            blit.endEncoding()
        }

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        readbackTexture.getBytes(
            &bytes,
            bytesPerRow: width * 4,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.union(
            CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)
        )
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    // MARK: Resources and pipelines

    private struct RenderResources {
        var colorTexture: MTLTexture
        var bumpTexture: MTLTexture
        var skyTexture: MTLTexture
        var starSkyTexture: MTLTexture
        var sampler: MTLSamplerState
        var vertexBuffer: MTLBuffer
        var indexBuffer: MTLBuffer
        var indexCount: Int
        var starBuffer: MTLBuffer
        var starCount: Int
    }

    private static func makeResources(device: MTLDevice) -> RenderResources? {
        guard let library = device.makeDefaultLibrary() else { return nil }
        _ = library

        let colorTexture = loadTexture(
            device: device,
            name: "lroc_color",
            extension: "jpg",
            srgb: true
        )
        let bumpTexture = loadTexture(
            device: device,
            name: "ldem_bump",
            extension: "png",
            srgb: false
        )
        let skyTexture = loadTexture(
            device: device,
            name: "starmap_2020_4k",
            extension: "jpg",
            srgb: true
        )
        let starSkyTexture = loadTexture(
            device: device,
            name: "star_map_4k",
            extension: "png",
            srgb: true
        )

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.mipFilter = .linear
        samplerDescriptor.sAddressMode = .repeat
        samplerDescriptor.tAddressMode = .clampToEdge
        samplerDescriptor.maxAnisotropy = 8
        guard let sampler = device.makeSamplerState(descriptor: samplerDescriptor) else { return nil }

        let mesh = MoonSphere.make()
        guard let vertexBuffer = device.makeBuffer(
            bytes: mesh.vertices,
            length: MemoryLayout<MoonVertex>.stride * mesh.vertices.count,
            options: .storageModeShared
        ),
        let indexBuffer = device.makeBuffer(
            bytes: mesh.indices,
            length: MemoryLayout<UInt32>.stride * mesh.indices.count,
            options: .storageModeShared
        ) else { return nil }

        let stars = StarFieldBuilder.make()
        guard let starBuffer = device.makeBuffer(
            bytes: stars,
            length: MemoryLayout<StarVertex>.stride * stars.count,
            options: .storageModeShared
        ) else { return nil }

        return RenderResources(
            colorTexture: colorTexture,
            bumpTexture: bumpTexture,
            skyTexture: skyTexture,
            starSkyTexture: starSkyTexture,
            sampler: sampler,
            vertexBuffer: vertexBuffer,
            indexBuffer: indexBuffer,
            indexCount: mesh.indices.count,
            starBuffer: starBuffer,
            starCount: stars.count
        )
    }

    private static func loadTexture(
        device: MTLDevice,
        name: String,
        extension ext: String,
        srgb: Bool
    ) -> MTLTexture {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) {
            let loader = MTKTextureLoader(device: device)
            let options: [MTKTextureLoader.Option: Any] = [
                .SRGB: NSNumber(value: srgb),
                .generateMipmaps: NSNumber(value: true),
                .origin: MTKTextureLoader.Origin.topLeft,
            ]
            if let texture = try? loader.newTexture(URL: url, options: options) {
                return texture
            }
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: 1,
            height: 1,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        let texture = device.makeTexture(descriptor: descriptor)!
        var pixel: [UInt8] = [128, 128, 128, 255]
        texture.replace(
            region: MTLRegionMake2D(0, 0, 1, 1),
            mipmapLevel: 0,
            withBytes: &pixel,
            bytesPerRow: 4
        )
        return texture
    }

    private static func makePipelines(
        device: MTLDevice,
        library: MTLLibrary,
        sampleCount: Int,
        colorFormat: MTLPixelFormat
    ) -> Pipelines? {
        let skyDescriptor = MTLRenderPipelineDescriptor()
        skyDescriptor.vertexFunction = library.makeFunction(name: "sky_vertex")
        skyDescriptor.fragmentFunction = library.makeFunction(name: "sky_fragment")
        skyDescriptor.rasterSampleCount = sampleCount
        skyDescriptor.colorAttachments[0].pixelFormat = colorFormat
        skyDescriptor.depthAttachmentPixelFormat = .depth32Float

        let starDescriptor = MTLRenderPipelineDescriptor()
        starDescriptor.vertexFunction = library.makeFunction(name: "star_vertex")
        starDescriptor.fragmentFunction = library.makeFunction(name: "star_fragment")
        starDescriptor.rasterSampleCount = sampleCount
        starDescriptor.inputPrimitiveTopology = .point
        starDescriptor.colorAttachments[0].pixelFormat = colorFormat
        starDescriptor.depthAttachmentPixelFormat = .depth32Float
        starDescriptor.colorAttachments[0].isBlendingEnabled = true
        starDescriptor.colorAttachments[0].rgbBlendOperation = .add
        starDescriptor.colorAttachments[0].alphaBlendOperation = .add
        starDescriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        starDescriptor.colorAttachments[0].destinationRGBBlendFactor = .one
        starDescriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        starDescriptor.colorAttachments[0].destinationAlphaBlendFactor = .one

        let moonDescriptor = MTLRenderPipelineDescriptor()
        moonDescriptor.vertexFunction = library.makeFunction(name: "moon_vertex")
        moonDescriptor.fragmentFunction = library.makeFunction(name: "moon_fragment")
        moonDescriptor.rasterSampleCount = sampleCount
        moonDescriptor.colorAttachments[0].pixelFormat = colorFormat
        moonDescriptor.depthAttachmentPixelFormat = .depth32Float

        do {
            return Pipelines(
                sky: try device.makeRenderPipelineState(descriptor: skyDescriptor),
                stars: try device.makeRenderPipelineState(descriptor: starDescriptor),
                moon: try device.makeRenderPipelineState(descriptor: moonDescriptor)
            )
        } catch {
            assertionFailure("Moon pipeline error: \(error)")
            return nil
        }
    }

    private var depthAlways: MTLDepthStencilState {
        if let cached = MoonRenderer.depthAlwaysCache { return cached }
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .always
        descriptor.isDepthWriteEnabled = false
        let state = device.makeDepthStencilState(descriptor: descriptor)!
        MoonRenderer.depthAlwaysCache = state
        return state
    }

    private var depthLessWrite: MTLDepthStencilState {
        if let cached = MoonRenderer.depthLessCache { return cached }
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .less
        descriptor.isDepthWriteEnabled = true
        let state = device.makeDepthStencilState(descriptor: descriptor)!
        MoonRenderer.depthLessCache = state
        return state
    }

    private static var depthAlwaysCache: MTLDepthStencilState?
    private static var depthLessCache: MTLDepthStencilState?

    // MARK: Math

    private func easeInOutCubic(_ t: Float) -> Float {
        if t < 0.5 { return 4 * t * t * t }
        return 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easePair(_ t: Float) -> Float {
        easeInOutCubic(t)
    }

    private func slerp(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        let dot = max(-1, min(1, simd_dot(a, b)))
        if dot > 0.9995 {
            return simd_normalize(a + (b - a) * t)
        }
        let theta = acos(dot)
        let sinTheta = sin(theta)
        if abs(sinTheta) < 1e-6 { return b }
        let weightA = sin((1 - t) * theta) / sinTheta
        let weightB = sin(t * theta) / sinTheta
        return simd_normalize(a * weightA + b * weightB)
    }

    private func starDestination(from: Double, pose: Double, sign: Double, nights: Int) -> Double {
        let tau = Double.pi * 2
        let direction = sign < 0 ? -1.0 : 1.0
        let turns = max(0, nights)
        let anchor = from + direction * Double(turns) * tau
        var destination = pose + round((anchor - pose) / tau) * tau
        if turns == 0 {
            if direction > 0 && destination < from { destination += tau }
            if direction < 0 && destination > from { destination -= tau }
        }
        return destination
    }

    private func skyRotation(angle: Float) -> simd_float4x4 {
        let pole = simd_normalize(SIMD3<Float>(-0.1, 0.34, -1))
        let align = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: pole)
        let spin = simd_quatf(angle: angle, axis: SIMD3<Float>(0, 1, 0))
        let poseX = simd_quatf(angle: 0.62, axis: SIMD3<Float>(1, 0, 0))
        let poseZ = simd_quatf(angle: 0.18, axis: SIMD3<Float>(0, 0, 1))
        return simd_float4x4(align * spin * poseX * poseZ)
    }
}

// MARK: - Uniform layouts

struct SkyUniforms {
    var worldToSky: simd_float4x4
    var params: SIMD4<Float>
}

struct StarUniforms {
    var skyToWorld: simd_float4x4
    var viewProjection: simd_float4x4
    var params: SIMD4<Float>
    var camera: SIMD4<Float>
}

struct MoonUniforms {
    var model: simd_float4x4
    var viewProjection: simd_float4x4
    var lightDir: SIMD4<Float>
    var params: SIMD4<Float>
    var camera: SIMD4<Float>
}
