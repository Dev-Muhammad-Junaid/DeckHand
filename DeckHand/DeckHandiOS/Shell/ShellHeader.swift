//
//  ShellHeader.swift
//  DeckHandiOS – Shell
//
//  The control surface's header (56 pt): the Mac pill with its link badge,
//  then glass circles for the floating screen, capture and More. Disconnect
//  lives in More, away from the primary actions; the session id is no
//  longer shown. Board: `.hdr2`. (UX-003 shell, the basis of UX-008.)
//
//  Build 18 QA: when the circles don't fit beside a readable Mac pill they
//  fold into More (`ShellHeaderPlan`: first all but capture, then capture
//  too; at the Huge type band always), the pill truncates its name at the
//  tail, and in a Stage Manager window the row starts after the window
//  controls. The classic layout is a DEBUG-only item.
//
//  On iPad (UX-007) the header also carries the layout presets, and on
//  wide windows the compact ⌘K button for Ask between them and capture
//  (OT-18: it replaced the wide "Tell <Mac>…" field). In the iPhone
//  landscape rail it sits on top of the deck column without padding or the
//  screen button (the rail has the Screen tab).
//
//  Layout A + C (`08-Deck-Rethink.md` §8): no sidebar button any more (the
//  edge handles open the panels). The ⌘K button reads "✦ Ask". A tap on
//  the Mac pill opens the Macs sidebar where the window has one (the shell
//  decides, `MacPillTap`), else My Macs. With two or more Macs in reach a
//  sideways swipe on the pill switches to the next or previous Mac: a
//  light haptic, the name slides the way the finger went, and VoiceOver
//  gets "Next Mac" and "Previous Mac". With one Mac the pill doesn't swipe
//  and shows no chevron (`MacPillSwitchPlan`).
//

import PixelHandCore
import SwiftUI

