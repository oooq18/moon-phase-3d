import SwiftUI

/// One shared glass surface for the whole app. iOS 26 gets real Liquid Glass;
/// earlier systems keep the same silhouette with a thin material.
///
/// Both paths read the system accessibility settings. When Reduce
/// Transparency is on, the surface turns into a solid night-ink plate rather
/// than pretending to be glass; Increase Contrast strengthens the rim.
extension View {
    func moonGlass<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(MoonGlassModifier(shape: shape, tint: tint, interactive: interactive))
    }
}

private struct MoonGlassModifier<S: Shape>: ViewModifier {
    var shape: S
    var tint: Color?
    var interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    /// Debug-only screenshot hook. The system switch is the real source of
    /// truth; this lets CI prove the solid fallback without fighting simctl.
    private var forceReduceTransparency: Bool {
#if DEBUG
        ProcessInfo.processInfo.environment["MOON_REDUCE_TRANSPARENCY"] == "1"
#else
        false
#endif
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if reduceTransparency || forceReduceTransparency {
                solid(content)
            } else if let tint {
                if interactive {
                    content.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    content.glassEffect(.regular.tint(tint), in: shape)
                }
            } else if interactive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            if reduceTransparency || forceReduceTransparency {
                solid(content)
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay {
                        shape.stroke(
                            Color.white.opacity(contrast == .increased ? 0.32 : 0.12),
                            lineWidth: contrast == .increased ? 1.0 : 0.6
                        )
                    }
            }
        }
    }

    private func solid(_ content: Content) -> some View {
        content
            .background(
                shape.fill(Color(red: 0.065, green: 0.071, blue: 0.081))
            )
            .overlay {
                shape.stroke(
                    Color.white.opacity(contrast == .increased ? 0.38 : 0.16),
                    lineWidth: contrast == .increased ? 1.2 : 0.8
                )
            }
    }
}

struct MoonGlassGroup<Content: View>: View {
    var spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

private struct GlassButtonStyleModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private struct GlassProminentButtonStyleModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}

extension View {
    func glassCapsuleButton() -> some View {
        modifier(GlassButtonStyleModifier())
    }

    func glassProminentButton() -> some View {
        modifier(GlassProminentButtonStyleModifier())
    }
}
