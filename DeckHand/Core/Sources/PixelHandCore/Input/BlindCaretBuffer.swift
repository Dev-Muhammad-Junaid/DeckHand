//
//  BlindCaretBuffer.swift
//  PixelHandCore
//
//  Moving the caret in Live (owner testing, build 31, bug 5).
//
//  Blind Live (the Mac's field can't be read: Claude, Slack, a web page)
//  used to keep the field's caret pinned to the end of what was typed
//  here, and a space-bar drag did nothing on either side. Now:
//
//  - `BlindCaretBuffer` is the field's own text, typed here since it last
//    started fresh, and where the Mac's caret and selection are in it.
//    Every key that goes to the Mac in blind Live (the panel's arrows, the
//    joystick, a space-bar drag, a hardware keyboard's arrows, ⌫) moves the
//    field's caret the same way, while the move stays inside that text.
//    A move the field can't follow (out of the text, up or down a line,
//    by words, Home, ⌘←, Tab, Return, a ⌘ chord) starts the field fresh:
//    it empties, and the next thing typed lands at the Mac's caret,
//    wherever that went. Nothing typed is ever replayed at a guessed place.
//  - Typing with the caret inside the text is replayed relative to the
//    Mac's caret: arrows to the end of the changed run, Backspaces, the
//    new text, arrows back to where the field's caret is
//    (`plan(to:selection:)`).
//  - `FloatingCaretStepper` turns a space-bar drag (UIKit's floating
//    cursor) into ← → ↑ ↓ presses, like the arrow joystick.
//
//  Synced Live shows the Mac's own caret and selection in the field
//  (`SyncedCaretMark`), whether or not the field has the keyboard.
//
//  Counted in characters (`Character`), as one ← or ⌫ on the Mac moves
//  over or deletes one character.
//

import Foundation

/// A caret or selection in a blind buffer, in characters.
public struct CharacterSpan: Sendable, Hashable {
    public var start: Int
    public var length: Int

    public init(start: Int, length: Int = 0) {
        self.start = start
        self.length = max(0, length)
    }

    public static func caret(_ offset: Int) -> CharacterSpan { CharacterSpan(start: offset) }

    public var end: Int { start + length }
    public var isCaret: Bool { length == 0 }
}

/// One thing to send to the Mac for a blind edit, in order.
public enum BlindTypingStep: Equatable, Sendable {
    /// A key chord (`input.keyboardShortcut`): an arrow, ⇧ + an arrow, ⌫.
    case keys([String])
    /// Backspaces at the Mac's caret, then text (`input.typingEdit`).
    case edit(TypingEdit)
}

public struct BlindCaretBuffer: Sendable, Hashable {
    /// What a key did to the buffer.
    public enum Outcome: Equatable, Sendable {
        /// The caret or selection moved, or the text changed, inside it.
        case moved
        /// Nothing here changed (⌫ at the start: the Mac deleted before
        /// the text typed here).
        case unchanged
        /// The Mac's caret left the text typed here: the field empties.
        case freshStart
    }

    public private(set) var characters: [Character]
    /// Where a ⇧ selection started.
    public private(set) var anchor: Int
    /// The Mac's caret: the end a ⇧ arrow moves.
    public private(set) var head: Int

    /// Past this many characters the text is cut back, so the diff stays
    /// cheap (autocorrect only looks at the last word).
    public static let limit = 400
    /// How much is kept before the caret when it's cut back.
    public static let keep = 40

    /// `text` with the caret at its end (nothing typed yet: empty).
    public init(text: String = "") {
        characters = Array(text)
        anchor = characters.count
        head = characters.count
    }

    public var text: String { String(characters) }
    public var count: Int { characters.count }
    public var isEmpty: Bool { characters.isEmpty }

    /// The caret or selection, start first.
    public var selection: CharacterSpan {
        CharacterSpan(start: min(anchor, head), length: abs(head - anchor))
    }

    public var hasSelection: Bool { anchor != head }

    /// The field starts over: nothing typed, caret at 0.
    public mutating func reset() {
        characters = []
        anchor = 0
        head = 0
    }

    // MARK: Keys sent to the Mac

    /// A key chord went to the Mac's caret (wire names, modifiers first:
    /// `["shift", "left"]`). Moves the field's caret the way the Mac's
    /// moves, or starts fresh when the field can't follow.
    @discardableResult
    public mutating func keysSent(_ chord: [String]) -> Outcome {
        guard let keyName = chord.last else { return .unchanged }
        var modifiers: Set<KeyModifier> = []
        for name in chord.dropLast() {
            guard let modifier = KeyModifier.named(name) else { return fresh() }
            modifiers.insert(modifier)
        }
        // A bare modifier (the chips send nothing alone) changes nothing.
        if KeyModifier.named(keyName) != nil { return .unchanged }
        let shift = modifiers == [.shift]
        guard modifiers.isEmpty || shift else { return fresh() }
        switch keyName.lowercased() {
        case RemoteKey.left.wireName: return step(-1, extending: shift)
        case RemoteKey.right.wireName: return step(1, extending: shift)
        case RemoteKey.delete.wireName where !shift:
            if hasSelection { return deleteSelection() }
            guard head > 0 else { return .unchanged }
            characters.remove(at: head - 1)
            head -= 1
            anchor = head
            return .moved
        case RemoteKey.forwardDelete.wireName where !shift:
            if hasSelection { return deleteSelection() }
            guard head < count else { return .unchanged }
            characters.remove(at: head)
            return .moved
        default:
            // Up, down, Home, End, pages, Tab, Return, Escape, a letter
            // chord: the Mac's caret goes where this field can't see.
            return fresh()
        }
    }

