//
//  DeckKeyButton.swift
//  DeckHandiOS – Deck
//
//  One deck key (UX-020): the design system's `DeckKey` (or `DeckKeyRow`
//  at AX3+) drawn from a stored `PixelHandCore.DeckKey`. Glyph from the
//  9 × 9 set, the user's 8 × 8 drawing or the app's real icon; the chord;
//  the "?" corner for Ask before running; the delivery dots from the Mac's
//  receipt. In edit mode it shows the dotted outline and the remove badge,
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
        guard let data = apps[bundleID]?.iconData, let image = UIImage(data: data) else { return nil }
        return Image(uiImage: image)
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
        if editing {
            kind = .editing
        } else if tintToken == .navy {
            kind = .system
        } else if case .system = key.action, key.appearance.tint == nil {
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

    var body: some View {
        let face = DeckKeyFace(key: key, apps: apps, editing: isEditing, caption: caption)
        Group {
            if asRow {
                DeckKeyRow(title: face.title, glyph: face.glyph, chord: face.chord, delivery: tracker.state, icon: face.icon, tint: face.tint, action: tap)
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
                    chord: face.chord,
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
        .accessibilityHint(isEditing ? "Opens the key’s settings" : key.action.summary())
        .confirmationDialog("Run “\(key.label)”?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Run") { run() }
            Button("Cancel", role: .cancel) {}
        } message: {
            // A key that types says where the text goes (OT-8).
            Text(KeyRunConfirmation.message(for: key.action, appName: { apps[$0]?.displayName }, frontApp: TypingTarget.shared.frontApp))
        }
    }

    private func tap() {
        if isEditing {
            onEdit()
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
