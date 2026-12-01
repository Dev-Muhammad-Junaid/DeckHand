//
//  Owner31TypePanelTests.swift
//  PixelHandCoreTests
//
//  The rules behind the owner's build 31 Type panel findings
//  (`Integration/LANE-owner31-typepanel.md`): the status in the header
//  chip (bug 2), Send with a hardware keyboard (bug 4), the caret in blind
//  and synced Live (bug 5), latched and locked modifiers (bug 7), the
//  paste toast (bug 8), the loupe's place and pan (bug 9), Compose in a
//  narrow panel (bug 10), shortcut hints (bug 11) and the numpad's line
//  in a synced app.
//

import Foundation
import Testing
@testable import PixelHandCore

// MARK: - Bug 2: status in the header chip

@Suite("Live's status lives in the header chip (build 31 bug 2)")
struct TypeStatusChipTests {
    @Test("Each badge reads as a dot and a short word beside the app")
    func words() {
        let cases: [(SyncBadge, String, TypeStatusChip.Tone)] = [
            (.sync, "Sync", .live), (.sending, "Sending", .busy),
            (.macWins, "Mac wins", .warning), (.blind, "Blind", .dim),
        ]
        for (badge, word, tone) in cases {
            let chip = TypeStatusChip.make(mode: .live, hasSync: true, badge: badge, isSecure: false, readability: .yes, frontApp: "TextEdit")
            #expect(chip?.word == word)
            #expect(chip?.tone == tone)
            #expect(chip?.caption == "TextEdit · ● \(word)")
            #expect(chip?.spokenLabel == badge.spokenLabel)
        }
    }

    @Test("Blind carries the Mac's reason for the tap-to-explain, never the field")
    func blindReason() {
        let chip = TypeStatusChip.make(mode: .live, hasSync: true, badge: .blind, isSecure: false, readability: .webOff(app: "Claude", bundleID: "com.anthropic.claudefordesktop", denied: false), frontApp: "Claude")
        #expect(chip?.caption == "Claude · ● Blind")
        #expect(chip?.reason == "Web text is off for Claude")
        #expect(chip?.explanation.hasPrefix("Web text is off for Claude.") == true)
        #expect(chip?.explanation.contains("Keys still go to Claude") == true)
    }

    @Test("A secure field reads Secure, whatever the badge")
    func secure() {
        for badge in SyncBadge.allCases {
            let chip = TypeStatusChip.make(mode: .live, hasSync: true, badge: badge, isSecure: true, readability: .secure, frontApp: "Safari")
            #expect(chip?.kind == .secure)
            #expect(chip?.caption == "Safari · ● Secure")
            #expect(chip?.explanation.contains("dots") == true)
            #expect(chip?.spokenLabel.hasPrefix("Secure") == true)
        }
    }

    @Test("Compose and the classic layout (no sync) show no status")
    func none() {
        #expect(TypeStatusChip.make(mode: .compose, hasSync: true, badge: .sync, isSecure: false, readability: .yes, frontApp: "TextEdit") == nil)
        #expect(TypeStatusChip.make(mode: .live, hasSync: false, badge: .blind, isSecure: false, readability: nil, frontApp: "TextEdit") == nil)
    }

    @Test("An unknown or blank app reads Mac")
    func unknownApp() {
        #expect(TypeStatusChip.make(mode: .live, hasSync: true, badge: .sync, isSecure: false, readability: .yes, frontApp: nil)?.caption == "Mac · ● Sync")
        #expect(TypeStatusChip.make(mode: .live, hasSync: true, badge: .sync, isSecure: false, readability: .yes, frontApp: "  ")?.app == "Mac")
    }
}

// MARK: - Bug 4 and the numpad's line

