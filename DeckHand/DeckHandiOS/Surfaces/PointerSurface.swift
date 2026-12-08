//
//  PointerSurface.swift
//  DeckHandiOS – Surfaces
//
//  The Pointer surface (UX-004): the trackpad as a navy `PixelSurface` with
//  the dot field, a dot-matrix caption that names what the Mac is doing, a
//  Click | Right-click strip (hideable in Settings, and hidden when the pad
//  gets too short), a keyboard button, and a first-use coach mark for drags
//  and three-finger gestures. The 7-button gesture bar and the sensitivity
//  slider are gone: Mission Control and Show Desktop are three-finger
//  gestures and deck keys, sensitivity is in Settings › Pointer and
//  gestures. Every gesture keeps a VoiceOver action on the pad.
//
//  Input runs through `TrackpadInputLayer`, the same wiring as the classic
//  layout's `TrackpadView`: typing, drags, S11 gestures and S12 Pencil hover
//  behave the same in both.
//  Spec: `Product/Design/04-Interaction-Model.md` §2 (Pointer),
//  `06-Pixel-Identity.md`, `07-Polish-Spec.md`; board "Control surface ·
//  Pointer".
//

import SwiftUI

/// `@AppStorage` keys for the Pointer surface. The Settings toggle and the
/// surface read the same key.
enum PointerSurfaceSettings {
    static let showsClickStripKey = "pixelhand.pointer.showsClickStrip"
    static let coachMarkSeenKey = "pixelhand.pointer.coachMarkSeen"
}

