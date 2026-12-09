import SwiftUI
import MetalKit

struct MoonSceneView: UIViewRepresentable {
    let state: MoonSceneState

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero)
        view.backgroundColor = .black
        view.isOpaque = true
        context.coordinator.renderer = MoonRenderer(view: view)
        context.coordinator.renderer?.apply(state)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.renderer?.apply(state)
    }

    final class Coordinator {
        var renderer: MoonRenderer?
    }
}