@Suite("Send with a hardware keyboard, and the numpad's line (build 31 bug 4, suggestion)")
struct Owner31LayoutTests {
    @Test("Compose with a hardware keyboard keeps +⏎ and Send at every width and height")
    func hardwareCompose() {
        for width in stride(from: 360.0, through: 760, by: 40) {
            let probe = TypePanelLayout(width: 1180, height: 820, keyboard: .hardware, panelWidth: width, mode: .compose)
            for height in stride(from: probe.heightRange.lowerBound, through: probe.heightRange.upperBound, by: 20) {
                let layout = TypePanelLayout(width: 1180, height: 820, keyboard: .hardware, panelWidth: width, panelHeight: height, mode: .compose)
                #expect(layout.body == .keysOnly)
                #expect(layout.actionCells.map(\.action) == [.sendReturn, .send], "w\(width) h\(height)")
                #expect(layout.shows(.actions))
                #expect((layout.grid(.field)?.rect.width ?? 0) >= TypePanelLayout.fieldMinimumWidth - 0.5, "w\(width) h\(height)")
            }
        }
    }

    @Test("Numpad in synced Live shows a one-line field across the top, no buttons")
    func liveLine() {
        for width in stride(from: 360.0, through: 760, by: 40) {
            let synced = TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: width, showsNumpad: true, mode: .live, liveLine: true)
            #expect(synced.showsFieldRow)
            let field = try! #require(synced.grid(.field))
            #expect(field.rect.y == 0)
            #expect(abs(field.rect.width - (width - 2 * TypePanelLayout.padding)) < 0.5)
            #expect(TypePanelLayout.lines(forFieldHeight: field.rect.height) == 1)
            #expect(!synced.shows(.actions))
            #expect(synced.shows(.numpad) && synced.shows(.arrows))
            #expect(synced.grid(.arrows)!.rect.minY >= field.rect.maxY)
            // Blind: as before, only the arrows and the numpad.
            let blind = TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: width, showsNumpad: true, mode: .live)
            #expect(!blind.showsFieldRow)
            #expect(!blind.shows(.field))
            #expect(synced.panelHeight > blind.panelHeight)
        }
    }

    @Test("Compose's numpad row keeps +⏎ and Send; liveLine changes nothing in Compose or without the numpad")
    func composeUnchanged() {
        let compose = TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: 480, showsNumpad: true, mode: .compose, liveLine: true)
        #expect(compose.actionCells.map(\.action) == [.sendReturn, .send])
        let plain = TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: 480, mode: .live, liveLine: true)
        #expect(plain == TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: 480, mode: .live) || plain.blocks == TypePanelLayout(width: 1180, height: 820, keyboard: .none, panelWidth: 480, mode: .live).blocks)
        #expect(!plain.showsFieldRow)
    }
}

/// The Mac's field, as macOS moves and edits it, for replaying blind steps.
private struct MacFieldModel {
    var text: [Character]
    var caret: Int
    var anchor: Int

    mutating func apply(_ steps: [BlindTypingStep]) {
        for step in steps {
            switch step {
            case let .keys(chord):
                let shift = chord.first == "shift"
                let key = chord.last!
                let lo = min(caret, anchor), hi = max(caret, anchor)
                switch key {
                case "left":
                    if !shift, lo != hi { caret = lo } else { caret = max(0, caret - 1) }
                case "right":
                    if !shift, lo != hi { caret = hi } else { caret = min(text.count, caret + 1) }
                case "delete":
                    if lo != hi { text.removeSubrange(lo..<hi); caret = lo } else if caret > 0 { text.remove(at: caret - 1); caret -= 1 }
                default: Issue.record("unexpected key \(key)")
                }
                if !shift || key == "delete" { anchor = caret }
            case let .edit(edit):
                let lo = min(caret, anchor), hi = max(caret, anchor)
                if lo != hi { text.removeSubrange(lo..<hi); caret = lo }
                for _ in 0..<edit.deletes where caret > 0 { text.remove(at: caret - 1); caret -= 1 }
                text.insert(contentsOf: Array(edit.insert), at: caret)
                caret += edit.insert.count
                anchor = caret
            }
        }
    }
}

/// A small seeded generator, so the fuzz is the same every run.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Bug 5: the blind caret

@Suite("Blind Live's caret follows the Mac's inside what was typed (build 31 bug 5)")
struct BlindCaretBufferTests {
    @Test("Typing at the end sends the text only")
    func typingAtEnd() {
        var buffer = BlindCaretBuffer()
        let r1 = buffer.plan(to: "hi", selection: .caret(2))
        #expect(r1 == [.edit(TypingEdit(deletes: 0, insert: "hi"))])
        let r2 = buffer.plan(to: "hi there", selection: .caret(8))
        #expect(r2 == [.edit(TypingEdit(deletes: 0, insert: " there"))])
        #expect(buffer.text == "hi there")
        #expect(buffer.selection == .caret(8))
    }