struct PointerSurface: View {
    let sender: TrackpadSender
    /// Clipboard sync state (S10), shown in the keyboard panel.
    var clipboard: RemoteClipboard?
    /// The canvas margin from `LayoutMetrics`.
    var margin: CGFloat = PixelHandTheme.Space.lg
    /// The shell's app dock carries the keyboard button (UX-005), so the
    /// pad hides its own corner button while the dock is shown.
    var keyboardInDock = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PointerSurfaceSettings.showsClickStripKey) private var showsClickStrip = true
    @AppStorage(PointerSurfaceSettings.coachMarkSeenKey) private var coachMarkSeen = false

    /// Finger positions for the dot field; only `DotField` reads them.
    @State private var dots = DotFieldModel()
    /// Gesture → Mac view, with toggle-back (S11).
    @State private var gestureMap = GestureMap()
    @State private var activeGesture: TrackpadGestureKind?
    /// The last three-finger gesture, held briefly so the caption can name it
    /// (the gesture is decided at lift, when the pad goes idle).
    @State private var recentSystemGesture: MultiFingerGesture?
    @State private var systemGestureClear: Task<Void, Never>?
    /// One finger scrolls (an accessibility fallback; from the strip's menu
    /// and the VoiceOver actions).
    @State private var scrollMode = false
    /// The shell's Type panel: the pad's keyboard button opens the same
    /// panel the dock's does, drawn by the shell above the keyboard
    /// (OT-2: one owner for "shown").
    @Environment(\.typePanel) private var typePanel

    private var showKeyboard: Bool { typePanel?.isShown ?? false }

    private func toggleKeyboard() {
        typePanel?.toggle()
    }

    private var caption: PointerCaption {
        PointerCaption.caption(for: activity)
    }

    private var activity: PointerActivity {
        if let gesture = activeGesture {
            return gesture.pointerActivity
        }
        if let recent = recentSystemGesture {
            return .system(recent)
        }
        return .idle(scrollMode: scrollMode)
    }

    var body: some View {
        GeometryReader { proxy in
            pad(height: proxy.size.height)
        }
        .padding(.horizontal, margin)
        .padding(.bottom, PixelHandTheme.Space.sm)
    }

    // MARK: Pad

    @ViewBuilder
    private func pad(height: CGFloat) -> some View {
        // Build 38 (VG-028): judged on the pane the shell gave the pad
        // (this view's bottom inset included), so landscape keeps the strip.
        let stripShown = PointerSurfaceLayout.showsClickStrip(
            enabled: showsClickStrip,
            paneHeight: Double(height),
            bottomInset: Double(PixelHandTheme.Space.sm)
        )
        let shape = RoundedRectangle(cornerRadius: PixelHandTheme.Radius.pane, style: .continuous)

        PixelSurface(cornerRadius: PixelHandTheme.Radius.pane, showsGrid: false) {
            // The dot field runs under the strip too, so the grid reads as one
            // screen; touches and the field share the top-leading origin.
            ZStack(alignment: .top) {
                DotField(model: dots)

                VStack(spacing: 0) {
                    ZStack {
                        touchSurface
                        captionLayer
                        if !keyboardInDock && typePanel != nil { chromeLayer }
                        if !coachMarkSeen && height >= 300 {
                            // VG-002 (build 37): a tap anywhere outside the
                            // card dismisses it too, so a card that doesn't
                            // fit can never lock the pad.
                            Color.black.opacity(0.001)
                                .contentShape(Rectangle())
                                .onTapGesture { dismissCoachMark() }
                                .accessibilityHidden(true)
                            PointerCoachMark { dismissCoachMark() }
                                .padding(PixelHandTheme.Space.lg)
                                .transition(.opacity)
                        }
                    }

                    if stripShown {
                        ClickStrip(
                            scrollMode: $scrollMode,
                            onClick: { click(.left) },
                            onRightClick: { click(.right) },
                            onDoubleClick: { doubleClick() },
                            onLocate: { locatePointer() }
                        )
                        .mirrorTileKeepOut(.clickStrip, owner: sender)
                        .transition(.opacity)
                    }
                }
            }
            .clipShape(shape)
        }
        // The floating screen tile anchors to the pad and keeps clear of the
        // strip, caption and keyboard button (`MirrorTileKeepOut`).
        .mirrorTileKeepOut(.pad, owner: sender)
        .phPanelFade(value: stripShown)
        .phPanelFade(value: caption)
    }

    private var touchSurface: some View {
        // Typed names keep the action chain within the type checker's budget.
        let scrollActionName: LocalizedStringKey = scrollMode ? "Turn off one-finger scrolling" : "Turn on one-finger scrolling"
        let keyboardActionName: LocalizedStringKey = showKeyboard ? "Hide keyboard" : "Show keyboard"
        return touchInputLayer
        // A direct-touch area for VoiceOver, with every gesture as an action.
        .accessibilityElement()
        .accessibilityLabel("Trackpad")
        .accessibilityValue(caption.spoken)
        .accessibilityHint("Touch directly to move the pointer. Swipe up or down for clicks, scrolling and Mac gestures.")
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityIdentifier("ph.trackpad")
        .accessibilityAction(named: "Click") { click(.left) }
        .accessibilityAction(named: "Double-click") { doubleClick() }
        .accessibilityAction(named: "Right-click") { click(.right) }
        .accessibilityAction(named: "Mission Control") { systemAction(.missionControl) }
        .accessibilityAction(named: "App Exposé") { systemAction(.appExpose) }
        .accessibilityAction(named: "Show Desktop") { systemAction(.showDesktop) }
        .accessibilityAction(named: "Next Space") { spaceGesture(.left) }
        .accessibilityAction(named: "Previous Space") { spaceGesture(.right) }
        .accessibilityAction(named: "Find the pointer") { locatePointer() }
        .accessibilityAction(named: scrollActionName) {
            scrollMode.toggle()
        }
        .accessibilityAction(named: keyboardActionName) {
            toggleKeyboard()
        }
    }

    private var touchInputLayer: some View {
        TrackpadInputLayer(
            sender: sender,
            dots: dots,
            gestureMap: $gestureMap,
            scrollMode: scrollMode,
            drawsDotField: false,
            onGestureChanged: { gesture in
                activeGesture = gesture
                if case .dragging = gesture { dismissCoachMark() }
                // A new touch replaces the held gesture name.
                switch gesture {
                case .none, .system: break
                case .some: recentSystemGesture = nil
                }
            },
            onSystemGesture: { gesture in
                dismissCoachMark()
                showSystemGesture(gesture)
            }
        )
    }

    /// The caption pill at the pad's bottom-leading corner, 12 pt above the
    /// strip (board: `pad__cap2`).
    private var captionLayer: some View {
        PointerCaptionPill(caption: caption)
            .mirrorTileKeepOut(.caption, owner: sender)
            .padding(PixelHandTheme.Space.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The keyboard button, top-leading (the floating screen tile takes the
    /// trailing side). Moves to the app dock with UX-005.
    private var chromeLayer: some View {
        GlassCircleButton(
            glyph: PixelGlyphs.keyboard,
            label: showKeyboard ? "Hide keyboard" : "Show keyboard",
            isOn: showKeyboard
        ) {
            toggleKeyboard()
        }
        .accessibilityIdentifier("ph.trackpad.keyboard")
        .mirrorTileKeepOut(.keyboard, owner: sender)
        .padding(PixelHandTheme.Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Actions

    private func click(_ button: MouseButton) {
        gestureMap.forget()
        Task { await sender.sendClick(button) }
    }

    private func doubleClick() {
        gestureMap.forget()
        Task { await sender.sendDoubleClick(.left) }
    }

    private func locatePointer() {
        Task { await sender.locateCursor() }
    }

    private func systemAction(_ action: SystemMacro) {
        gestureMap.forget()
        Task { await sender.sendSystemAction(action) }
    }

    private func spaceGesture(_ direction: MultiFingerGesture.Direction) {
        let command = GestureMap.command(for: .swipe(direction))
        showSystemGesture(.swipe(direction))
        Task { await sender.sendGesture(command) }
    }

    private func showSystemGesture(_ gesture: MultiFingerGesture) {
        recentSystemGesture = gesture
        systemGestureClear?.cancel()
        systemGestureClear = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            recentSystemGesture = nil
        }
    }

    private func dismissCoachMark() {
        guard !coachMarkSeen else { return }
        coachMarkSeen = true
    }
}

// MARK: - Gesture → caption

extension TrackpadGestureKind {
    /// The Core activity the caption reads.
    var pointerActivity: PointerActivity {
        switch self {
        case .cursor: .cursor
        case .scroll: .scroll
        case .dragArmed: .dragArmed
        case .dragging: .dragging
        case .dragLocked: .dragLocked
        case .pencilHover: .pencilHover
        case .system(let gesture): .system(gesture)
        }
    }
}

// MARK: - Caption pill

/// A glyph and a dot-matrix word on a quiet plate (board `pad__cap2`):
/// 24 pt tall, radius 8. Lights phosphor while a finger works.
struct PointerCaptionPill: View {
    let caption: PointerCaption

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous)
        HStack(spacing: 6) {
            PHGlyph(glyph: caption.glyph, pitch: 1.6, stepsWithType: true)
            DotMatrixText(caption.text, pitch: 1.3, label: caption.spoken, glows: caption.isActive)
        }
        .foregroundStyle(caption.isActive ? PixelHandTheme.Brand.phosphor : Color.white.opacity(0.72))
        .padding(.horizontal, PixelHandTheme.Space.sm)
        .frame(minHeight: PixelHandTheme.ControlHeight.strip)
        .background(shape.fill(Color.white.opacity(caption.isActive ? 0.1 : 0.06)))
        .overlay(shape.strokeBorder(PixelHandTheme.Brand.tileStroke, lineWidth: PixelHandTheme.Stroke.hairline))
        .contentTransition(.identity)
    }
}

// MARK: - Click strip

/// Click | Right-click across the pad's foot (board `pad__clicks`): 52 pt,
/// hairline dividers, each half a full-height target. Touch and hold for
/// Double-click, Find the pointer and one-finger scrolling.
struct ClickStrip: View {
    @Binding var scrollMode: Bool
    let onClick: () -> Void
    let onRightClick: () -> Void
    let onDoubleClick: () -> Void
    let onLocate: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            cell("Click", haptic: .medium, action: onClick)
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 1)
                .accessibilityHidden(true)
            cell("Right-click", haptic: .heavy, action: onRightClick)
        }
        .frame(minHeight: PointerSurfaceLayout.clickStripHeight)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1)
                .accessibilityHidden(true)
        }
        .contextMenu {
            Button("Double-click", action: onDoubleClick)
                .accessibilityIdentifier("ph.trackpad.menu.doubleClick")
            Button("Find the pointer", action: onLocate)
                .accessibilityIdentifier("ph.trackpad.menu.findPointer")
            Toggle("One-finger scrolling", isOn: $scrollMode)
                .accessibilityIdentifier("ph.trackpad.menu.oneFingerScroll")
        }
    }

    private func cell(_ title: String, haptic: GestureHaptic, action: @escaping () -> Void) -> some View {
        Button {
            haptic.trigger()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.vertical, PixelHandTheme.Space.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(ClickCellStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(title == "Click" ? "ph.trackpad.click" : "ph.trackpad.rightClick")
    }
}

/// A strip half: quiet white text; pressed, a phosphor wash and lit text
/// (the press flash).
private struct ClickCellStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.isPressed ? PixelHandTheme.Brand.phosphor : Color.white.opacity(0.6))
            .background(configuration.isPressed ? PixelHandTheme.Brand.glow.opacity(0.12) : Color.clear)
            .animation(.easeOut(duration: PixelHandMotion.pressFlash), value: configuration.isPressed)
    }
}

