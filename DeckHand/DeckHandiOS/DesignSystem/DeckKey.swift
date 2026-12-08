//
//  DeckKey.swift
//  DeckHandiOS – Design system
//
//  A deck key: square at the grid's whole-point key size, glyph at pitch 3,
//  a two-line label and the chord. Running a key gives the press state and a
//  haptic only; no dot row (owner's glyph rule). A refusal tints the outline
//  danger (`deliveryReceipt`). Kinds: standard,
//  system (navy), ghost (AI proposal, dashed, 75 % content) and editing
//  (dotted outline with a red remove badge). Ask-first keys show the Ask
//  mark, with "Asks first" on wide keys (build 38, VG-012).
//  At AX3+ the deck uses `DeckKeyRow` instead.
//  Spec: `02-Design-System.md` §7, board `.key` / `.gkey`, `07-Polish-Spec.md` §6.
//

import SwiftUI

struct DeckKey: View {
    enum Kind {
        case standard
        case system
        case ghost
        case editing
    }

    let title: String
    let glyph: GlyphBitmap
    var chord: String?
    /// Side in points, from `LayoutMetrics.deckGrid.keySize`.
    var size: CGFloat = 83
    var kind: Kind = .standard
    var asksFirst = false
    var delivery: DeliveryState = .idle
    /// A real app icon drawn instead of the glyph (launch keys). Deck UI lane.
    var icon: Image?
    /// The glyph's colour from the key's palette token; `nil` = accent.
    var tint: Color?
    var onRemove: (() -> Void)?
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    /// "…, on <Mac>" once 2+ Macs are paired (`DeckKeySpeech`).
    @Environment(\.deckTargetMacName) private var targetMacName