    @Test("← and → move the field's caret; typing then lands there on the Mac")
    func arrowsThenType() {
        var buffer = BlindCaretBuffer(text: "helo")
        let r3 = buffer.keysSent(["left"])
        #expect(r3 == .moved)
        #expect(buffer.selection == .caret(3))
        // The field inserts "l" at 3: the Mac's caret is already there.
        let r4 = buffer.plan(to: "hello", selection: .caret(4))
        #expect(r4 == [.edit(TypingEdit(deletes: 0, insert: "l"))])
        #expect(buffer.selection == .caret(4))
    }

    @Test("A Backspace mid-text deletes the character before the caret, even among repeats")
    func backspaceRepeats() {
        var buffer = BlindCaretBuffer(text: "hello")
        buffer.keysSent(["left"])
        buffer.keysSent(["left"]) // he l|lo → caret 3
        #expect(buffer.selection == .caret(3))
        let r5 = buffer.plan(to: "helo", selection: .caret(2))
        #expect(r5 == [.edit(TypingEdit(deletes: 1, insert: ""))])
        #expect(buffer.selection == .caret(2))
    }

    @Test("Autocorrect before the caret replaces only what changed and comes back")
    func autocorrect() {
        var buffer = BlindCaretBuffer(text: "teh ")
        let r6 = buffer.plan(to: "the ", selection: .caret(4))
        #expect(r6 == [.keys(["left"]), .edit(TypingEdit(deletes: 2, insert: "he")), .keys(["right"])])
        #expect(buffer.selection == .caret(4))
        // A word typed at the end then corrected: Backspaces and the word.
        var word = BlindCaretBuffer(text: "I recieve")
        let corrected = word.plan(to: "I receive", selection: .caret(9))
        #expect(corrected == [.keys(["left"]), .keys(["left"]), .edit(TypingEdit(deletes: 2, insert: "ei")), .keys(["right"]), .keys(["right"])])
        #expect(word.text == "I receive" && word.selection == .caret(9))
    }

    @Test("A tap moves the Mac's caret with arrows")
    func tap() {
        var buffer = BlindCaretBuffer(text: "abcdef")
        let steps = buffer.plan(to: "abcdef", selection: .caret(2))
        #expect(steps == Array(repeating: .keys(["left"]), count: 4))
        let r7 = buffer.plan(to: "abcdef", selection: .caret(5))
        #expect(r7 == Array(repeating: .keys(["right"]), count: 3))
    }

    @Test("An edit away from the caret walks there and back")
    func editElsewhere() {
        var buffer = BlindCaretBuffer(text: "one two")
        // The caret is at the end (7); the field replaces "one" with "1"
        // and keeps the caret at the end (now 5).
        let steps = buffer.plan(to: "1 two", selection: .caret(5))
        #expect(steps == Array(repeating: .keys(["left"]), count: 4) + [.edit(TypingEdit(deletes: 3, insert: "1"))] + Array(repeating: .keys(["right"]), count: 4))
        #expect(buffer.selection == .caret(5))
    }

    @Test("⇧ arrows select; typing replaces the selection on both sides")
    func shiftSelect() {
        var buffer = BlindCaretBuffer(text: "abc")
        let r8 = buffer.keysSent(["shift", "left"])
        #expect(r8 == .moved)
        let r9 = buffer.keysSent(["shift", "left"])
        #expect(r9 == .moved)
        #expect(buffer.selection == CharacterSpan(start: 1, length: 2))
        let r10 = buffer.plan(to: "aX", selection: .caret(2))
        #expect(r10 == [.edit(TypingEdit(deletes: 0, insert: "X"))])
        #expect(buffer.text == "aX")
        #expect(buffer.selection == .caret(2))
    }

