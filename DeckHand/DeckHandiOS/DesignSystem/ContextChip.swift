//
//  ContextChip.swift
//  DeckHandiOS – Design system
//
//  One action in the context strip: optional glyph, label and chord in mono.
//  Minimum 44 pt. Kinds: standard, dialog button, the dialog's default
//  button (cobalt with a 2 pt ring) and an AI proposal (dashed outline).
//  Running a chip gives the press state and a haptic only; no dot row under
//  it (OR-02). A refusal tints the outline danger (`deliveryReceipt`). Spec: `02-Design-System.md` §7, board
//  "Components" (`.chip`).
//

import SwiftUI

struct ContextChip: View {
    enum Kind {
        case standard
        case dialog
        case defaultAction
        case suggestion
    }

    let title: String
    var glyph: GlyphBitmap?
    var chord: String?
    var kind: Kind = .standard
    var delivery: DeliveryState = .idle
    /// The spoken name when `title` is empty (a glyph-only chip such as a
    /// media key).
    var accessibilityTitle: String?
    /// The UI-test ID (`ph.strip.chip`; the More chip is `ph.chip.more`).
    var identifier: String = "ph.strip.chip"
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    /// Build 31 bug 11: the chord shows only with a hardware keyboard.
    @Environment(\.showsShortcutHints) private var showsShortcutHints
    /// "…, on <Mac>" once 2+ Macs are paired (`DeckKeySpeech`).
    @Environment(\.deckTargetMacName) private var targetMacName

    var body: some View {
        Button(action: action) {
            label
                .padding(.horizontal, PixelHandTheme.Space.md)
                .padding(.vertical, PixelHandTheme.Space.xs)
                .frame(minHeight: PixelHandTheme.ControlHeight.standard)
                .background(background)
                .overlay(border)
                .deliveryReceipt(delivery, cornerRadius: PixelHandTheme.Radius.chip, onAccent: kind == .defaultAction)
                .contentShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
        }
        .buttonStyle(ChipPressStyle())
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.chip)
        .padding(kind == .defaultAction ? 4 : 0)
        .accessibilityLabel(accessibilityTitle ?? title)
        .accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var label: some View {
        let stacked = typeSize.typeBand >= .large
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 6))
        layout {
            HStack(spacing: 6) {
                if let glyph {
                    PHGlyph(glyph: glyph, pitch: PixelPitch.chip, accent: kind == .defaultAction ? .white : nil)
                        .foregroundStyle(glyphColor)
                }
                if !title.isEmpty {
                    Text(title)
                        .font(.phChip)
                        .foregroundStyle(textColor)
                        .lineLimit(stacked ? 2 : 1)
                }
            }
            if let chord = ShortcutHints.chord(chord, hardwareKeyboard: showsShortcutHints) {
                Text(chord)
                    .font(.phChord)
                    .foregroundStyle(kind == .defaultAction ? Color.white.opacity(0.7) : PixelHandTheme.ink3)
            }
        }
    }

    private var textColor: Color {
        switch kind {
        case .defaultAction: .white
        case .suggestion: PixelHandTheme.accentInk
        default: PixelHandTheme.ink
        }
    }

    private var glyphColor: Color {
        switch kind {
        case .defaultAction: .white
        case .suggestion: PixelHandTheme.accentInk
        default: PixelHandTheme.accent
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous)
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .standard, .dialog:
            shape.fill(PixelHandTheme.raised)
                .shadow(color: scheme == .dark ? .clear : PixelHandTheme.Brand.screen.opacity(0.06), radius: 1, y: 1)
        case .defaultAction:
            shape.fill(PixelHandTheme.accent)
        case .suggestion:
            Color.clear
        }
    }

    @ViewBuilder
    private var border: some View {
        switch kind {
        case .standard, .dialog:
            shape.strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline)
        case .defaultAction:
            // 2 pt of canvas, then a 2 pt ring of accent at 55 %.
            RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip + 4, style: .continuous)
                .strokeBorder(PixelHandTheme.accent.opacity(0.55), lineWidth: 2)
                .padding(-4)
        case .suggestion:
            shape.strokeBorder(PixelHandTheme.accent.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

/// Whether shortcut hints (the chips' chords, the header's ⌘K) show:
/// only with a hardware keyboard, attached or the Mac's driving the iPad
/// (build 31 bug 11). The shell sets it from `TypePanelModel`.
private struct ShowsShortcutHintsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var showsShortcutHints: Bool {
        get { self[ShowsShortcutHintsKey.self] }
        set { self[ShowsShortcutHintsKey.self] = newValue }
    }
}

/// The Mac that deck keys and context chips name in their spoken value,
/// "…, on Studio": set by the shell from `DeckKeySpeech.targetMacName`,
/// `nil` with a single Mac.
private struct DeckTargetMacNameKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var deckTargetMacName: String? {
        get { self[DeckTargetMacNameKey.self] }
        set { self[DeckTargetMacNameKey.self] = newValue }
    }
}

/// Press feedback shared by chips and keys: a quick dim, no movement under
/// Reduce Motion.
struct ChipPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(PixelHandMotion.quick, value: configuration.isPressed)
    }
}

#Preview("Chips") {
    ScrollView(.horizontal) {
        HStack(spacing: 8) {
            ContextChip(title: "Save", chord: "↩", kind: .defaultAction) {}
            ContextChip(title: "Cancel", chord: "esc", kind: .dialog) {}
            ContextChip(title: "Build", glyph: PixelGlyphs.build, chord: "⌘B", delivery: .confirmed) {}
            ContextChip(title: "Run", glyph: PixelGlyphs.run, chord: "⌘R", delivery: .sending) {}
            ContextChip(title: "Quit", glyph: PixelGlyphs.close, chord: "⌘Q", delivery: .failed) {}
            ContextChip(title: "Suggest", glyph: PixelGlyphs.ask, kind: .suggestion) {}
        }
        .padding(16)
    }
    .background(.phCanvas)
}
