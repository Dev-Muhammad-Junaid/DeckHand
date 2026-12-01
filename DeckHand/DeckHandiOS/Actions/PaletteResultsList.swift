//
//  PaletteResultsList.swift
//  DeckHandiOS – Actions
//
//  The ⌘K palette's results (08-Deck-Rethink §6), above Ask's field: deck
//  keys, Actions, the front app's menu commands and Mac keys that match
//  what's typed (Core's `PaletteSearch`), or Recent for an empty field.
//  A tap runs a row; the top row is what Return runs, shown by fill only
//  (the owner's rule: colour and fill, no extra marks). The "Ask" row
//  plans the text as a request. Running a row gets the press highlight
//  and a haptic, never the dot loader.
//

import PixelHandCore
import SwiftUI

struct PaletteResultsList: View {
    let query: String
    let results: [PaletteResult]
    let onRun: (PaletteItem) -> Void
    let onAsk: (String) -> Void

    private var isRecent: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        if !results.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(isRecent ? "Recently run" : "Results")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PixelHandTheme.ink3)
                    .padding(.horizontal, PixelHandTheme.Space.sm)
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                    row(result, isTop: index == 0)
                }
            }
            .padding(PixelHandTheme.Space.xs)
            .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
                    .strokeBorder(PixelHandTheme.hairline)
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(isRecent ? "Recently run" : "Results")
            .accessibilityIdentifier("ph.palette")
        }
    }

    @ViewBuilder
    private func row(_ result: PaletteResult, isTop: Bool) -> some View {
        switch result {
        case let .item(item):
            Button {
                GestureHaptic.light.trigger()
                onRun(item)
            } label: {
                rowLabel(
                    glyph: PixelGlyphs.named(item.glyphName) ?? PixelGlyphs.keyboard,
                    title: item.title,
                    subtitle: item.subtitle.isEmpty ? item.kind.caption : item.kind.caption + " · " + item.subtitle,
                    chord: item.chord.map(ChordText.glyphs),
                    isTop: isTop
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityValue([item.kind.caption, item.subtitle, item.chord.map(ChordText.glyphs) ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint(isTop ? "Runs it. Return runs it too." : "Runs it")
            .accessibilityIdentifier("ph.palette.row")
        case let .ask(text):
            Button {
                onAsk(text)
            } label: {
                rowLabel(glyph: PixelGlyphs.ask, title: "Ask: “\(text)”", subtitle: "Plan it as a request", chord: nil, isTop: isTop)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ask: \(text)")
            .accessibilityHint("Plans it as a request")
            .accessibilityIdentifier("ph.palette.ask")
        }
    }

    private func rowLabel(glyph: GlyphBitmap, title: String, subtitle: String, chord: String?, isTop: Bool) -> some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            PHGlyph(glyph: glyph, pitch: PixelPitch.chip)
                .foregroundStyle(isTop ? PixelHandTheme.accentInk : PixelHandTheme.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(isTop ? .semibold : .regular))
                    .foregroundStyle(isTop ? PixelHandTheme.accentInk : PixelHandTheme.ink)
                    .phLineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(isTop ? PixelHandTheme.accentInk.opacity(0.75) : PixelHandTheme.ink3)
                    .phLineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let chord {
                Text(chord)
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(PixelHandTheme.ink2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, PixelHandTheme.Space.xs)
                    .background(PixelHandTheme.fill, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
            }
        }
        .padding(.horizontal, PixelHandTheme.Space.sm)
        .frame(minHeight: PixelHandTheme.ControlHeight.standard)
        .background(isTop ? PixelHandTheme.accentTint : Color.clear, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.chip, style: .continuous))
        .contentShape(Rectangle())
    }
}