    @Test("Deleting a selection is one ⌫; ← with a selection collapses to its start")
    func selectionKeys() {
        var buffer = BlindCaretBuffer(text: "abcd")
        buffer.keysSent(["shift", "left"])
        buffer.keysSent(["shift", "left"])
        let r11 = buffer.plan(to: "ab", selection: .caret(2))
        #expect(r11 == [.keys(["delete"])])
        var other = BlindCaretBuffer(text: "abcd")
        other.keysSent(["shift", "left"])
        let r12 = other.keysSent(["left"])
        #expect(r12 == .moved)
        #expect(other.selection == .caret(3))
        other.keysSent(["shift", "left"])
        let r13 = other.keysSent(["right"])
        #expect(r13 == .moved)
        #expect(other.selection == .caret(3))
    }

    @Test("A selection made in the field goes out as ⇧→ presses")
    func fieldSelection() {
        var buffer = BlindCaretBuffer(text: "abcdef")
        let steps = buffer.plan(to: "abcdef", selection: CharacterSpan(start: 1, length: 2))
        #expect(steps == Array(repeating: .keys(["left"]), count: 5) + Array(repeating: .keys(["shift", "right"]), count: 2))
        #expect(buffer.selection == CharacterSpan(start: 1, length: 2))
    }

    @Test("Moves the field can't follow start it fresh")
    func freshStarts() {
        let chords: [[String]] = [
            ["up"], ["down"], ["home"], ["end"], ["pageup"], ["pagedown"],
            ["option", "left"], ["cmd", "right"], ["tab"], ["return"], ["escape"],
            ["cmd", "v"], ["shift", "option", "left"], ["bogus", "left"],
        ]
        for chord in chords {
            var buffer = BlindCaretBuffer(text: "abc")
            let r14 = buffer.keysSent(chord)
            #expect(r14 == .freshStart, "\(chord)")
            #expect(buffer.isEmpty)
            #expect(buffer.selection == .caret(0))
        }
        // Out of the text either way.
        var start = BlindCaretBuffer(text: "ab")
        start.keysSent(["left"])
        start.keysSent(["left"])
        let r15 = start.keysSent(["left"])
        #expect(r15 == .freshStart)
        var end = BlindCaretBuffer(text: "ab")
        let r16 = end.keysSent(["right"])
        #expect(r16 == .freshStart)
        var empty = BlindCaretBuffer()
        let r17 = empty.keysSent(["shift", "right"])
        #expect(r17 == .freshStart)
    }

    @Test("⌫ and ⌦ from the keys edit the field at the caret; at its ends nothing here changes")
    func deleteKeys() {
        var buffer = BlindCaretBuffer(text: "abc")
        buffer.keysSent(["left"])
        let r18 = buffer.keysSent(["delete"])
        #expect(r18 == .moved)
        #expect(buffer.text == "ac")
        let r19 = buffer.keysSent(["forwarddelete"])
        #expect(r19 == .moved)
        #expect(buffer.text == "a")
        let r20 = buffer.keysSent(["forwarddelete"])
        #expect(r20 == .unchanged)
        var start = BlindCaretBuffer()
        let r21 = start.keysSent(["delete"])
        #expect(r21 == .unchanged)
        let r22 = start.keysSent(["shift"])
        #expect(r22 == .unchanged)
    }

    @Test("The numpad's text lands at the caret")
    func numpadText() {
        var buffer = BlindCaretBuffer(text: "13")
        buffer.keysSent(["left"])
        let r23 = buffer.textSent("2")
        #expect(r23 == .moved)
        #expect(buffer.text == "123")
        #expect(buffer.selection == .caret(2))
    }

    @Test("Replaying the steps on a model of the Mac gives the field's text and caret")
    func replay() {
        let before = Array("PRE ")
        let after = Array(" POST")
        var mac = MacFieldModel(text: before + after, caret: before.count, anchor: before.count)
        var buffer = BlindCaretBuffer()
        let edits: [(String, CharacterSpan)] = [
            ("hello", .caret(5)), ("hello", .caret(2)), ("heXllo", .caret(3)),
            ("heXllo world", .caret(12)), ("heXlo world", .caret(3)),
            ("heXlo world", CharacterSpan(start: 6, length: 5)), ("heXlo earth", .caret(11)),
            ("Hello earth", .caret(11)), ("Hello earth", .caret(0)), ("> Hello earth", .caret(2)),
        ]
        for (text, selection) in edits {
            mac.apply(buffer.plan(to: text, selection: selection))
            #expect(String(mac.text) == String(before) + text + String(after), "\(text)")
            #expect(min(mac.caret, mac.anchor) == before.count + selection.start, "\(text)")
            #expect(abs(mac.caret - mac.anchor) == selection.length, "\(text)")
        }
    }

