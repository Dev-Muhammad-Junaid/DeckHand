//
//  TextSyncAtCaret.swift
//  PixelHandCore
//
//  Live text sync, Phase 2 (protocol 18): typing at the Mac's caret into a
//  field that is mirrored read-only (`FocusedTextState.typesAtCaret`).
//
//  Some web engines can't place their caret reliably from Pixel Hand
//  (Electron `contenteditable`, where arrow keys mean other things; any
//  web field whose caret the Mac couldn't read). There the Mac still shows
//  the text, but takes no `textEdit` or `textSelect`. A change made on the
//  iPad goes as keys at the Mac's caret instead, when it can: text typed
//  at the caret, Backspaces just before it, forward deletes just after it,
//  or typing over the Mac's own selection. Anything else (an edit
//  elsewhere in the text) can't be done without moving the caret, so the
//  field shows the Mac's text again and says why
//  (`TextSyncNote.typeAtCaret`).
//

import Foundation

public enum TextSyncAtCaret {
    /// Most Backspaces or forward deletes one change may send.
    public static let maxDeletes = 200

    /// The keys and text that make `edit` (relative to `text`, the Mac's
    /// window) at the Mac's `caret` (relative too), or `nil` when it can't
    /// be done there.
    public static func plan(_ edit: TextEdit, caret: TextRange, in text: String) -> [TextSyncRawInput]? {
        guard !edit.isEmpty else { return [] }
        var inputs: [TextSyncRawInput] = []
        var replacement = edit.replacement
        if caret.length > 0 {
            // Typing over the Mac's selection replaces all of it. The
            // smallest edit may keep a shared start or end of the selected
            // text ("hello" → "help" touches only "lo"): what the selection
            // becomes is typed whole.
            guard caret.start <= edit.range.start, edit.range.end <= caret.end,
                  let head = TextUnits.substring(text, TextRange(start: caret.start, length: edit.range.start - caret.start)),
                  let tail = TextUnits.substring(text, TextRange(start: edit.range.end, length: caret.end - edit.range.end))
            else { return nil }
            replacement = head + edit.replacement + tail
            if replacement.isEmpty {
                inputs.append(.keys(["delete"]))
            }
        } else if edit.range.length > 0 {
            guard let count = TextUnits.characterCount(edit.range, in: text), count <= maxDeletes else { return nil }
            if edit.range.end == caret.start {
                inputs += Array(repeating: .keys(["delete"]), count: count)
            } else if edit.range.start == caret.start {
                inputs += Array(repeating: .keys(["forwarddelete"]), count: count)
            } else {
                return nil
            }
        } else if edit.range.start != caret.start {
            return nil
        }
        for piece in TextChunker.chunks(replacement) where !piece.isEmpty {
            inputs.append(.text(piece))
        }
        return inputs
    }
}

/// What the iPad says plainly about an engine's limits (the status
/// chip's explanation, build 31's tap-to-explain popover).
public enum TextEngineLimits {
    /// One or two sentences for a synced field, or `nil` for a native one
    /// with nothing to say.
    public static func note(for state: FocusedTextState?, app: String) -> String? {
        guard let state, state.readable.isReadable, state.window != nil else { return nil }
        return note(Facts(state), app: app)
    }

    /// What the note depends on, without the text (the iPad's model
    /// publishes this, not every keystroke's state).
    public struct Facts: Sendable, Hashable {
        public var engine: TextEngine
        public var canSetSelection: Bool
        public var canEdit: Bool

        public init(engine: TextEngine, canSetSelection: Bool, canEdit: Bool) {
            self.engine = engine
            self.canSetSelection = canSetSelection
            self.canEdit = canEdit
        }

        public init(_ state: FocusedTextState) {
            self.init(engine: state.engine, canSetSelection: state.canSetSelection, canEdit: state.canEdit)
        }
    }

    /// The note for a synced field with these `facts`.
    public static func note(_ facts: Facts, app: String) -> String? {
        let engine: String? = switch facts.engine {
        case .native: nil
        case .webKit: "Web text from \(app), allowed on your Mac."
        case .electron: "\(app)'s text, allowed on your Mac."
        }
        let limit: String?
        if !facts.canEdit {
            limit = "Here typing goes in at the Mac's caret: move it with the arrows or the joystick. Tapping elsewhere in the field doesn't move it."
        } else if !facts.canSetSelection {
            limit = "The Mac moves its caret with arrow keys here, so a tap far away takes a moment."
        } else {
            limit = nil
        }
        let parts = [engine, limit].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
