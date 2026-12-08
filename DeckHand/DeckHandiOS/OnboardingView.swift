//
//  OnboardingView.swift
//  DeckHandiOS
//
//  First-run walkthrough: what the app is, the three things it does, and the
//  one step on the Mac. Every page has its own dot-art scene on the navy
//  plate, glyph bullets, a dot-matrix step counter and Back / Continue.
//  Two columns (scene left, text right) when `LayoutMetrics` says so: iPad
//  landscape, large Stage Manager windows and iPhone landscape; on an open
//  iPhone Duo, the scene on one pane and the text on the other. Content
//  scrolls, so nothing clips at AX sizes or in landscape; at AX sizes the
//  buttons scroll after the text. Body copy is leading-aligned.
//  Spec: `Product/Design/06-Pixel-Identity.md` §9, `04-Interaction-Model.md` §5.
//

import SwiftUI
import UIKit

struct OnboardingView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = 0
    /// +1 going forward, -1 going back: picks the text's slide direction.
    @State private var direction = 1
    /// The iPhone Duo's hinge (iOS 27.1+), for the two-pane layout.
    @State private var hingeStatus: DuoHingeStatus?
    /// The last page's Copy link was tapped (VG-025).
    @State private var linkCopied = false

    private let pages = OnboardingPage.all
    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics(width: proxy.size.width, height: proxy.size.height)
            let layout = OnboardingLayout(
                width: Double(proxy.size.width),
                height: Double(proxy.size.height),
                accessibilityText: typeSize.isAccessibilitySize
            )
            let crease = DuoPoseMachine.band(for: DuoCrease.input(proxy: proxy, hingeStatus: hingeStatus))
            Group {
                if let crease {
                    // iPhone Duo open: nothing on the crease (VQ-067).
                    duoPage(band: crease, size: proxy.size, metrics: metrics)
                } else {
                    VStack(spacing: 0) {
                        topBar(metrics: metrics)
                        switch layout.arrangement {
                        case .twoColumns:
                            twoColumnPage(metrics: metrics, layout: layout, size: proxy.size)
                        case .stacked:
                            stackedPage(metrics: metrics, layout: layout, size: proxy.size)
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(swipe)
        }
        .duoHingeStatus($hingeStatus)
        .background(PixelHandTheme.brandBackground().ignoresSafeArea())
        .foregroundStyle(.white)
        .pixelOnNavy()
        .preferredColorScheme(.dark)
    }

    // MARK: - Layouts

    /// Phones, iPad portrait at every size, and Split View: art, text and
    /// bullets scroll; the dots and buttons are pinned above the bottom
    /// safe area on every text size (VG-001, build 37: at AX3 Continue used
    /// to scroll under the home indicator). At AX sizes the art shrinks or
    /// goes (`OnboardingLayout`). Body copy and bullets are leading-aligned
    /// under a leading-aligned title; only the art is centred (VQ-019).
    private func stackedPage(metrics: LayoutMetrics, layout: OnboardingLayout, size: CGSize) -> some View {
        let isRoomy = metrics.widthClass != .compact
        let textWidth: CGFloat = isRoomy ? 560 : 340
        return ScrollView {
            VStack(spacing: isRoomy ? 40 : 28) {
                if layout.sceneSize > 0 {
                    sceneView(size: CGFloat(layout.sceneSize))
                }
                VStack(alignment: .leading, spacing: isRoomy ? 28 : 20) {
                    text(alignment: .leading, maxWidth: textWidth, roomy: isRoomy)
                    bullets(alignment: .leading)
                    pageExtras
                }
                .frame(maxWidth: textWidth, alignment: .leading)
                .modifier(PageTextTransition(page: page, direction: direction, reduceMotion: reduceMotion))
            }
            .padding(.horizontal, isRoomy ? 48 : 24)
            .padding(.vertical, PixelHandTheme.Space.lg)
            .frame(maxWidth: .infinity)
            .frame(minHeight: max(0, size.height - CGFloat(OnboardingLayout.topBarHeight + layout.pinnedHeight)), alignment: .center)
        }
        .scrollIndicators(.automatic)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            controls(layout: layout, roomy: isRoomy)
                .frame(maxWidth: 420)
                .padding(.horizontal, isRoomy ? 48 : 24)
                .padding(.top, PixelHandTheme.Space.md)
                .padding(.bottom, PixelHandTheme.Space.sm)
                .frame(maxWidth: .infinity)
                .background(PixelHandTheme.Brand.screen.opacity(0.92).ignoresSafeArea(edges: .bottom))
        }
    }

    private func controls(layout: OnboardingLayout, roomy: Bool) -> some View {
        VStack(spacing: 16) {
            PageDots(count: pages.count, current: page)
            buttons(stacked: layout.stacksButtons)
        }
    }

    /// iPhone Duo open: the scene on the first pane, the text, dots and
    /// buttons on the second, each pane meeting the crease band (which
    /// holds the 20 pt clear on each side) and never crossing it.
    private func duoPage(band: DuoCreaseBand, size: CGSize, metrics: LayoutMetrics) -> some View {
        let panes = DuoPanes(width: Double(size.width), height: Double(size.height), band: band)
        let first = panes.first
        let second = panes.second
        let scene = min(248, max(160, CGFloat(min(first.width, first.height)) - 48))
        return ZStack(alignment: .topLeading) {
            sceneView(size: scene)
                .frame(width: CGFloat(first.width), height: CGFloat(first.height))
                .offset(x: CGFloat(first.x), y: CGFloat(first.y))
            VStack(spacing: 0) {
                topBar(metrics: panes.secondMetrics)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        text(alignment: .leading, maxWidth: 400, roomy: false)
                        bullets(alignment: .leading)
                        pageExtras
                    }
                    .modifier(PageTextTransition(page: page, direction: direction, reduceMotion: reduceMotion))
                    .padding(panes.pose == .book ? .trailing : .horizontal, CGFloat(DuoPanes.outerMargin))
                    .padding(.vertical, PixelHandTheme.Space.lg)
                }
                .scrollBounceBehavior(.basedOnSize)
                // Pinned on the Duo too (VG-001).
                VStack(spacing: 16) {
                    PageDots(count: pages.count, current: page)
                    buttons(stacked: typeSize.isAccessibilitySize)
                }
                .frame(maxWidth: 400)
                .padding(panes.pose == .book ? .trailing : .horizontal, CGFloat(DuoPanes.outerMargin))
                .padding(.vertical, PixelHandTheme.Space.sm)
            }
            .frame(width: CGFloat(second.width), height: CGFloat(second.height))
            .offset(x: CGFloat(second.x), y: CGFloat(second.y))
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Landscape (iPad, large Stage Manager windows, iPhone): art left, a
    /// leading-aligned text column right that scrolls; the dots and
    /// buttons are pinned under the text column above the bottom safe area
    /// (VG-001: on the iPhone 17e they used to fall off the bottom edge).
    private func twoColumnPage(metrics: LayoutMetrics, layout: OnboardingLayout, size: CGSize) -> some View {
        let isWide = metrics.widthClass == .wide
        let textWidth: CGFloat = isWide ? 440 : 400
        let gap: CGFloat = isWide ? 72 : 40
        let scene = CGFloat(layout.sceneSize)
        return HStack(alignment: .center, spacing: gap) {
            if scene > 0 {
                sceneView(size: scene)
            }
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: isWide ? 28 : 18) {
                        text(alignment: .leading, maxWidth: textWidth, roomy: isWide)
                        bullets(alignment: .leading)
                        pageExtras
                    }
                    .modifier(PageTextTransition(page: page, direction: direction, reduceMotion: reduceMotion))
                    .frame(maxWidth: textWidth, alignment: .leading)
                    .padding(.vertical, PixelHandTheme.Space.lg)
                    .frame(minHeight: max(0, size.height - CGFloat(OnboardingLayout.topBarHeight + layout.pinnedHeight)), alignment: .center)
                }
                .scrollIndicators(.automatic)
                .scrollBounceBehavior(.basedOnSize)
                controls(layout: layout, roomy: isWide)
                    .frame(maxWidth: textWidth)
                    .padding(.top, PixelHandTheme.Space.sm)
                    .padding(.bottom, PixelHandTheme.Space.sm)
            }
            .frame(maxWidth: textWidth)
        }
        .padding(.horizontal, isWide ? 72 : 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The last page's way to get the Mac app onto the Mac (VG-025): share
    /// the link (AirDrop, Messages to yourself) or copy it.
    @ViewBuilder
    private var pageExtras: some View {
        if pages[page].scene == .pairing, let url = URL(string: MacAppLink.urlString) {
            HStack(spacing: PixelHandTheme.Space.sm) {
                ShareLink(item: url, message: Text(MacAppLink.shareMessage)) {
                    Text(MacAppLink.shareButtonTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.ph(.secondary, size: .small))
                .accessibilityIdentifier("ph.onboarding.shareMacLink")
                Button {
                    UIPasteboard.general.url = url
                    linkCopied = true
                } label: {
                    Text(linkCopied ? "Copied" : MacAppLink.copyButtonTitle)
                }
                .buttonStyle(.ph(.secondary, size: .small))
                .accessibilityIdentifier("ph.onboarding.copyMacLink")
            }
        }
    }

    // MARK: - Pieces

    private func topBar(metrics: LayoutMetrics) -> some View {
        HStack(spacing: 10) {
            DotMatrixText(
                String(format: "%02d/%02d", page + 1, pages.count),
                pitch: 1.6,
                label: "Step \(page + 1) of \(pages.count)"
            )
            .foregroundStyle(PixelHandTheme.Brand.phosphor)
            .contentTransition(.identity)
            Spacer()
            Button("Skip") { onFinish() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(minWidth: 44, minHeight: 44)
                // Hidden rather than removed on the last page so the bar
                // keeps its height.
                .opacity(isLast ? 0 : 1)
                .disabled(isLast)
                .accessibilityHidden(isLast)
                .accessibilityHint("Skips the tour")
                .accessibilityIdentifier("ph.onboarding.skip")
        }
        .padding(.horizontal, metrics.widthClass == .compact ? 20 : 32)
        .frame(minHeight: 44)
        .padding(.top, PixelHandTheme.Space.xs)
    }

    private func sceneView(size: CGFloat) -> some View {
        // A ZStack so the outgoing and incoming scenes overlap while the
        // pixel dissolve runs instead of stacking.
        ZStack {
            OnboardingSceneView(scene: pages[page].scene, size: size)
                .id(page)
                .transition(reduceMotion ? .opacity : .pixelDissolve)
        }
        .frame(width: size, height: size)
        .background {
            if pages[page].scene != .mark {
                OnboardingSceneGlow(size: size)
            }
        }
    }

    private func text(alignment: TextAlignment, maxWidth: CGFloat, roomy: Bool) -> some View {
        let item = pages[page]
        return VStack(alignment: alignment == .leading ? .leading : .center, spacing: PixelHandTheme.Space.md) {
            Text(item.title)
                .font(PixelHandFonts.geist(.medium, size: roomy ? 40 : 30, relativeTo: .largeTitle))
                .tracking(roomy ? -1 : -0.8)
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("ph.onboarding.title")
            Text(item.body)
                .font(.body)
                .foregroundStyle(.white.opacity(0.72))
                .lineSpacing(2)
        }
        .multilineTextAlignment(alignment)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: maxWidth, alignment: alignment == .leading ? .leading : .center)
    }

    @ViewBuilder
    private func bullets(alignment: HorizontalAlignment) -> some View {
        let item = pages[page]
        if !item.bullets.isEmpty {
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.md) {
                ForEach(item.bullets) { bullet in
                    OnboardingBulletRow(bullet: bullet)
                }
            }
            .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .center)
        }
    }

    private func buttons(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: PixelHandTheme.Space.md))
            : AnyLayout(HStackLayout(spacing: PixelHandTheme.Space.md))
        return layout {
            if stacked {
                continueButton
                if page > 0 { backButton.frame(maxWidth: .infinity) }
            } else {
                if page > 0 { backButton.frame(width: 120) }
                continueButton
            }
        }
    }

    private var backButton: some View {
        Button {
            go(to: page - 1)
        } label: {
            Text("Back").frame(maxWidth: .infinity)
        }
        .buttonStyle(.ph(.secondary))
        .accessibilityIdentifier("ph.onboarding.back")
    }

    private var continueButton: some View {
        Button {
            if isLast { onFinish() } else { go(to: page + 1) }
        } label: {
            Text(isLast ? "Find my Mac" : page == 0 ? "Get started" : "Continue")
        }
        .buttonStyle(.ph(.primary, fullWidth: true))
        .shadow(color: PixelHandTheme.Brand.cobalt.opacity(0.45), radius: 16, y: 6)
        .accessibilityIdentifier("ph.onboarding.continue")
    }

    // MARK: - Paging

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 60, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                if dx < 0, !isLast { go(to: page + 1) }
                if dx > 0, page > 0 { go(to: page - 1) }
            }
    }

    private func go(to index: Int) {
        guard pages.indices.contains(index), index != page else { return }
        direction = index > page ? 1 : -1
        withAnimation(reduceMotion ? PixelHandMotion.reducedFade : .easeOut(duration: 0.3)) {
            page = index
        }
    }
}