    @Test("Random edits, taps and selections replay exactly on the Mac (seeded)")
    func fuzz() {
        var rng = SeededGenerator(state: 31)
        let alphabet = Array("aab l o\u{e9}🙂")
        for round in 0..<200 {
            let prefix = Array("<<")
            let suffix = Array(">>")
            var mac = MacFieldModel(text: prefix + suffix, caret: prefix.count, anchor: prefix.count)
            var buffer = BlindCaretBuffer()
            var field: [Character] = []
            var selection = CharacterSpan.caret(0)
            for _ in 0..<12 {
                switch Int.random(in: 0..<4, using: &rng) {
                case 0, 1:
                    // Type over the selection (an insert, a ⌫, a paste).
                    let typed = (0..<Int.random(in: 0...3, using: &rng)).map { _ in alphabet.randomElement(using: &rng)! }
                    var lo = selection.start, hi = selection.end
                    if typed.isEmpty, lo == hi, lo > 0 { lo -= 1 }
                    field.replaceSubrange(lo..<hi, with: typed)
                    selection = .caret(lo + typed.count)
                case 2:
                    // Autocorrect somewhere before the caret.
                    guard selection.start > 0 else { continue }
                    let lo = Int.random(in: 0..<selection.start, using: &rng)
                    let hi = Int.random(in: lo...selection.start, using: &rng)
                    let typed = (0..<Int.random(in: 1...3, using: &rng)).map { _ in alphabet.randomElement(using: &rng)! }
                    field.replaceSubrange(lo..<hi, with: typed)
                    selection = .caret(selection.start - (hi - lo) + typed.count)
                default:
                    // A tap or a selection.
                    let start = Int.random(in: 0...field.count, using: &rng)
                    selection = CharacterSpan(start: start, length: Int.random(in: 0...(field.count - start), using: &rng))
                }
                mac.apply(buffer.plan(to: String(field), selection: selection))
                #expect(mac.text == prefix + field + suffix, "round \(round)")
                #expect(min(mac.caret, mac.anchor) == prefix.count + selection.start, "round \(round)")
                #expect(abs(mac.caret - mac.anchor) == selection.length, "round \(round)")
                #expect(buffer.text == String(field) && buffer.selection == selection)
            }
        }
    }

    @Test("Cutting back never drops what's before the caret's window")
    func trimming() {
        var buffer = BlindCaretBuffer(text: String(repeating: "a", count: 450))
        let r24 = buffer.trimmed()
        #expect(r24)
        #expect(buffer.count == BlindCaretBuffer.keep)
        #expect(buffer.selection == .caret(BlindCaretBuffer.keep))
        var early = BlindCaretBuffer(text: String(repeating: "b", count: 450))
        _ = early.plan(to: early.text, selection: .caret(10))
        let r25 = early.trimmed()
        #expect(r25)
        #expect(early.selection == .caret(0))
        #expect(early.count == 440)
        var short = BlindCaretBuffer(text: "abc")
        let r26 = short.trimmed()
        #expect(!r26)
    }
}

@Suite("A space-bar drag sends arrows in blind Live (build 31 bug 5)")
struct FloatingCaretStepperTests {
    @Test("Sideways a column at a time, up and down a line at a time")
    func steps() {
        var stepper = FloatingCaretStepper(columnWidth: 10, lineHeight: 20)
        let notBegun = stepper.move(x: 50, y: 0)
        #expect(notBegun.isEmpty)
        stepper.begin(x: 100, y: 100)
        #expect(stepper.isActive)
        let r27 = stepper.move(x: 109, y: 100)
        #expect(r27.isEmpty)
        let r28 = stepper.move(x: 131, y: 100)
        #expect(r28 == [.right, .right, .right])
        let r29 = stepper.move(x: 112, y: 100)
        #expect(r29 == [.left, .left])
        let r30 = stepper.move(x: 112, y: 141)
        #expect(r30 == [.down, .down])
        let r31 = stepper.move(x: 89, y: 79)
        #expect(r31 == [.left, .left, .up, .up, .up])
        stepper.end()
        #expect(!stepper.isActive)
        let r32 = stepper.move(x: 300, y: 300)
        #expect(r32.isEmpty)
    }

