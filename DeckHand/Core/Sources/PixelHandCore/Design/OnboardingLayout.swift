//
//  OnboardingLayout.swift
//  PixelHandCore
//
//  How an onboarding page is laid out for a window (VG-001, VG-050, build
//  37): the buttons are always pinned above the bottom safe area and the
//  page scrolls above them, on every size class and text size; the
//  illustration shrinks, and goes at AX sizes or in short landscape when
//  it would crowd the text. Two columns only in landscape: a tall iPad in
//  portrait (iPad Pro 13", 1032 pt wide) stacks with bigger art instead of
//  floating a two-column page in the middle third.
//  Spec: `Product/Design/06-Pixel-Identity.md` §9 ("buttons pinned").
//

public struct OnboardingLayout: Sendable, Equatable {
    public enum Arrangement: Sendable, Equatable {
        /// Art, then text, scrolling; buttons pinned under them.
        case stacked
        /// Art left, text right, scrolling; buttons pinned under the text.
        case twoColumns
    }

    public let arrangement: Arrangement
    /// The art's edge in points; 0 hides it.
    public let sceneSize: Double
    /// Continue above Back, each full width (AX sizes with the height for it).
    public let stacksButtons: Bool
    /// The height the pinned dots and buttons take, padding included.
    public let pinnedHeight: Double

    /// Below this the art is dropped rather than drawn as a stamp.
    public static let minimumScene: Double = 120
    /// The top bar (step counter and Skip).
    public static let topBarHeight: Double = 52

    /// `width` × `height`: the window inside its safe area.
    public init(width: Double, height: Double, accessibilityText: Bool) {
        let metrics = LayoutMetrics(width: width, height: height)
        let landscape = width > height
        let short = height < 500
        arrangement = metrics.usesTwoColumnPages && landscape ? .twoColumns : .stacked
        stacksButtons = accessibilityText && !short
        let rows: Double = stacksButtons ? 2 : 1
        // Dots (8) + gap (16) + buttons (50 each, 12 between) + padding (24).
        pinnedHeight = 8 + 16 + rows * 50 + (rows - 1) * 12 + 24

        let available = height - Self.topBarHeight - pinnedHeight - 32
        var scene: Double
        switch arrangement {
        case .twoColumns:
            scene = min(metrics.widthClass == .wide ? 400 : 248, available)
        case .stacked:
            let roomy = metrics.widthClass != .compact
            // Bigger art on a tall iPad in portrait (VG-050).
            let nominal = roomy ? min(440, max(340, width * 0.42)) : 248
            scene = min(nominal, max(168, height * 0.34))
            // The text needs most of a short screen.
            scene = min(scene, available * 0.5)
        }
        if accessibilityText {
            // AX sizes: the words matter more than the art.
            scene = short ? 0 : min(scene, 160)
        }
        sceneSize = scene < Self.minimumScene ? 0 : scene.rounded()
    }
}
