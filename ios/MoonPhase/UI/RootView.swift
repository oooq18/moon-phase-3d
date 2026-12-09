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

            // A real TabView gives us the system Liquid Glass tab bar on
            // iOS 26, including its response to Reduce Transparency and the
            // increase-contrast setting. The pages are transparent so the
            // shared moon scene stays visible behind the bar.
            TabView(selection: pageBinding) {
                page(.observe)
                    .tabItem { Label(AppPage.observe.title, systemImage: AppPage.observe.symbol) }
                    .tag(AppPage.observe)
                    .containerBackground(Color.clear, for: .tabView)
                page(.dates)
                    .tabItem { Label(AppPage.dates.title, systemImage: AppPage.dates.symbol) }
                    .tag(AppPage.dates)
                    .containerBackground(Color.clear, for: .tabView)
                page(.share)
                    .tabItem { Label(AppPage.share.title, systemImage: AppPage.share.symbol) }
                    .tag(AppPage.share)
                    .containerBackground(Color.clear, for: .tabView)
            }
            .tint(MoonTheme.ink)
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshLiveDates()
            }
        }
    }

    private var pageBinding: Binding<AppPage> {
        Binding(
            get: { store.page },
            set: { store.selectPage($0) }
        )
    }

    private func page(_ page: AppPage) -> some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 0)
            pageContent(for: page)
                .padding(.horizontal, wide ? 56 : 20)
                .padding(.bottom, wide ? 16 : 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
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
    private func pageContent(for page: AppPage) -> some View {
        switch page {
        case .observe:
            ObserveView(store: store, wide: wide)
        case .dates:
            DatesView(store: store, wide: wide)
        case .share:
            ShareView(store: store, wide: wide)
        }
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
