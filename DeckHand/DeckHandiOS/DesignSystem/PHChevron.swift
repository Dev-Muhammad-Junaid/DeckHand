//
//  PHChevron.swift
//  DeckHandiOS
//
//  The pixel chevron for custom chrome (DA-018): the layout set's
//  `chevronLeft`, turned to point where it's needed, instead of an SF
//  Symbol. System menus keep their own symbols (DA-019).
//

import SwiftUI

struct PHChevron: View {
    enum Direction {
        case left, up, right, down

        /// `chevronLeft` turned clockwise to point this way.
        var degrees: Double {
            switch self {
            case .left: 0
            case .up: 90
            case .right: 180
            case .down: 270
            }
        }
    }

    let direction: Direction
    var pitch: CGFloat = PixelPitch.badge
    var color: Color = PixelHandTheme.ink2

    var body: some View {
        PHGlyph(glyph: PixelGlyphs.chevronLeft, pitch: pitch, accent: color)
            .foregroundStyle(color)
            .rotationEffect(.degrees(direction.degrees))
            .accessibilityHidden(true)
    }
}