    /// Text went to the Mac's caret (the numpad): it replaces the
    /// selection there, and here.
    @discardableResult
    public mutating func textSent(_ text: String) -> Outcome {
        guard !text.isEmpty else { return .unchanged }
        let span = selection
        characters.replaceSubrange(span.start..<span.end, with: Array(text))
        head = span.start + text.count
        anchor = head
        return .moved
    }

    private mutating func step(_ delta: Int, extending: Bool) -> Outcome {
        if !extending, hasSelection {
            // ← / → with a selection collapses it to that end (macOS).
            let span = selection
            head = delta < 0 ? span.start : span.end
            anchor = head
            return .moved
        }
        let next = head + delta
        guard (0...count).contains(next) else { return fresh() }
        head = next
        if !extending { anchor = next }
        return .moved
    }

    private mutating func deleteSelection() -> Outcome {
        let span = selection
        characters.removeSubrange(span.start..<span.end)
        head = span.start
        anchor = head
        return .moved
    }

    private mutating func fresh() -> Outcome {
        reset()
        return .freshStart
    }

    // MARK: Typing in the field

    /// The field's text or caret changed by the person (typing, autocorrect,
    /// dictation, a tap, the selection handles). Answers what to send so
    /// the Mac's text and caret follow, and takes the new state. Empty
    /// when nothing changed.
    public mutating func plan(to newText: String, selection newSelection: CharacterSpan) -> [BlindTypingStep] {
        let new = Array(newText)
        let target = Self.clamped(newSelection, count: new.count)
        var steps: [BlindTypingStep] = []

        if new != characters {
            let old = characters
            let before = selection
            // The changed run. Two ways to split the shared ends: the
            // shared end first, never reaching into what was before the
            // old caret (a typed letter lands at the caret, a Backspace
            // removes the character before it, even among repeated
            // letters), or the longest shared end (an edit well before
            // the caret, the caret kept after it). The one with fewer key
            // presses goes; a tie goes to the caret.
            let biased = Self.split(old, new, suffixLimit: min(old.count - before.end, new.count))
            let plain = Self.split(old, new, suffixLimit: min(old.count, new.count))
            func cost(_ split: (prefix: Int, suffix: Int)) -> Int {
                let removedEnd = old.count - split.suffix
                let typed = new.count - split.suffix - split.prefix
                return abs(removedEnd - before.end) + (removedEnd - split.prefix) + typed
                    + abs(split.prefix + typed - target.start)
            }
            func removes(_ split: (prefix: Int, suffix: Int)) -> Int { old.count - split.suffix - split.prefix }
            let plainFirst = (cost(plain), removes(plain)) < (cost(biased), removes(biased))
            let (prefix, suffix) = plainFirst ? plain : biased
            let removedEnd = old.count - suffix
            let removed = removedEnd - prefix
            let inserted = String(new[prefix..<(new.count - suffix)])

            if hasSelection, prefix == before.start, removedEnd == before.end {
                // Typed over (or deleted) the Mac's selection: the Mac
                // does the same with one key or the text.
                if inserted.isEmpty {
                    steps.append(.keys([RemoteKey.delete.wireName]))
                } else {
                    steps.append(.edit(TypingEdit(deletes: 0, insert: inserted)))
                }
            } else {
                var caret = head
                if hasSelection {
                    // Collapse the Mac's selection to its end first.
                    steps.append(.keys([RemoteKey.right.wireName]))
                    caret = before.end
                }
                steps += Self.arrows(from: caret, to: removedEnd)
                let edit = TypingEdit(deletes: removed, insert: inserted)
                if !edit.isEmpty { steps.append(.edit(edit)) }
            }
            characters = new
            head = prefix + inserted.count
            anchor = head
        }

        // Then the caret (or selection) where the field has it.
        if target != selection {
            if hasSelection {
                steps.append(.keys([RemoteKey.right.wireName]))
                head = selection.end
                anchor = head
            }
            steps += Self.arrows(from: head, to: target.start)
            if target.length > 0 {
                steps += Array(repeating: .keys([KeyModifier.shift.wireName, RemoteKey.right.wireName]), count: target.length)
            }
            anchor = target.start
            head = target.end
        }
        return steps
    }

