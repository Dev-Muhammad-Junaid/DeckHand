//
//  TextSyncTapPlacement.swift
//  PixelHandCore
//
//  Build 37, bug B on the iPad (`test30`, `test66`): a tap at the synced
//  Live field's start didn't move the caret. What was typed next landed at
//  the old caret (`…QA scratch: Xtyping from pixel handthe UI walk…`
//  instead of `Xpixel handPixel Hand QA scratch: …`). The same walk passes
//  on the iPhone, where UIKit's own tap places the caret.
//
//  The field doesn't depend on UIKit's tap alone any more. After a single
//  tap, once UIKit has handled it, the field compares where the caret is
//  with where the tap was:
//
//  - UIKit made a selection (a double tap, the handles): left alone.
//  - The caret didn't move, and the tap was somewhere else: the caret goes
//    where the tap was.
//  - The caret moved, but to another line than the one tapped (the first
//    wrapped line taken for the second): the caret goes where the tap was.
//  - Otherwise UIKit's caret stands (it snaps to word ends, as everywhere
//    on iOS).
//
//  Offsets are UTF-16 units into the field's text, as the field has them.
//

import Foundation

public enum TextSyncTapPlacement {
    /// The caret to put after a single tap, or `nil` to keep UIKit's.
    ///
    /// - Parameters:
    ///   - before: the field's selection when the touch went down.
    ///   - after: the field's selection once UIKit handled the tap.
    ///   - tapped: the text offset nearest the tap.
    ///   - tappedLine: the line (0 = first) the tap was on.
    ///   - caretLine: the line UIKit's caret is on (`nil` if unknown).
    public static func correction(
        before: TextRange,
        after: TextRange,
        tapped: Int,
        tappedLine: Int,
        caretLine: Int?
    ) -> Int? {
        guard after.length == 0, tapped >= 0 else { return nil }
        if after == before {
            return tapped == after.start ? nil : tapped
        }
        if let caretLine, caretLine != tappedLine, tapped != after.start {
            return tapped
        }
        return nil
    }

    /// The line (0 = the text's first) at content y `y`: the field's top
    /// inset counts as line 0.
    public static func line(atContentY y: Double, insetTop: Double, lineHeight: Double) -> Int {
        guard lineHeight > 0, y.isFinite else { return 0 }
        return max(0, Int(((y - insetTop) / lineHeight).rounded(.down)))
    }
}
