//
//  DeckKeyButton.swift
//  DeckHandiOS – Deck
//
//  One deck key (UX-020): the design system's `DeckKey` (or `DeckKeyRow`
//  at AX3+) drawn from a stored `PixelHandCore.DeckKey`. Glyph from the
//  9 × 9 set, the user's 8 × 8 drawing or the app's real icon; the chord;
//  the "Asks first" mark for Ask before running (build 38, VG-012); the
//  delivery receipt from the Mac. In edit mode it shows the dotted outline and the remove badge,
//  and a tap opens the inspector instead of running.
//

import PixelHandCore
import SwiftUI
import UIKit

/// The palette tokens a key can be tinted with (`KeyAppearance.tint`).
enum DeckKeyTint: String, CaseIterable, Identifiable {
    case accent
    case navy
    case mint
    case violet
    case glow

    var id: String { rawValue }

    init(token: String?) {
        self = token.flatMap(DeckKeyTint.init(rawValue:)) ?? .accent
    }

    /// `nil` for the default, so the stored deck stays small.
    var token: String? { self == .accent ? nil : rawValue }

    var title: String {
        switch self {
        case .accent: "Cobalt"
        case .navy: "Navy"
        case .mint: "Mint"
        case .violet: "Violet"
        case .glow: "Glow"
        }
    }

    var swatch: Color {
        switch self {
        case .accent: PixelHandTheme.Brand.cobalt
        case .navy: PixelHandTheme.Brand.screen
        case .mint: PixelHandTheme.Brand.mint
        case .violet: PixelHandTheme.Brand.pixelViolet
        case .glow: PixelHandTheme.Brand.glow
        }
    }

    /// The glyph colour on a light key; `nil` keeps the design default.
    var glyphColor: Color? {
        switch self {
        case .accent, .navy: nil
        case .mint: PixelHandTheme.Brand.mint
        case .violet: PixelHandTheme.Brand.pixelViolet
        case .glow: PixelHandTheme.Brand.glow
        }
    }
}

enum DeckAppIcons {
    /// The Mac app's icon, from the installed-apps list.
    static func image(for bundleID: String, in apps: [String: InstalledAppInfo]) -> Image? {
        guard let app = apps[bundleID], let image = AppIconImages.image(for: app) else { return nil }
        return Image(uiImage: image)
    }
}

/// The Mac display height a Scroll up / Scroll down key moves a third of
/// (build 33 fixes, `DeckScrollKeys.visibleHeight`); `nil` until the Mac
/// lists its displays.
private struct DeckScrollHeightKey: EnvironmentKey {
    static let defaultValue: Double? = nil
}

extension EnvironmentValues {
    var deckScrollHeight: Double? {
        get { self[DeckScrollHeightKey.self] }
        set { self[DeckScrollHeightKey.self] = newValue }
    }
}

/// What a key looks like, resolved once for the button and the inspector.
struct DeckKeyFace {
    let title: String
    let glyph: GlyphBitmap
    let icon: Image?
    let chord: String?
    let kind: DeckKey.Kind
    let tint: Color?

    /// `caption` is the key's menu when another key on the page reads the
    /// same (`ShortcutLabel`, 08-Deck-Rethink §4): it goes under the name,
    /// before the chord.
    init(key: PixelHandCore.DeckKey, apps: [String: InstalledAppInfo], editing: Bool = false, caption: String? = nil) {
        // Imported keys read without their menu path (§4); a key the user
        // named keeps its name.
        title = ShortcutRanking.isHandMade(key) ? key.label : ShortcutLabel.title(key.label, appName: nil)
        let chordText = key.action.chordText
        if let caption, !caption.isEmpty {
            chord = chordText.map { "\(caption) · \($0)" } ?? caption
        } else {
            chord = chordText
        }
        let tintToken = DeckKeyTint(token: key.appearance.tint)
        tint = tintToken.glyphColor
        switch DeckGlyphs.resolveForDisplay(key) {
        case let .pixel(bitmap):
            glyph = bitmap
            icon = nil
        case let .appIcon(bundleID):
            glyph = PixelGlyphs.mac
            icon = DeckAppIcons.image(for: bundleID, in: apps)
        }
        // Build 38 (VG-012): the navy face is the Navy colour only. Mac
        // actions (Mission Control, Show Desktop) were navy on their own
        // while Lock Screen and Spotlight stayed white, with no reason a
        // person could see.
        if editing {
            kind = .editing
        } else if DeckKeyFacePlan.usesSystemFace(tint: tintToken.token) {
            kind = .system
        } else {
            kind = .standard
        }
    }
}

struct DeckKeyButton: View {
    let key: PixelHandCore.DeckKey
    let sender: TrackpadSender
    let apps: [String: InstalledAppInfo]
    /// From the grid (`DeckGrid.keySize`); ignored for rows.
    let size: CGFloat
    let asRow: Bool
    let isEditing: Bool
    /// Edit mode: the dotted key's tap.
    var onEdit: () -> Void = {}
    /// Edit mode: the remove badge; `nil` hides it.
    var onRemove: (() -> Void)?
    /// The menu, when another key on the page has the same name.
    var caption: String?

    @State private var tracker = DeliveryTracker()
    @State private var isConfirming = false
    /// Build 33 fixes: a Scroll up / Scroll down key scrolls while held.
    @Environment(\.deckScrollHeight) private var scrollHeight
    @GestureState private var isHeld = false
    @State private var scroller: DeckScrollRepeater?
    /// A hold just ran, so the button's own tap on lift adds nothing.
    @State private var heldRecently = false

    private var press: DeckKeyPress { DeckScrollKeys.press(for: key, editing: isEditing) }