    /// Cuts the text back once it passes `limit`, never past the caret or
    /// the selection. Answers whether it cut (the field shows `text`).
    @discardableResult
    public mutating func trimmed(limit: Int = BlindCaretBuffer.limit, keep: Int = BlindCaretBuffer.keep) -> Bool {
        guard count > limit else { return false }
        let drop = min(count - keep, min(anchor, head))
        guard drop > 0 else { return false }
        characters.removeFirst(drop)
        anchor -= drop
        head -= drop
        return true
    }

    /// The shared start and end of `old` and `new`, the end first (at
    /// most `suffixLimit`), the two never overlapping.
    private static func split(_ old: [Character], _ new: [Character], suffixLimit: Int) -> (prefix: Int, suffix: Int) {
        var suffix = 0
        while suffix < max(0, suffixLimit), old[old.count - 1 - suffix] == new[new.count - 1 - suffix] {
            suffix += 1
        }
        var prefix = 0
        let prefixLimit = min(old.count, new.count) - suffix
        while prefix < prefixLimit, old[prefix] == new[prefix] {
            prefix += 1
        }
        return (prefix, suffix)
    }

    private static func arrows(from: Int, to: Int) -> [BlindTypingStep] {
        let key = to < from ? RemoteKey.left : RemoteKey.right
        return Array(repeating: .keys([key.wireName]), count: abs(to - from))
    }

    private static func clamped(_ span: CharacterSpan, count: Int) -> CharacterSpan {
        let start = min(max(0, span.start), count)
        return CharacterSpan(start: start, length: min(span.length, count - start))
    }
}

// MARK: - Space-bar drag

/// A space-bar drag on the on-screen keyboard (UIKit's floating cursor) as
/// arrow presses for the Mac, like the arrow joystick: one ← or → for
/// every `columnWidth` points sideways, one ↑ or ↓ for every `lineHeight`
/// points up or down, from where the drag began.
public struct FloatingCaretStepper: Sendable, Hashable {
    /// Points per ← / → (about a character of body text).
    public var columnWidth: Double
    /// Points per ↑ / ↓ (a line of body text).
    public var lineHeight: Double
    /// The most presses one update sends (a jump of the finger).
    public static let maximumStepsPerUpdate = 24

    private var originX: Double?
    private var originY: Double?
    private var sentColumns = 0
    private var sentLines = 0

    public init(columnWidth: Double = 9, lineHeight: Double = 22) {
        self.columnWidth = columnWidth.isFinite && columnWidth > 0 ? columnWidth : 9
        self.lineHeight = lineHeight.isFinite && lineHeight > 0 ? lineHeight : 22
    }

    public var isActive: Bool { originX != nil }

    /// The drag began at a point (the text view's space).
    public mutating func begin(x: Double, y: Double) {
        guard x.isFinite, y.isFinite else { return }
        originX = x
        originY = y
        sentColumns = 0
        sentLines = 0
    }

    /// The drag is at a point: the presses that bring the Mac's caret
    /// level with it (sideways first).
    public mutating func move(x: Double, y: Double) -> [RemoteKey] {
        guard let originX, let originY, x.isFinite, y.isFinite else { return [] }
        let columns = Int(((x - originX) / columnWidth).rounded(.towardZero))
        let lines = Int(((y - originY) / lineHeight).rounded(.towardZero))
        var keys: [RemoteKey] = []
        let sideways = columns - sentColumns
        let across = min(abs(sideways), Self.maximumStepsPerUpdate)
        keys += Array(repeating: sideways < 0 ? .left : .right, count: across)
        sentColumns += sideways < 0 ? -across : across
        let vertical = lines - sentLines
        let down = min(abs(vertical), Self.maximumStepsPerUpdate - across)
        keys += Array(repeating: vertical < 0 ? .up : .down, count: down)
        sentLines += vertical < 0 ? -down : down
        return keys
    }

    /// The finger lifted.
    public mutating func end() {
        originX = nil
        originY = nil
        sentColumns = 0
        sentLines = 0
    }
}

// MARK: - Synced caret

/// What synced Live draws for the Mac's caret and selection itself. With
/// the keyboard up, the text view shows its own caret and selection (the
/// Mac's, set on it); without it (the keyboard hidden, a hardware keyboard
/// typing elsewhere, the joystick driving), UIKit draws neither, so the
/// panel marks them: a ⇧-joystick selection shows in the field, not only
/// on the Mac (build 31 bug 5).
public enum SyncedCaretMark: Equatable, Sendable {
    case none
    /// A caret before this UTF-16 offset of the field's text.
    case caret(Int)
    case selection(TextRange)

    public static func mark(isSynced: Bool, fieldHasFocus: Bool, selection: TextRange, textLength: Int) -> SyncedCaretMark {
        guard isSynced, !fieldHasFocus else { return .none }
        let length = max(0, textLength)
        let start = min(max(0, selection.start), length)
        let end = min(max(start, selection.end), length)
        return end > start ? .selection(TextRange(start: start, length: end - start)) : .caret(start)
    }
}
