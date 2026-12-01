//
//  PHKbd.swift
//  DeckHandiOS
//
//  A keycap chip: a chord ("⌘⇧T") or a word ("menu") on `fill`, kbd radius,
//  with on-scale insets (DA-026). Ask's steps and the palette's rows use it.
//

import SwiftUI

struct PHKbd: View {
    let text: String
    var monospaced = true

    var body: some View {
        Text(text)
            .font(monospaced ? .caption.monospaced().weight(.semibold) : .caption.weight(.semibold))
            .foregroundStyle(PixelHandTheme.ink2)
            .padding(.horizontal, PixelHandTheme.Space.sm)
            .padding(.vertical, PixelHandTheme.Space.xs)
            .background(PixelHandTheme.fill, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.kbd, style: .continuous))
    }
}