    var body: some View {
        Button(action: action) {
            ZStack {
                background
                // Build 38 (VG-010): the label gets its two lines first. The
                // chord gives way (smaller, then gone) before the label is
                // cut, so "Lock Screen" and "Mission Control" read whole.
                ViewThatFits(in: .vertical) {
                    face(chord: chord, chordFont: .system(.caption2, design: .monospaced).weight(.medium))
                    face(chord: chord, chordFont: .system(size: 9, weight: .medium, design: .monospaced))
                    face(chord: nil, chordFont: nil)
                }
                .padding(.horizontal, 6)
                .padding(.top, asksFirst ? 10 : 0)
                .opacity(kind == .ghost ? 0.75 : 1)

                if asksFirst {
                    // VG-012: the spec'd Ask mark with its words, not a
                    // bare blue "?" (the words on keys wide enough).
                    AsksFirstMark(showsWords: DeckKeyFacePlan.showsAsksFirstWords(keySize: Double(size)), onNavy: kind == .system)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 5)
                        .padding(.trailing, 6)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: size, height: size)
            .deliveryReceipt(delivery, cornerRadius: PixelHandTheme.Radius.key)
            .contentShape(shape)
        }
        .buttonStyle(ChipPressStyle())
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
        .overlay(alignment: .topLeading) {
            if kind == .editing, let onRemove {
                // VG-042: a red badge with the pixel close glyph and a 44 pt
                // target (it was small, grey and low contrast).
                RemoveKeyBadge(title: title, action: onRemove)
                    .offset(x: -18, y: -18)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title + (asksFirst ? ", asks first" : ""))
        .accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))
        .accessibilityActions {
            if kind == .editing, let onRemove {
                Button("Remove \(title)", action: onRemove)
            }
        }
        .accessibilityIdentifier("ph.deck.key")
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PixelHandTheme.Radius.key, style: .continuous)
    }

    /// The glyph (or icon), the label on up to two lines, and the chord.
    private func face(chord: String?, chordFont: Font?) -> some View {
        VStack(spacing: PixelHandTheme.Space.xs) {
            if let icon {
                icon.resizable().interpolation(.high).scaledToFit()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
            } else {
                PHGlyph(glyph: glyph, pitch: PixelPitch.key)
                    .foregroundStyle(kind == .system ? PixelHandTheme.Brand.mist : (tint ?? PixelHandTheme.accent))
            }
            Text(title)
                .font(.phKeyLabel)
                .foregroundStyle(kind == .system ? .white : PixelHandTheme.ink)
                .lineLimit(DeckKeyFacePlan.labelLines)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            if let chord, let chordFont {
                Text(chord)
                    .font(chordFont)
                    .foregroundStyle(kind == .system ? Color.white.opacity(0.55) : PixelHandTheme.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(CGFloat(DeckKeyFacePlan.chordMinimumScale))
            }
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .standard, .editing:
            shape.fill(PixelHandTheme.raised)
                .overlay(shape.strokeBorder(PixelHandTheme.hairline, lineWidth: PixelHandTheme.Stroke.hairline))
                .shadow(color: scheme == .dark ? .clear : PixelHandTheme.Brand.screen.opacity(0.06), radius: 1, y: 1)
                .overlay {
                    if kind == .editing {
                        shape.strokeBorder(PixelHandTheme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
        case .system:
            shape.fill(PixelHandTheme.Brand.screenGradient)
        case .ghost:
            shape.strokeBorder(PixelHandTheme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

/// The deck at AX3–AX5: a row with the glyph at pitch 3, the label on up
/// to two lines with the chord under it, at least 64 pt tall.
///
/// Build 38 (VG-013): the chord sat trailing and took half the row at AX3
/// ("3 steps"), so the label broke a word per line and was cut mid-word.
/// The chord now goes under the label, the label shrinks a little before
/// it would break a word, and the row carries the Asks first mark and,
/// in edit mode, its remove button.
struct DeckKeyRow: View {
    let title: String
    let glyph: GlyphBitmap
    var chord: String?
    var asksFirst = false
    var delivery: DeliveryState = .idle
    /// A real app icon drawn instead of the glyph. Deck UI lane.
    var icon: Image?
    var tint: Color?
    /// Edit mode: the remove button at the row's end; `nil` hides it.
    var onRemove: (() -> Void)?
    let action: () -> Void

    /// "…, on <Mac>" once 2+ Macs are paired (`DeckKeySpeech`).
    @Environment(\.deckTargetMacName) private var targetMacName

    var body: some View {
        // Outside edit mode the row is the button itself, so the callers'
        // labels and IDs (`ph.deck.more`) land on it as before.
        if let onRemove {
            HStack(spacing: PixelHandTheme.Space.sm) {
                rowButton
                RemoveKeyBadge(title: title, action: onRemove)
            }
        } else {
            rowButton
        }
    }

    private var rowButton: some View {
        Button(action: action) {
            HStack(spacing: PixelHandTheme.Space.md) {
                if let icon {
                    icon.resizable().interpolation(.high).scaledToFit()
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
                } else {
                    PHGlyph(glyph: glyph, pitch: PixelPitch.key)
                        .foregroundStyle(tint ?? PixelHandTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(PixelHandTheme.ink)
                        .lineLimit(DeckKeyFacePlan.labelLines)
                        .minimumScaleFactor(0.7)
                    if let chord {
                        Text(chord)
                            .font(.phChord)
                            .foregroundStyle(PixelHandTheme.ink3)
                            .lineLimit(1)
                            .minimumScaleFactor(CGFloat(DeckKeyFacePlan.chordMinimumScale))
                    }
                    if asksFirst {
                        AsksFirstMark(showsWords: true, onNavy: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, PixelHandTheme.Space.lg)
            .padding(.vertical, PixelHandTheme.Space.sm)
            .frame(minHeight: 64)
            .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.key, style: .continuous))
            .deliveryReceipt(delivery, cornerRadius: PixelHandTheme.Radius.key)
            .contentShape(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.key, style: .continuous))
        }
        .buttonStyle(ChipPressStyle())
        .phosphorFocusable(cornerRadius: PixelHandTheme.Radius.key)
        .accessibilityLabel(title + (asksFirst ? ", asks first" : ""))
        .accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))
        .accessibilityIdentifier("ph.deck.key")
    }
}

/// "Asks first" on a key (VG-012): the Ask glyph, with the words where
/// the key is wide enough. VoiceOver hears it in the key's label.
struct AsksFirstMark: View {
    var showsWords = true
    var onNavy = false

    var body: some View {
        HStack(spacing: 3) {
            PHGlyph(glyph: PixelGlyphs.ask, pitch: 1.4)
            if showsWords {
                Text(DeckKeyFacePlan.asksFirstLabel)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(onNavy ? PixelHandTheme.Brand.glow : PixelHandTheme.accent)
    }
}

/// Edit mode's remove control on a key or a row (VG-042): the pixel close
/// glyph, white on the danger colour, in a 44 pt target.
struct RemoveKeyBadge: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PHGlyph(glyph: PixelGlyphs.close, pitch: 1.4)
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(PixelHandTheme.danger, in: Circle())
                .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(title)")
        .accessibilityIdentifier("ph.deck.key.removeBadge")
    }
}

#Preview("Keys") {
    let metrics = LayoutMetrics(width: 402, height: 874)
    let grid = metrics.deckGrid
    VStack(spacing: 12) {
        HStack(spacing: grid.gutter) {
            DeckKey(title: "Build", glyph: PixelGlyphs.build, chord: "⌘B", size: grid.keySize, delivery: .confirmed) {}
            DeckKey(title: "Run", glyph: PixelGlyphs.run, chord: "⌘R", size: grid.keySize, delivery: .sending) {}
            DeckKey(title: "Clean Build", glyph: PixelGlyphs.close, chord: "⇧⌘K", size: grid.keySize, asksFirst: true) {}
            DeckKey(title: "Mission Control", glyph: PixelGlyphs.missionControl, size: grid.keySize, kind: .system) {}
        }
        HStack(spacing: grid.gutter) {
            DeckKey(title: "Read Text", glyph: PixelGlyphs.readText, size: grid.keySize, kind: .ghost) {}
            DeckKey(title: "Space Left", glyph: PixelGlyphs.spaceLeft, chord: "⌃←", size: grid.keySize, kind: .editing, onRemove: {}) {}
        }
        DeckKeyRow(title: "Open Quickly", glyph: PixelGlyphs.find, chord: "⇧⌘O") {}
    }
    .padding(.leading, grid.leadingMargin)
    .padding(.trailing, grid.trailingMargin)
    .frame(width: 402)
    .background(.phCanvas)
}
