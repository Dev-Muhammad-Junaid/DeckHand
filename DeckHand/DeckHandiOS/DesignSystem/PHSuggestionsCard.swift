//
//  PHSuggestionsCard.swift
//  DeckHandiOS
//
//  The suggestions card both panels share (DA-027): the Deck's key
//  suggestions (`accentTint`) and an app's ready-made Actions (`raised`
//  with a hairline). Same radius, insets and close button; each panel keeps
//  its own header text and rows.
//

import SwiftUI

extension View {
    /// The card around a suggestions panel: `md` insets, card radius.
    func phSuggestionsCard(tinted: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous)
        return padding(PixelHandTheme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tinted ? PixelHandTheme.accentTint : PixelHandTheme.raised, in: shape)
            .overlay(shape.strokeBorder(tinted ? Color.clear : PixelHandTheme.hairline))
    }
}

/// The pixel close glyph in a 44 pt target, pulled 8 pt into the card's
/// trailing inset so it lines up with the rows.
struct PHCardCloseButton: View {
    let label: String
    var tint: Color = PixelHandTheme.ink3
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PHGlyph(glyph: PixelGlyphs.close, pitch: PixelPitch.badge, accent: tint)
                .foregroundStyle(tint)
                .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.hit / 2)
        .padding(.trailing, -PixelHandTheme.Space.sm)
    }
}
