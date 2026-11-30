//
//  TextSyncFieldScroll.swift
//  PixelHandCore
//
//  Where the synced Live field scrolls (build 33 walk, bug B). The field
//  showed a short, wrapping document scrolled one line up: the first
//  line was out of view, so a tap at the field's visible start put the
//  caret at the start of the second line, and "pixel hand" landed in the
//  middle of the Mac's document. UIKit had scrolled the field to the
//  Mac's caret (`scrollRangeToVisible`), which keeps whatever offset
//  showed it, even when the whole text, or the part up to the caret,
//  fits from the top.
//
//  The rule here: **the field shows its text from the top**, and scrolls
//  only as far as it must to show the caret's line in full, by whole
//  lines (so a line never sits half under the top edge). The text view
//  applies it when the Mac's text or caret is shown, when the person's
//  caret moves, and when the field's size or text height changes; never
//  while the person scrolls it by hand.
//
//  All values are points in the text view's content space (y = 0 is the
//  top of the content, the field's top inset included).
//

import Foundation

public enum TextSyncFieldScroll {
    /// What the plan needs from the text view.
    public struct Metrics: Sendable, Hashable {
        /// The text's height, the top and bottom insets included.
        public var contentHeight: Double
        /// The field's visible height.
        public var viewportHeight: Double
        /// The space above the first line (`textContainerInset.top`).
        public var insetTop: Double
        /// The space under the last line (`textContainerInset.bottom`).
        public var insetBottom: Double
        /// One line of the field's font.
        public var lineHeight: Double

        public init(contentHeight: Double, viewportHeight: Double, insetTop: Double, insetBottom: Double, lineHeight: Double) {
            self.contentHeight = contentHeight
            self.viewportHeight = viewportHeight
            self.insetTop = insetTop
            self.insetBottom = insetBottom
            self.lineHeight = lineHeight
        }

        /// The furthest the field can scroll.
        public var maximumOffset: Double { max(0, contentHeight - viewportHeight) }

        /// The whole text shows without scrolling.
        public var fits: Bool { maximumOffset <= TextSyncFieldScroll.tolerance }
    }

    /// Below this a difference in points is rounding.
    public static let tolerance = 0.5

    /// The vertical content offset for the field: 0 (the top) when the
    /// text fits, or when the caret's line shows from the top; otherwise
    /// the fewest whole lines down that show the caret's line in full,
    /// with the bottom inset under it. `caretMinY` / `caretMaxY` are the
    /// caret's rect (the end of a selection); `nil` when unknown, which
    /// shows the top.
    public static func offset(_ metrics: Metrics, caretMinY: Double?, caretMaxY: Double?) -> Double {
        let maximum = metrics.maximumOffset
        guard maximum > tolerance, let caretMinY, let caretMaxY,
              caretMinY.isFinite, caretMaxY.isFinite, metrics.viewportHeight > 0
        else { return 0 }
        let needed = caretMaxY + metrics.insetBottom - metrics.viewportHeight
        guard needed > tolerance else { return 0 }
        var offset = needed
        if metrics.lineHeight > 0 {
            // Whole lines: the first visible line starts at the top inset,
            // as the first line of the text does.
            offset = (needed / metrics.lineHeight - 0.01).rounded(.up) * metrics.lineHeight
        }
        // The caret's own top stays in view (a field shorter than a line
        // and its insets shows the caret's top).
        offset = min(offset, max(0, caretMinY - metrics.insetTop))
        return min(max(0, offset), maximum)
    }

    /// Whether the field should move from `current` to `planned`.
    public static func needsMove(from current: Double, to planned: Double) -> Bool {
        abs(current - planned) > tolerance
    }
}