struct ShellHeader: View {
    let peerName: String
    let subtitle: String
    let isLive: Bool
    let isLocked: Bool
    let link: LinkKind?
    let isMirrorActive: Bool
    let isCaptureBusy: Bool
    let onToggleMirror: () -> Void
    let onFullScreen: () -> Void
    let onRegion: () -> Void
    let onWindow: () -> Void
    let onOCR: () -> Void
    let onPrimaryCapture: () -> Void
    /// Tap on the Mac pill: the Macs sidebar where the window has one, else
    /// My Macs (the shell picks, `MacPillTap`). Swiping the pill sideways
    /// switches Macs when two or more are in reach (`MacPillSwitchPlan`).
    let onMacs: () -> Void
    let onSettings: () -> Void
    let onDisconnect: () -> Void
    /// iPad: the layout presets (UX-007).
    var presets: Binding<LayoutPreset>?
    /// Wide: the compact ⌘K button for Ask (OT-18; was the wide field).
    var onAsk: (() -> Void)?
    /// What the ⌘K button shows: idle, Ask open in the column, or lit
    /// while Ask's field has focus.
    var askState: HeaderAskButton.State = .idle
    /// Whether the pill's tap opens the Macs sidebar (for its hint).
    var pillOpensSidebar = false
    var showsMirrorToggle = true
    var horizontalPadding: CGFloat = PixelHandTheme.Space.lg

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.entitlements) private var entitlements
    @EnvironmentObject private var settings: DeckHandSettings
    @State private var swipeOffset: CGFloat = 0
    /// Which way the pill's name slides on the next Mac change.
    @State private var nameSlide: MacPillSwitchPlan.Slide?
    /// The header's measured width, for `ShellHeaderPlan`.
    @State private var width: CGFloat = 0
    /// Stage Manager's window controls (iPadOS 26), measured by
    /// `WindowControlsInset`; the header starts after them (VQ-080).
    @State private var windowControlsInset: CGFloat = 0
    /// Bumped by More › Send and Inbox while the send circle is folded.
    @State private var transferRequest = 0
    @State private var lockedFeature: LockedFeature?

    /// The optional circles beside the pill (More is always there).
    private var circleCount: Int {
        (showsMirrorToggle ? 1 : 0) + 1 /* capture */ + 1 /* send */
    }

    /// Room the presets and the Ask circle take in the row.
    private var reservedWidth: Double {
        (presets == nil ? 0 : 168) + (onAsk == nil ? 0 : HeaderAskButton.reservedWidth) + (linkBadge == nil ? 0 : 72)
    }

    /// Two or more Macs in reach: the pill swipes (layout C).
    private var pillSwitches: Bool {
        MacSwitcher.shared.pillSwitches
    }

    /// Which circles stay in the row; the rest fold into More (VQ-032,
    /// VQ-065, VQ-081). Before the first measure, everything shows.
    private var actions: ShellHeaderPlan.Actions {
        guard width > 0 else { return .full }
        return ShellHeaderPlan.actions(
            width: Double(width - windowControlsInset),
            horizontalPadding: Double(horizontalPadding),
            circles: circleCount,
            reserved: reservedWidth,
            band: typeSize.typeBand
        )
    }

    var body: some View {
        let fit = self.actions
        let switches = pillSwitches
        HStack(spacing: PixelHandTheme.Space.sm) {
            ZStack(alignment: .leading) {
                MacPill(
                    name: peerName,
                    subtitle: subtitle,
                    status: isLocked ? .locked : (isLive ? .online : .offline),
                    nameLines: ShellHeaderPlan.pillNameLines(band: typeSize.typeBand),
                    action: onMacs,
                    showsChevron: false
                )
                .accessibilityHint(MacPillSwitchPlan.hint(canSwitch: switches, opensSidebar: pillOpensSidebar))
                .modifier(PillSwitchActions(isEnabled: switches, onStep: switchMac))
                .accessibilityIdentifier("ph.header.macPill")
                // A switch slides the name the way the finger went.
                .id(peerName)
                .transition(nameTransition)
            }
            .animation(PixelHandMotion.reduced(PixelHandMotion.spring, reduceMotion: reduceMotion), value: peerName)
            // The slide is spent once the name has changed; a change from
            // elsewhere (the sidebar, ⌘1–⌘4) just fades.
            .onChange(of: peerName) { _, _ in nameSlide = nil }
            .offset(x: swipeOffset)
            .simultaneousGesture(pillSwipe, including: switches ? .all : .subviews)
            .layoutPriority(1)
            if fit == .full, let badge = linkBadge {
                LinkBadge(kind: badge)
            }
            // OT-18: the pill and its badge lead; everything else is one
            // trailing cluster (presets, ⌘K, the circles, More) on one 8 pt
            // rhythm, so nothing floats in the middle of the row.
            Spacer(minLength: 0)
            if fit == .full, let presets {
                LayoutPresetPicker(selection: presets)
            }
            if fit == .full, let onAsk {
                AskShortcutButton(macName: peerName, state: askState, action: onAsk)
            }
            if fit == .full {
                if showsMirrorToggle {
                    GlassCircleButton(
                        glyph: PixelGlyphs.pictureInPicture,
                        label: isMirrorActive ? "Hide the Mac’s screen" : "Show the Mac’s screen",
                        isOn: isMirrorActive,
                        action: onToggleMirror
                    )
                    .accessibilityIdentifier("ph.header.screen")
                    .requiresPro(.mirror, badge: .circle(.bottomTrailing))
                }
            }
            if fit <= .captureAndMore {
                captureMenu
            }
            if fit == .full {
                TransferHeaderButton() // Sharing lane: Send and Inbox (S2)
            }
            moreMenu(folded: fit)
        }
        .padding(.leading, horizontalPadding + windowControlsInset)
        .padding(.trailing, horizontalPadding)
        .frame(minHeight: PixelHandTheme.ControlHeight.dock)
        // Build 22: its full height in every layout, so the AX3 two-line
        // pill isn't squeezed and the banner below can't ride up over it.
        .fixedSize(horizontal: false, vertical: true)
        .phGlassGroup()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background { WindowControlsInset(inset: $windowControlsInset) }
        .background {
            // Folded: the send sheet and its alerts still live here.
            if fit != .full {
                TransferHeaderButton(openRequest: transferRequest)
                    .hidden()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .sheet(item: $lockedFeature) { locked in
            PaywallView(reason: .feature(locked.feature))
        }
    }

    /// The pill swipe (layout C; only attached with two or more Macs):
    /// follows the finger a little with resistance, springs back, and past
    /// 40 pt switches to the next (swipe left) or previous Mac, wrapping.
    private var pillSwipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                swipeOffset = CGFloat(MacPillSwitchPlan.followOffset(
                    translationX: Double(value.translation.width),
                    translationY: Double(value.translation.height),
                    canSwitch: pillSwitches,
                    reduceMotion: reduceMotion
                ))
            }
            .onEnded { value in
                withAnimation(PixelHandMotion.reduced(PixelHandMotion.spring, reduceMotion: reduceMotion)) {
                    swipeOffset = 0
                }
                if let step = MacPillSwitchPlan.step(
                    translationX: Double(value.translation.width),
                    translationY: Double(value.translation.height)
                ) {
                    switchMac(step)
                }
            }
    }

    /// Next (1) or previous (-1) Mac, from the swipe or VoiceOver.
    private func switchMac(_ step: Int) {
        guard pillSwitches else { return }
        nameSlide = MacPillSwitchPlan.slide(step: step)
        if MacSwitcher.shared.pillStep(by: step) {
            GestureHaptic.light.trigger()
        }
    }

    /// The pill's name change: slides 24 pt the way the finger went with a
    /// fade, or just fades under Reduce Motion or without a swipe.
    private var nameTransition: AnyTransition {
        guard !reduceMotion, let nameSlide else { return .opacity }
        let travel: CGFloat = 24
        let enter: CGFloat = nameSlide == .towardLeading ? travel : -travel
        return .asymmetric(
            insertion: .offset(x: enter).combined(with: .opacity),
            removal: .offset(x: -enter).combined(with: .opacity)
        )
    }

    /// Quiet on plain Wi-Fi: only cable and VPN get a badge.
    private var linkBadge: LinkBadge.Kind? {
        switch link {
        case .wired, .ethernet: .wired
        case .tunnel: .vpn
        default: nil
        }
    }

    /// Tap runs the default capture (Settings › Capture button); touch and
    /// hold offers every mode, the default first and named as the tap's
    /// (VQ-052).
    private var captureMenu: some View {
        Menu {
            Section("Tap takes \(settings.defaultCapture.label.lowercased())") {
                captureButton(settings.defaultCapture)
            }
            Section {
                ForEach(DefaultCapture.allCases.filter { $0 != settings.defaultCapture }) { mode in
                    captureButton(mode)
                }
                Button("Read text", action: onOCR)
            }
        } label: {
            Group {
                if isCaptureBusy {
                    DotWave(pitch: 3, label: "Capturing")
                } else {
                    PHGlyph(glyph: PixelGlyphs.capture, pitch: PixelPitch.header)
                        .foregroundStyle(PixelHandTheme.ink)
                }
            }
            .frame(width: PixelHandTheme.ControlHeight.standard, height: PixelHandTheme.ControlHeight.standard)
            .phGlass(in: Circle(), interactive: true)
            .contentShape(Circle())
        } primaryAction: {
            onPrimaryCapture()
        }
        .disabled(isCaptureBusy)
        .accessibilityLabel("Capture")
        .accessibilityValue(settings.defaultCapture.label)
        .accessibilityHint("Captures \(settings.defaultCapture.label.lowercased()). Touch and hold for full screen, window, region or text.")
        .accessibilityIdentifier("ph.header.capture")
        .help("Capture: tap for \(settings.defaultCapture.label.lowercased()), touch and hold for more") // VG-020
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.standard / 2)
        .requiresPro(.capture, badge: .circle(.bottomTrailing))
    }

    private func captureButton(_ mode: DefaultCapture) -> some View {
        Button(mode.label) {
            switch mode {
            case .fullScreen: onFullScreen()
            case .region: onRegion()
            case .window: onWindow()
            }
        }
    }

    /// More: Settings first, then the circles that didn't fit, and
    /// Disconnect at the end, away from the rest. Labels never wrap
    /// (VQ-035).
    ///
    /// Build 38 (VG-032, `test04`, `test09`, `test12` at AX3): More is the
    /// only way to Settings without a hardware keyboard, and at AX3 the
    /// folded circles pushed Settings past the menu's end with no scroll
    /// cue. Settings now leads at every size, and at the Huge band the
    /// folded circles go into one submenu (`ShellMoreMenuPlan`), so the
    /// menu is Settings, that submenu and Disconnect. The ⋯ glyph means
    /// More; the sliders are Settings' glyph (VG-021).
    private func moreMenu(folded actions: ShellHeaderPlan.Actions) -> some View {
        Menu {
            // Build 36: IDs for the walks. A hidden ⌘, command is also a
            // "Settings" button (`ShellKeyCommandsView`, frame {inf, inf}),
            // and `app.buttons["Settings"]` found it first.
            Button(action: onSettings) {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("ph.header.settings")
            if actions != .full {
                if ShellMoreMenuPlan.groupsFoldedItems(band: typeSize.typeBand) {
                    Menu {
                        foldedItems(actions)
                    } label: {
                        Label(ShellMoreMenuPlan.foldedSubmenuTitle, systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("ph.header.moreActions")
                } else {
                    Section {
                        foldedItems(actions)
                    }
                }
            }
            Divider()
            Button(role: .destructive, action: onDisconnect) {
                Label("Disconnect", systemImage: "xmark.circle")
            }
            .accessibilityLabel("Disconnect from \(peerName)")
            .accessibilityIdentifier("ph.header.disconnect")
        } label: {
            PHGlyph(glyph: ShellGlyphs.more, pitch: PixelPitch.header)
                .foregroundStyle(PixelHandTheme.ink)
                .frame(width: PixelHandTheme.ControlHeight.standard, height: PixelHandTheme.ControlHeight.standard)
                .phGlass(in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("More")
        .accessibilityHint("Settings, disconnect, and what doesn’t fit in the header")
        .accessibilityIdentifier("ph.header.more")
        .help("More")
        .accessibilityShowsLargeContentViewer {
            Label { Text("More") } icon: { PHGlyph(glyph: ShellGlyphs.more, pitch: PixelPitch.chip) }
        }
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.standard / 2)
    }

    /// The circles that didn't fit in the row, as menu items.
    @ViewBuilder
    private func foldedItems(_ actions: ShellHeaderPlan.Actions) -> some View {
        if showsMirrorToggle {
            lockable(.mirror) {
                Button(action: onToggleMirror) {
                    Label(isMirrorActive ? "Hide screen" : "Show screen", systemImage: "rectangle.inset.topright.filled")
                }
            }
        }
        if actions == .moreOnly {
            lockable(.capture) {
                Menu {
                    Button("Full screen", action: onFullScreen)
                    Button("Region", action: onRegion)
                    Button("Window", action: onWindow)
                    Button("Read text", action: onOCR)
                } label: {
                    Label("Capture", systemImage: "camera.viewfinder")
                }
            }
        }
        lockable(.sharing) {
            Button {
                transferRequest += 1
            } label: {
                Label("Send and Inbox", systemImage: "paperplane")
            }
        }
        if let onAsk {
            Button(action: onAsk) {
                Label("Ask", systemImage: "text.magnifyingglass")
            }
        }
        if let presets {
            Picker(selection: presets) {
                ForEach(LayoutPreset.allCases, id: \.self) { preset in
                    Text(preset.title).tag(preset)
                }
            } label: {
                Label("Layout", systemImage: "rectangle.split.2x1")
            }
        }
    }

    /// A folded item for a Pro feature: as is when unlocked, otherwise a
    /// "· Pro" item that opens the paywall for it.
    @ViewBuilder
    private func lockable<Content: View>(_ feature: ProFeature, @ViewBuilder content: () -> Content) -> some View {
        if entitlements.allows(feature) {
            content()
        } else {
            Button {
                lockedFeature = LockedFeature(feature: feature)
            } label: {
                Label("\(SubscriptionCopy.title(feature)) · Pro", systemImage: "lock")
            }
        }
    }
}

/// "Next Mac" and "Previous Mac" on the pill for VoiceOver, only with two
/// or more Macs in reach.
private struct PillSwitchActions: ViewModifier {
    let isEnabled: Bool
    let onStep: (Int) -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .accessibilityAction(named: Text(MacPillSwitchPlan.nextActionName)) { onStep(1) }
                .accessibilityAction(named: Text(MacPillSwitchPlan.previousActionName)) { onStep(-1) }
        } else {
            content
        }
    }
}

/// A Pro feature the folded More menu opens the paywall for.
private struct LockedFeature: Identifiable {
    let feature: ProFeature
    var id: String { feature.rawValue }
}