    @Test("A jump sends at most the cap at once; the rest follows")
    func capped() {
        var stepper = FloatingCaretStepper(columnWidth: 1, lineHeight: 1)
        stepper.begin(x: 0, y: 0)
        let first = stepper.move(x: 100, y: 0)
        #expect(first.count == FloatingCaretStepper.maximumStepsPerUpdate)
        var total = first.count
        while total < 100 {
            let more = stepper.move(x: 100, y: 0)
            #expect(!more.isEmpty)
            total += more.count
        }
        #expect(total == 100)
        let r33 = stepper.move(x: 100, y: 0)
        #expect(r33.isEmpty)
    }

    @Test("Bad sizes and points are ignored")
    func bad() {
        var stepper = FloatingCaretStepper(columnWidth: .nan, lineHeight: -1)
        #expect(stepper.columnWidth == 9 && stepper.lineHeight == 22)
        stepper.begin(x: .nan, y: 0)
        #expect(!stepper.isActive)
        stepper.begin(x: 0, y: 0)
        let r34 = stepper.move(x: .infinity, y: 0)
        #expect(r34.isEmpty)
    }
}

@Suite("Synced Live shows the Mac's caret and selection (build 31 bug 5)")
struct SyncedCaretMarkTests {
    @Test("Without the keyboard the panel marks the Mac's selection or caret")
    func marks() {
        #expect(SyncedCaretMark.mark(isSynced: true, fieldHasFocus: false, selection: PixelHandCore.TextRange(start: 2, length: 3), textLength: 10) == .selection(PixelHandCore.TextRange(start: 2, length: 3)))
        #expect(SyncedCaretMark.mark(isSynced: true, fieldHasFocus: false, selection: .caret(4), textLength: 10) == .caret(4))
        // Clamped to the text.
        #expect(SyncedCaretMark.mark(isSynced: true, fieldHasFocus: false, selection: PixelHandCore.TextRange(start: 8, length: 9), textLength: 10) == .selection(PixelHandCore.TextRange(start: 8, length: 2)))
        #expect(SyncedCaretMark.mark(isSynced: true, fieldHasFocus: false, selection: .caret(40), textLength: 10) == .caret(10))
    }

    @Test("With the keyboard UIKit draws it; blind draws nothing")
    func none() {
        #expect(SyncedCaretMark.mark(isSynced: true, fieldHasFocus: true, selection: PixelHandCore.TextRange(start: 2, length: 3), textLength: 10) == .none)
        #expect(SyncedCaretMark.mark(isSynced: false, fieldHasFocus: false, selection: PixelHandCore.TextRange(start: 2, length: 3), textLength: 10) == .none)
    }

    @Test("A ⇧-joystick selection the Mac reports reaches the field (reconciler)")
    func joystickSelection() {
        var reconciler = TextSyncReconciler()
        let field = FieldToken(7)
        func state(_ revision: UInt32, _ selection: PixelHandCore.TextRange) -> FocusedTextState {
            FocusedTextState(field: field, revision: revision, readable: .yes, window: TextWindow(start: 0, value: "hello world"), length: 11, selection: selection, canSetSelection: true, canEdit: true)
        }
        _ = reconciler.receive(state(1, .caret(11)), now: 0)
        // ⇧← ×5 from the joystick, through the queue.
        var effects: [TextSyncReconciler.Effect] = []
        for index in 0..<5 {
            effects += reconciler.localRaw(.keys(["shift", "left"]), now: 0.01 * Double(index))
        }
        #expect(effects.filter { if case .sendRaw = $0 { true } else { false } }.count == 5)
        let shown = reconciler.receive(state(2, PixelHandCore.TextRange(start: 6, length: 5)), now: 0.3)
        #expect(shown.contains(.show(text: "hello world", selection: PixelHandCore.TextRange(start: 6, length: 5))))
        #expect(reconciler.selection == PixelHandCore.TextRange(start: 6, length: 5))
        #expect(SyncedCaretMark.mark(isSynced: reconciler.isSynced, fieldHasFocus: false, selection: reconciler.selection, textLength: 11) == .selection(PixelHandCore.TextRange(start: 6, length: 5)))
    }
}