    var body: some View {
        let face = DeckKeyFace(key: key, apps: apps, editing: isEditing, caption: caption)
        let holds = press != .tap
        // A held key shows no chord: its Page Up / Page Down is only the
        // fallback for places that can't hold.
        let chord = holds ? nil : face.chord
        Group {
            if asRow {
                // Build 38 (VG-013): the AX3–AX5 row carries the Asks first
                // mark and, in edit mode, its remove button, like the key.
                DeckKeyRow(
                    title: face.title,
                    glyph: face.glyph,
                    chord: chord,
                    asksFirst: key.asksFirst,
                    delivery: tracker.state,
                    icon: face.icon,
                    tint: face.tint,
                    onRemove: isEditing ? onRemove : nil,
                    action: tap
                )
                    .overlay {
                        if isEditing {
                            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.key, style: .continuous)
                                .strokeBorder(PixelHandTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                                .allowsHitTesting(false)
                        }
                    }
            } else {
                DeckKey(
                    title: face.title,
                    glyph: face.glyph,
                    chord: chord,
                    size: size,
                    kind: face.kind,
                    asksFirst: key.asksFirst,
                    delivery: tracker.state,
                    icon: face.icon,
                    tint: face.tint,
                    onRemove: isEditing ? onRemove : nil,
                    action: tap
                )
            }
        }
        // Touch-down starts scrolling, lift (or a cancelled touch) stops
        // it; the gesture state resets on cancel, so the Mac never keeps
        // scrolling after the finger has gone.
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isHeld) { _, state, _ in state = true },
            including: holds ? .all : .subviews
        )
        .onChange(of: isHeld) { _, held in
            held ? startScrolling() : stopScrolling()
        }
        .onDisappear { scroller?.end() }
        .accessibilityHint(isEditing ? "Opens the key’s settings" : scrollHint ?? key.action.summary())
        // Build 38 (VG-015): an opaque sheet with Cancel and a cobalt Run,
        // not the system's translucent popover. A key that types says
        // where the text goes (OT-8).
        .sheet(isPresented: $isConfirming) {
            KeyRunConfirmSheet(
                title: "Run “\(key.label)”?",
                message: KeyRunConfirmation.message(for: key.action, appName: { apps[$0]?.displayName }, frontApp: TypingTarget.shared.frontApp),
                onRun: run
            )
        }
    }

    private var scrollHint: String? {
        if case let .hold(direction) = press { return DeckScrollKeys.hint(direction) }
        return nil
    }

    private func tap() {
        if isEditing {
            onEdit()
        } else if case let .hold(direction) = press {
            // The hold already scrolled; only an activate with no touch
            // (VoiceOver, Full Keyboard Access) runs one press here.
            guard !heldRecently else { return }
            GestureHaptic.light.trigger()
            repeater().pressOnce(direction, visibleHeight: scrollHeight)
            NowHabitStore.shared.recordPress(keyID: key.id, bundleID: nil)
        } else if key.action.asksQuestions {
            // "Ask me" (§6): the sheet asks, names where the answer goes,
            // and is the confirmation; Cancel sends nothing.
            runAskingFirst()
        } else if key.asksFirst {
            isConfirming = true
        } else {
            run()
        }
    }

    private func run() {
        GestureHaptic.light.trigger()
        recordPress()
        let action = key.action
        let sender = sender
        Task { @MainActor in
            await DeliveryTracker.run($tracker) { await sender.sendConfirmed(action) }
        }
    }

    private func runAskingFirst() {
        GestureHaptic.light.trigger()
        let key = key
        let sender = sender
        let apps = apps
        Task { @MainActor in
            let outcome = await ActionRunner.run(
                key.action,
                title: key.label,
                confirm: key.confirm,
                asker: AskMePresenter.shared,
                sender: sender,
                appName: { apps[$0]?.displayName },
                frontApp: TypingTarget.shared.frontApp
            )
            if case let .sent(delivery) = outcome {
                recordPress()
                await DeliveryTracker.run($tracker) { delivery }
            }
        }
    }

    // MARK: Scroll keys (build 33 fixes)

    private func repeater() -> DeckScrollRepeater {
        if let scroller { return scroller }
        let sender = sender
        let made = DeckScrollRepeater { message in
            guard case let .input(.mouseScroll(dx: _, dy: dy, phase: phase)) = message else { return }
            await sender.sendDeckScroll(dy: dy, phase: phase)
        }
        scroller = made
        return made
    }

    private func startScrolling() {
        guard case let .hold(direction) = press else { return }
        heldRecently = true
        GestureHaptic.light.trigger()
        repeater().begin(direction, visibleHeight: scrollHeight)
        NowHabitStore.shared.recordPress(keyID: key.id, bundleID: nil)
    }

    private func stopScrolling() {
        scroller?.end()
        // The button's tap comes on the same lift; let it see the hold,
        // then forget it.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            heldRecently = false
        }
    }

    /// Counts the press for the essentials ranking (08-Deck-Rethink §3),
    /// on this device only, under the app the key works in. An Action
    /// counts under the one app its steps work in (§6: used Actions come
    /// first).
    private func recordPress() {
        switch key.action {
        case let .appShortcut(bundleID, _), let .menuCommand(bundleID, _):
            ShortcutStore.shared.recordPress(bundleID: bundleID, keyID: key.id)
        case .sequence:
            if let bundleID = ActionRunner.usageBundleID(for: key.action) {
                ShortcutStore.shared.recordPress(bundleID: bundleID, keyID: key.id)
            }
        default:
            // Keys that work anywhere still teach the Now page (§7).
            NowHabitStore.shared.recordPress(keyID: key.id, bundleID: nil)
        }
    }
}
