//
//  KeyInspectorLayout.swift
//  PixelHandCore
//
//  The order of the key inspector's sections (build 33, bug C, `test46`).
//  An Action key (a `sequence`) is its steps: on iPad the inspector is a
//  form sheet, shorter than the iPhone's full-height sheet, and with the
//  Action section after the glyph grid and the colours its steps and Add
//  step were below the fold (and, in a lazy list, not built at all). An
//  Action key now opens on its steps, right under the label and "Ask before
//  running"; every other key keeps the build 28 order (OT-8).
//

import Foundation

public enum KeyInspectorLayout {
    /// The inspector's sections, top to bottom.
    public enum Section: String, Sendable, Hashable, CaseIterable {
        case preview
        case label
        case asksFirst
        case glyph
        case colour
        case action
        case pin
        case messages
        case remove
    }

    /// Whether the Action section comes before the glyph and the colours.
    public static func actionLeads(_ action: Action) -> Bool {
        if case .sequence = action { return true }
        return false
    }

    /// The sections in order for a key doing `action`.
    public static func sections(for action: Action) -> [Section] {
        if actionLeads(action) {
            return [.preview, .label, .asksFirst, .action, .glyph, .colour, .pin, .messages, .remove]
        }
        return [.preview, .label, .asksFirst, .glyph, .colour, .action, .pin, .messages, .remove]
    }
}
