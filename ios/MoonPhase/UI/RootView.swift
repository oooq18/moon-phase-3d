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
                page(.dates)
                    .tabItem { Label(AppPage.dates.title, systemImage: AppPage.dates.symbol) }
                    .tag(AppPage.dates)
                page(.share)
                    .tabItem { Label(AppPage.share.title, systemImage: AppPage.share.symbol) }
                    .tag(AppPage.share)
            }
            .tint(MoonTheme.ink)
        }
        .background(Color.black)
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Text(StarFieldBuilder.debugSummary)
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(.green)
                .padding(.leading, 16)
                .padding(.bottom, 92)
                .allowsHitTesting(false)
        }
        #endif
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
        .background(TabViewChromeFix().frame(width: 1, height: 1))
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text(store.page.title)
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

/// SwiftUI's TabView is backed by a UITabBarController whose view paints the
/// system background. That would hide the shared moon scene on iOS 26, where
/// the floating glass tab bar is supposed to sit over the content. This tiny
/// child controller finds the tab controller and clears every container
/// background while leaving the native tab bar and its Liquid Glass intact.
private struct TabViewChromeFix: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        ChromeClearer()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        (uiViewController as? ChromeClearer)?.apply()
    }
}

private final class ChromeClearer: UIViewController {
    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        self.view = view
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        apply()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        apply()
    }

    func apply() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            var candidate: UIViewController? = self.parent
            while let current = candidate {
                if let tab = current as? UITabBarController {
                    self.clear(tab)
                    return
                }
                candidate = current.parent
            }
        }
    }

    private func clear(_ tab: UITabBarController) {
        tab.view.backgroundColor = .clear
        tab.view.isOpaque = false
        for child in tab.children {
            child.view.backgroundColor = .clear
            child.view.isOpaque = false
            clearContainers(in: child.view)
        }
        tab.tabBar.isTranslucent = true
    }

    private func clearContainers(in view: UIView) {
        for subview in view.subviews {
            if subview is UITabBar { continue }
            if subview.backgroundColor != nil {
                subview.backgroundColor = .clear
            }
            subview.isOpaque = false
            if subview is UIVisualEffectView { continue }
            clearContainers(in: subview)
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
