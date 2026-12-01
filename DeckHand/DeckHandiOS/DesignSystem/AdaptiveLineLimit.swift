//
//  AdaptiveLineLimit.swift
//  DeckHandiOS
//
//  `.lineLimit(n)` that doubles at the accessibility text sizes, so a row
//  title wraps instead of truncating at AX3 (DA-041). The rule is in Core
//  (`AdaptiveLineLimit`).
//

import SwiftUI

extension View {
    /// `lines` below the accessibility sizes; twice as many (at least two)
    /// at AX1–AX5.
    func phLineLimit(_ lines: Int) -> some View {
        modifier(AdaptiveLineLimitModifier(lines: lines))
    }
}

private struct AdaptiveLineLimitModifier: ViewModifier {
    let lines: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.lineLimit(AdaptiveLineLimit.lines(lines, isAccessibilitySize: typeSize.isAccessibilitySize))
    }
}
