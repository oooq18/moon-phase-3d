import SwiftUI
import UIKit

struct RootView: View {
    @State private var store: MoonStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = MoonStore()
        #if DEBUG
        store.applyLaunchOverrides()
        #endif
        _store = State(initialValue: store)
    }

    private var wide: Bool {
        UIDevice.current.userInterfaceIdiom == .pad || horizontalSizeClass == .regular
    }

    var body: some View {
        ZStack {
            MoonSceneView(state: store.sceneState(reduceMotion: reduceMotion))
                .ignoresSafeArea()

            VignetteView()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            GrainView()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
            }

            pageContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            tabBar
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshLiveDates()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("观月")
                .font(MoonTheme.serif(17))
                .tracking(7)
                .foregroundStyle(MoonTheme.ink.opacity(0.9))
            Spacer()
        }
        .padding(.horizontal, wide ? 56 : 24)
        .padding(.top, 6)
    }

    @ViewBuilder
    private var pageContent: some View {
        Group {
            switch store.page {
            case .observe:
                ObserveView(store: store, wide: wide)
            case .dates:
                DatesView(store: store, wide: wide)
            case .share:
                ShareView(store: store, wide: wide)
            }
        }
        .padding(.horizontal, wide ? 56 : 20)
        .padding(.bottom, wide ? 18 : 8)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.32), value: store.page)
    }

    private var tabBar: some View {
        MoonGlassGroup(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(AppPage.allCases) { page in
                    Button {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                            store.selectPage(page)
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: page.symbol)
                                .font(.system(size: 17, weight: .regular))
                            Text(page.title)
                                .font(.system(size: 10, weight: .medium))
                                .tracking(1.4)
                        }
                        .foregroundStyle(store.page == page ? MoonTheme.ink : MoonTheme.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background {
                            if store.page == page {
                                RoundedRectangle(cornerRadius: 17, style: .continuous)
                                    .fill(Color.white.opacity(0.12))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .frame(maxWidth: wide ? 380 : 340)
            .moonGlass(in: Capsule(), interactive: true)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 4)
    }
}

struct VignetteView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.34), location: 0.0),
                    .init(color: .clear, location: 0.20),
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.16), location: 0.64),
                    .init(color: .black.opacity(0.52), location: 0.84),
                    .init(color: .black.opacity(0.82), location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [.clear, .black.opacity(0.26)],
                center: .center,
                startRadius: 80,
                endRadius: 420
            )
        }
    }
}

private enum NoiseTexture {
    static let image: UIImage = {
        let side = 160
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        var generator = SystemRandomNumberGenerator()
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let value = UInt8.random(in: 0...255, using: &generator)
            pixels[index] = value
            pixels[index + 1] = value
            pixels[index + 2] = value
            pixels[index + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cgImage = CGImage(
                width: side,
                height: side,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
              ) else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage)
    }()
}

struct GrainView: View {
    var body: some View {
        Image(uiImage: NoiseTexture.image)
            .resizable(resizingMode: .tile)
            .opacity(0.02)
            .blendMode(.overlay)
            .allowsHitTesting(false)
    }
}