// MARK: - Bugs 7, 8, 11

@Suite("Modifier chips, the toast and shortcut hints (build 31 bugs 7, 8, 11)")
struct Owner31ChromeTests {
    @Test("Once is tinted; locked is filled with a lock; off is plain")
    func modifierLooks() {
        var latch = ModifierLatch()
        #expect(ModifierChipLook(latch.state(.command)) == .off)
        latch.tap(.command)
        let once = ModifierChipLook(latch.state(.command))
        #expect(once == .once && once.isTinted && !once.isFilled && !once.showsLock)
        latch.tap(.command)
        let locked = ModifierChipLook(latch.state(.command))
        #expect(locked == .locked && locked.isFilled && locked.showsLock && !locked.isTinted)
        #expect(once != locked)
        // Used up: once goes, locked stays.
        latch.tap(.shift)
        latch.consume()
        #expect(ModifierChipLook(latch.state(.shift)) == .off)
        #expect(ModifierChipLook(latch.state(.command)) == .locked)
    }

    @Test("The paste toast times out; the sync note shows when no toast does")
    func toast() {
        let toast = TypePanelToast(text: "Too long to send: the Mac takes up to 64 KB of text.", shownAt: 10)
        #expect(toast.isVisible(now: 10))
        #expect(toast.isVisible(now: 10 + TypePanelToast.duration - 0.01))
        #expect(!toast.isVisible(now: 10 + TypePanelToast.duration))
        #expect(!toast.isVisible(now: 9))
        #expect(TypePanelToast.duration >= 2 && TypePanelToast.duration <= 5)
        #expect(TypePanelToast.current(paste: toast, syncNote: "note", now: 11) == toast.text)
        #expect(TypePanelToast.current(paste: toast, syncNote: "note", now: 20) == "note")
        #expect(TypePanelToast.current(paste: toast, syncNote: nil, now: 20) == nil)
        #expect(TypePanelToast.current(paste: nil, syncNote: nil, now: 0) == nil)
    }

    @Test("Shortcut hints only with a hardware keyboard")
    func hints() {
        #expect(ShortcutHints.chord("⌘C", hardwareKeyboard: true) == "⌘C")
        #expect(ShortcutHints.chord("⌘C", hardwareKeyboard: false) == nil)
        #expect(ShortcutHints.chord(nil, hardwareKeyboard: true) == nil)
        #expect(ShortcutHints.chord("", hardwareKeyboard: true) == nil)
        #expect(ShortcutHints.shows(hardwareKeyboard: true))
        #expect(!ShortcutHints.shows(hardwareKeyboard: false))
    }
}

// MARK: - Bug 9: the loupe

@Suite("The loupe keeps clear of the header and the mirror's status (build 31 bug 9)")
struct Owner31LoupeTests {
    /// iPad Air 11" landscape: the safe room, the shell header across the
    /// top and the mirror's status line under it.
    let geometry = TypePanelGeometry(
        container: PanelRect(x: 0, y: 24, width: 1180, height: 776),
        windowWidth: 1180, windowHeight: 820, keyboardMinY: nil, dockMinY: 740
    )
    let header = PanelRect(x: 0, y: 24, width: 1180, height: 56)
    let status = PanelRect(x: 96, y: 92, width: 320, height: 28)

    @Test("A panel near the top flips the loupe below it")
    func flips() {
        let panel = PanelRect(x: 300, y: 180, width: 560, height: 220)
        let height = TypePanelGeometry.loupeHeight(panelWidth: 560)
        // Room above (180 − 24 − 8 = 148 ≥ 168? no) — use a panel lower down.
        let high = PanelRect(x: 300, y: 230, width: 560, height: 220)
        let old = try! #require(geometry.loupeFrame(panel: high))
        #expect(old.maxY <= high.minY) // the old rule: above, over the header
        #expect(old.intersects(header))
        let loupe = try! #require(geometry.loupeFrame(panel: high, keepClear: [header, status]))
        #expect(loupe.minY >= high.maxY)
        #expect(!loupe.intersects(header) && !loupe.intersects(status))
        #expect(loupe.height == height)
        _ = panel
    }

