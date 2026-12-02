//
//  AskFieldReveal.swift
//  PixelHandCore – Assist
//
//  Build 36 (`test19`, iPad): in the right column, Ask's ⌘K palette sits
//  above the request field (08-Deck-Rethink §6) and grows with each letter
//  typed. The column lays out under the keyboard (the shell ignores the
//  keyboard's safe area, OT-2), so nothing lifted the field: a few rows of
//  results pushed it, with its Plan button, under the keyboard or past
//  the column's end, and the walk's tap on Plan never landed ("No Run
//  after planning"). A person had to scroll to find the field they were
//  typing in.
//
//  The rule: while the field has focus, it is kept inside the part of the
//  scroll view the keyboard leaves visible. Too low: scroll it up to that
//  part's bottom. Too high: scroll it down to the top. In view: leave it
//  where it is, so typing doesn't move it.
//

import Foundation

public enum AskFieldReveal {
    /// Where to scroll the field to.
    public enum Scroll: String, Sendable, Hashable {
        case none
        /// The field's bottom to the visible part's bottom.
        case bottom
        /// The field's top to the visible part's top.
        case top
    }

    /// How much of the field may hang past an edge before it's moved, in
    /// points (a hairline from rounding shouldn't scroll).
    public static let tolerance = 2.0

    /// What to do for the field at `fieldMinY…fieldMaxY` in a scroll view
    /// spanning `viewMinY…viewMaxY`, with the keyboard's top at
    /// `keyboardMinY` (`nil`: no keyboard), all in the window's space.
    public static func scroll(
        fieldMinY: Double,
        fieldMaxY: Double,
        viewMinY: Double,
        viewMaxY: Double,
        keyboardMinY: Double?
    ) -> Scroll {
        let values = [fieldMinY, fieldMaxY, viewMinY, viewMaxY]
        guard values.allSatisfy(\.isFinite), fieldMaxY >= fieldMinY, viewMaxY > viewMinY else { return .none }
        var visibleBottom = viewMaxY
        if let keyboardMinY, keyboardMinY.isFinite, keyboardMinY > viewMinY {
            visibleBottom = min(visibleBottom, keyboardMinY)
        }
        if fieldMaxY > visibleBottom + tolerance {
            // Taller than the visible part: its top stays in view.
            return fieldMaxY - fieldMinY > visibleBottom - viewMinY ? .top : .bottom
        }
        if fieldMinY < viewMinY - tolerance {
            return .top
        }
        return .none
    }
}
