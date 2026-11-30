//
//  AskFieldReturn.swift
//  PixelHandCore
//
//  Ask's field grows to four lines (a vertical text field), and a vertical
//  field takes Return as a new line: `onSubmit` doesn't fire for it. On
//  the iPad simulator (a hardware keyboard) the ⌘K palette's Return then
//  added a line instead of planning (build 33, bug D, `test43`). The field
//  reads every edit through `resolve`: a Return typed at the end, or
//  anywhere, comes out of the text and asks for a submit. Pasted text with
//  line breaks keeps its words, the breaks become spaces, and it doesn't
//  submit.
//

import Foundation

public enum AskFieldReturn {
    /// What one edit of the field becomes.
    public struct Outcome: Equatable, Sendable {
        /// The field's text, with no line breaks.
        public var text: String
        /// A Return was typed: plan (or run the palette's top row).
        public var submits: Bool

        public init(text: String, submits: Bool) {
            self.text = text
            self.submits = submits
        }
    }

    /// `old` is the field's text before the edit, `new` after it.
    public static func resolve(old: String, new: String) -> Outcome {
        guard new.contains(where: \.isNewline) else { return Outcome(text: new, submits: false) }
        // One character more, and that character a line break: a typed
        // Return (the keyboard's Go, or a hardware Return).
        let typedReturn = new.count == old.count + 1
            && new.filter(\.isNewline).count == old.filter(\.isNewline).count + 1
        if typedReturn {
            return Outcome(text: removingFirstNewNewline(old: old, new: new), submits: true)
        }
        // Pasted lines: one request, words kept apart.
        return Outcome(text: flattened(new), submits: false)
    }

    /// `new` without the one line break the edit added, and any older
    /// breaks flattened to spaces.
    private static func removingFirstNewNewline(old: String, new: String) -> String {
        var oldChars = Array(old)
        var result: [Character] = []
        var removed = false
        for character in new {
            if !removed, character.isNewline, oldChars.first != character {
                removed = true
                continue
            }
            if !oldChars.isEmpty { oldChars.removeFirst() }
            result.append(character)
        }
        return flattened(String(result))
    }

    private static func flattened(_ text: String) -> String {
        String(text.map { $0.isNewline ? " " : $0 })
    }
}