    @Test("A panel low down keeps the loupe above it when that's clear")
    func staysAbove() {
        let low = PanelRect(x: 300, y: 500, width: 560, height: 220)
        let loupe = try! #require(geometry.loupeFrame(panel: low, keepClear: [header, status]))
        #expect(loupe.maxY <= low.minY)
        #expect(loupe == geometry.loupeFrame(panel: low))
    }

    @Test("It never covers the header or the status line where any place is clear")
    func sweep() {
        for y in stride(from: 24.0, through: 520, by: 8) {
            for x in [0.0, 120, 300, 620] {
                let panel = PanelRect(x: x, y: y, width: 560, height: 220)
                guard let loupe = geometry.loupeFrame(panel: panel, keepClear: [header, status]) else { continue }
                // Where neither side has room for the minimum below the
                // header, the fallback may overlap; elsewhere never.
                let belowRoom = 740 - 8 - panel.maxY - 8
                let aboveRoom = panel.minY - 8 - status.maxY
                if belowRoom >= TypePanelGeometry.loupeMinimumHeight || aboveRoom >= TypePanelGeometry.loupeMinimumHeight {
                    #expect(!loupe.intersects(header), "y \(y) x \(x)")
                    #expect(!loupe.intersects(status), "y \(y) x \(x)")
                    #expect(loupe.height >= TypePanelGeometry.loupeMinimumHeight)
                    #expect(!loupe.intersects(panel))
                }
            }
        }
    }

    @Test("Small caret steps jump; a move to elsewhere eases")
    func pan() {
        let crop = LoupeRect(x: 0.2, y: 0.3, width: 0.3, height: 0.1)
        #expect(!FocusLoupe.easesPan(from: nil, to: crop))
        #expect(!FocusLoupe.easesPan(from: crop, to: LoupeRect(x: 0.22, y: 0.3, width: 0.3, height: 0.1)))
        #expect(FocusLoupe.easesPan(from: crop, to: LoupeRect(x: 0.6, y: 0.3, width: 0.3, height: 0.1)))
        #expect(FocusLoupe.easesPan(from: crop, to: LoupeRect(x: 0.2, y: 0.6, width: 0.3, height: 0.1)))
        #expect(FocusLoupe.easesPan(from: crop, to: LoupeRect(x: 0.2, y: 0.3, width: 0.5, height: 0.15)))
    }
}

// MARK: - Bug 10: Compose in a narrow panel

@Suite("Compose in a narrow panel (build 31 bug 10)")
struct Owner31NarrowComposeTests {
    @Test("The placeholder shortens in a narrow field")
    func placeholder() {
        #expect(TypeMode.compose.placeholder(fieldWidth: 144) == "Type, then Send")
        #expect(TypeMode.compose.placeholder(fieldWidth: 400) == TypeMode.compose.placeholder)
        #expect(TypeMode.live.placeholder(fieldWidth: 144) == TypeMode.live.placeholder)
        #expect(TypeMode.compose.placeholder(fieldWidth: .nan) == TypeMode.compose.placeholder)
    }

    @Test("At the narrowest Compose panels the field is narrow enough to need it, and never under its minimum")
    func narrowField() {
        for width in stride(from: 360.0, through: 456, by: 8) {
            let layout = TypePanelLayout(width: 1180, height: 820, keyboard: .software, keyboardOverlap: 400, panelWidth: width, mode: .compose)
            let field = layout.fieldWidth
            #expect(field >= TypePanelLayout.fieldMinimumWidth - 0.5)
            if width == 360 { #expect(field < TypeMode.shortPlaceholderWidth) }
            // The mode switch gets its row (two-row header) below the one-row width.
            #expect(layout.headerRows == (width >= TypePanelLayout.oneRowHeaderMinimumWidth ? 1 : 2))
        }
    }
}
