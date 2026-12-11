//
//  TextSyncCaretTrace.swift
//  PixelHandCore
//
//  Build 39, bug B on the iPad (fourth attempt). Two things the walks
//  couldn't tell before:
//
//  1. **Where the caret went, step by step.** The tap, the field's
//     selection after it, the `textSelect` sent, and the selection the
//     Mac applied before typing. The app logs each line at the default
//     level (the simulator drops info-level lines) in the `input`
//     category. Offsets, lengths, lines and points only, never text.
//
//  2. **Whether the field was scrolled when the tap came.** Builds 37 and
//     38 on the iPad put the typed text at the start of the field's
//     second visual line, then on its last one: the field was scrolled to
//     the Mac's caret, so the tap at its visible start hit a lower line.
//     b37's rule ("a field the Mac's text was just shown in shows from the
//     top", `TextSyncScrollFollow`) was applied when the text was shown
//     and when the field's size changed, but UIKit scrolls a first
//     responder to its caret by itself afterwards (it takes the keyboard,
//     the keyboard's frame changes), and on the iPad's floating panel
//     nothing changed size after that to apply the rule again.
//     `TextSyncScrollPin` holds the field to its plan in every layout
//     pass (a scroll is a layout pass), unless the person scrolls it.
//

import Foundation

/// The log lines for the synced field's caret path. Never text.
public enum TextSyncCaretTrace {
    /// A touch went down in the synced field.
    public static func touch(x: Double, y: Double, offsetY: Double, plannedY: Double, followsCaret: Bool, selection: TextRange) -> String {
        "Live caret: touch at \(points(x)),\(points(y)) (content) offset \(points(offsetY)) plan \(points(plannedY)) \(followsCaret ? "follows" : "top") sel \(selection.start)+\(selection.length)"
    }

    /// A single tap ended and UIKit handled it.
    public static func tap(tapped: Int, line: Int, after: TextRange, caretLine: Int?, corrected: Int?) -> String {
        let fix = corrected.map { "placed at \($0)" } ?? "kept"
        return "Live caret: tap at \(tapped) (line \(line)) UIKit \(after.start)+\(after.length) (line \(caretLine ?? -1)) → \(fix)"
    }

    /// The field's selection changed (the person's, as the reconciler
    /// takes it).
    public static func local(_ selection: TextRange, owned: Bool) -> String {
        "Live caret: local sel \(selection.start)+\(selection.length)\(owned ? " (waiting for the Mac)" : "")"
    }

    /// A `textSelect` went out.
    public static func sent(_ select: TextSelectRequest) -> String {
        "Live caret: sent \(TextSyncLog.describe(select))"
    }

    /// A Mac state's selection reached the field.
    public static func macState(_ state: FocusedTextState, outcome: String) -> String {
        "Live caret: Mac rev \(state.revision) sel \(state.selection.start)+\(state.selection.length) → \(outcome)"
    }

    /// The Mac placed (or failed to place) a selection: for a `textSelect`
    /// or before typing an edit.
    public static func applied(requested: TextRange, read: TextRange?, forEdit: UInt32?) -> String {
        let what = forEdit.map { "edit #\($0)" } ?? "select"
        guard let read else {
            return "Focus caret: \(what) at \(requested.start)+\(requested.length) not placed"
        }
        return "Focus caret: \(what) at \(requested.start)+\(requested.length) applied, read \(read.start)+\(read.length)"
    }

    /// Whole points, so a log line never varies by fractions.
    public static func points(_ value: Double) -> String {
        guard value.isFinite else { return "?" }
        return String(Int(value.rounded()))
    }
}

/// Build 39: whether the synced field's scroll offset is put back to its
/// plan (`TextSyncFieldScroll.offset`) in a layout pass.
public enum TextSyncScrollPin {
    /// Put the field back to `planned` when it doesn't follow the caret
    /// (it must show from the top), nobody is scrolling it by hand, and it
    /// isn't there. A field following the caret is left to UIKit's own
    /// caret scrolling (the selection handles' auto-scroll needs it).
    public static func restores(
        followsCaret: Bool,
        personScrolling: Bool,
        handScrolled: Bool,
        current: Double,
        planned: Double
    ) -> Bool {
        guard !followsCaret, !personScrolling, !handScrolled else { return false }
        return TextSyncFieldScroll.needsMove(from: current, to: planned)
    }
}