// MARK: - Coach mark

/// First use only: how to drag and what three fingers do. Dismissed by
/// "Got it", the first drag or the first three-finger gesture.
struct PointerCoachMark: View {
    let onDismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
        // VG-002 (build 37): "Got it" sits at the top of the card, so it is
        // on screen however tall the text grows; the tips scroll under it
        // when they don't fit (iPhone landscape at AX3), and their type is
        // capped at AX1.
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
            Button("Got it", action: onDismiss)
                .buttonStyle(.ph(.secondary, size: .small))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier("ph.trackpad.coach.gotIt")
            ViewThatFits(in: .vertical) {
                tips
                ScrollView { tips }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(PixelHandTheme.Space.lg)
        .frame(maxWidth: 320)
        .background(shape.fill(PixelHandTheme.Brand.screenRaised))
        .overlay(shape.strokeBorder(PixelHandTheme.Brand.tileStroke, lineWidth: PixelHandTheme.Stroke.hairline))
        .accessibilityElement(children: .contain)
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: PixelHandTheme.Space.md) {
            row(PixelGlyphs.pointer, GestureCopy.dragHint)
            row(PixelGlyphs.missionControl, GestureCopy.threeFingerHint)
        }
    }

    private func row(_ glyph: GlyphBitmap, _ text: String) -> some View {
        HStack(alignment: .top, spacing: PixelHandTheme.Space.md) {
            PHGlyph(glyph: glyph, pitch: 2, stepsWithType: true)
                .foregroundStyle(PixelHandTheme.Brand.phosphor)
                .padding(.top, 1)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("Caption pills") {
    VStack(alignment: .leading, spacing: 12) {
        PointerCaptionPill(caption: .caption(for: .idle(scrollMode: false)))
        PointerCaptionPill(caption: .caption(for: .dragging))
        PointerCaptionPill(caption: .caption(for: .dragLocked))
        PointerCaptionPill(caption: .caption(for: .system(.swipe(.up))))
    }
    .padding(24)
    .background(PixelHandTheme.Brand.screen)
    .pixelOnNavy()
}

#Preview("Click strip and coach mark") {
    PixelSurface {
        VStack(spacing: 0) {
            PointerCoachMark {}
                .padding(16)
                .frame(maxHeight: .infinity)
            ClickStrip(scrollMode: .constant(false), onClick: {}, onRightClick: {}, onDoubleClick: {}, onLocate: {})
        }
    }
    .frame(height: 520)
    .padding(16)
    .background(.phCanvas)
}