// MARK: - Page model

struct OnboardingPage: Identifiable {
    struct Bullet: Identifiable {
        let glyph: GlyphBitmap
        let text: String
        var id: String { text }
    }

    let scene: OnboardingScene
    let title: String
    let body: String
    /// Glyph rows under the text. Empty on the welcome page.
    let bullets: [Bullet]

    var id: OnboardingScene { scene }

    static let all: [OnboardingPage] = [
        OnboardingPage(
            scene: .mark,
            title: "Pixel Hand",
            body: "Your iPhone or iPad becomes a trackpad, a live view of your Mac and a set of buttons for the app in front. Over your own network, with nothing in between.",
            bullets: []
        ),
        OnboardingPage(
            scene: .trackpad,
            title: "A real trackpad",
            body: "Move, click and scroll with the gestures you already know. The dots light up under your fingers.",
            bullets: [
                Bullet(glyph: PixelGlyphs.click, text: "Two fingers to scroll"),
                // VG-019: the same words as the pad's hint and Settings.
                Bullet(glyph: PixelGlyphs.missionControl, text: GestureCopy.threeFingerBullet),
                Bullet(glyph: PixelGlyphs.pointer, text: GestureCopy.dragBullet),
            ]
        ),
        OnboardingPage(
            scene: .mirror,
            title: "Watch your Mac",
            body: "Keep a live view of the screen next to the trackpad. Pinch it bigger to read, flick it to a corner when you’re done.",
            bullets: [
                Bullet(glyph: PixelGlyphs.pictureInPicture, text: "Drag it anywhere"),
                Bullet(glyph: PixelGlyphs.region, text: "Pinch to resize"),
                Bullet(glyph: PixelGlyphs.screen, text: "Gets sharper as it grows"),
            ]
        ),
        OnboardingPage(
            scene: .capture,
            title: "Capture and read",
            body: "Take the whole screen, one window or a region. Mark it up, or lift the text straight out of it.",
            bullets: [
                Bullet(glyph: PixelGlyphs.capture, text: "Full screen, window or region"),
                Bullet(glyph: PixelGlyphs.type, text: "Mark up before you share"),
                Bullet(glyph: PixelGlyphs.readText, text: "Copy the text from any capture"),
            ]
        ),
        // VG-024 (build 37): the parts that make Pixel Hand more than a
        // trackpad, named once where they live. Skip still skips.
        OnboardingPage(
            scene: .deck,
            title: "Buttons, Ask and typing",
            body: "Next to the trackpad, the Deck holds keys for the app in front, and Ask turns a sentence into steps you check before they run.",
            bullets: [
                Bullet(glyph: PixelGlyphs.deck, text: "The Deck: keys for the app in front"),
                Bullet(glyph: PixelGlyphs.ask, text: "Ask: say what to do, check the steps, then Run"),
                Bullet(glyph: PixelGlyphs.keyboard, text: "The keyboard button opens the Type panel"),
                Bullet(glyph: PixelGlyphs.send, text: "Send puts photos and files on your Mac"),
            ]
        ),
        OnboardingPage(
            scene: .pairing,
            title: "One step on your Mac",
            body: "Open Pixel Hand on your Mac. The first time you connect, you pair once with a code from its menu bar.",
            bullets: [
                Bullet(glyph: PixelGlyphs.mac, text: "Free at \(MacAppLink.shortText)"),
                Bullet(glyph: PixelGlyphs.wifi, text: "Same Wi-Fi, or a cable"),
                Bullet(glyph: PixelGlyphs.lock, text: "Pair once with a code"),
            ]
        ),
    ]
}

// MARK: - Button style

/// Press feedback for the primary calls to action. Subtle scale, quick
/// release — the button should feel like it heard the tap immediately.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

#Preview("Onboarding · iPhone") {
    OnboardingView {}
}
