import SwiftUI
import UIKit

/// Shared adaptive Liquid Glass surface for LiveContainer's custom SwiftUI UI.
struct LCLiquidGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isInteractive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Group {
            if reduceTransparency {
                content
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.7))
            } else if #available(iOS 26.0, *) {
                content.glassEffect(
                    isInteractive && !reduceMotion ? .regular.interactive() : .regular,
                    in: shape
                )
            } else {
                content
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7))
                    .shadow(color: Color.black.opacity(0.045), radius: 10, x: 0, y: 3)
            }
        }
    }
}

extension View {
    /// Applies native Liquid Glass on iOS 26+, with a restrained material fallback.
    func lcLiquidGlassSurface(cornerRadius: CGFloat = 16, interactive: Bool = false) -> some View {
        modifier(LCLiquidGlassSurfaceModifier(cornerRadius: cornerRadius, isInteractive: interactive))
    }
}

/// Groups nearby glass elements so the system can render and morph them together.
struct LCLiquidGlassContainer<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    @ViewBuilder
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
