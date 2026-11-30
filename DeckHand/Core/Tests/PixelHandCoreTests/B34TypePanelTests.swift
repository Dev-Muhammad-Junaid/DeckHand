//
//  B34TypePanelTests.swift
//  PixelHandCoreTests
//
//  Build 33 walk bugs in the Type panel (lane b34-typepanel):
//  B, the synced field's scroll (a tap at its visible start landed on the
//  second line); E, Accept ⇥'s result in the synced field (the raw-key
//  path); and the headerless field row's compact Live │ Compose toggle.
//

import Foundation
@testable import PixelHandCore
import Testing

// MARK: - B: the synced field shows its text from the top

@Suite("B: the synced Live field shows its text from the top")
struct SyncedFieldScrollTests {
    /// A field like the app's: 10 pt insets, 20 pt lines.
    let inset = 10.0
    let line = 20.0

    func metrics(lines: Int, visibleLines: Int, lineHeight: Double? = nil) -> TextSyncFieldScroll.Metrics {
        let line = lineHeight ?? self.line
        return TextSyncFieldScroll.Metrics(
            contentHeight: 2 * inset + Double(lines) * line,
            viewportHeight: 2 * inset + Double(visibleLines) * line,
            insetTop: inset,
            insetBottom: inset,
            lineHeight: line
        )
    }

    /// The caret's rect on line `k` (1-based).
    func caret(line k: Int, lineHeight: Double? = nil) -> (Double, Double) {
        let line = lineHeight ?? self.line
        return (inset + Double(k - 1) * line, inset + Double(k) * line)
    }

    func offset(_ m: TextSyncFieldScroll.Metrics, caretLine k: Int?) -> Double {
        guard let k else { return TextSyncFieldScroll.offset(m, caretMinY: nil, caretMaxY: nil) }
        let (minY, maxY) = caret(line: k, lineHeight: m.lineHeight)
        return TextSyncFieldScroll.offset(m, caretMinY: minY, caretMaxY: maxY)
    }

    /// The line a tap `y` points below the field's visible top lands on
    /// (1-based), at content offset `offset`.
    func lineAt(viewY y: Double, offset: Double, lineHeight: Double? = nil) -> Int {
        let line = lineHeight ?? self.line
        return Int(((offset + y - inset) / line).rounded(.down)) + 1
    }

    @Test("Text that fits shows from the top, wherever the caret is")
    func fits() {
        let m = metrics(lines: 2, visibleLines: 3)
        #expect(m.fits)
        for k in 1...2 { #expect(offset(m, caretLine: k) == 0) }
    }

    @Test("The walk's case: a short wrapping document, the Mac's caret at its end")
    func walkCase() {
        // Four lines in a three-line field, the Mac's caret on the last:
        // one whole line down, so the caret's line shows in full.
        let m = metrics(lines: 4, visibleLines: 3)
        #expect(offset(m, caretLine: 4) == line)
        // The opening tap put the caret on a visible line: back to the top.
        #expect(offset(m, caretLine: 3) == 0)
        #expect(offset(m, caretLine: 2) == 0)
        // Now a tap at the visible start (the walk's 14 pt down) is on
        // the first line, where the caret goes to offset 0.
        #expect(lineAt(viewY: 14, offset: offset(m, caretLine: 2)) == 1)
        // Before the fix the field kept the one-line offset: the same tap
        // landed on line 2 ("…scratch: pixel Xhandtyping…").
        #expect(lineAt(viewY: 14, offset: line) == 2)
    }

    @Test("Scrolls by whole lines, only as far as the caret needs")
    func wholeLines() {
        let m = metrics(lines: 10, visibleLines: 3)
        for k in 1...10 {
            let value = offset(m, caretLine: k)
            #expect(value == Double(max(0, k - 3)) * line, "caret on line \(k)")
            // The caret's whole line is visible.
            let (minY, maxY) = caret(line: k)
            #expect(minY >= value && maxY <= value + m.viewportHeight)
            // A line never sits half under the top edge.
            #expect((value / line).rounded() * line == value)
        }
    }

    @Test("Real line heights (fractional) still land on line starts")
    func fractionalLines() {
        let lh = 20.287109375
        let m = metrics(lines: 6, visibleLines: 3, lineHeight: lh)
        for k in 1...6 {
            let value = offset(m, caretLine: k)
            let (minY, maxY) = caret(line: k, lineHeight: lh)
            #expect(minY >= value - 0.001 && maxY <= value + m.viewportHeight + 0.001, "caret on line \(k)")
            #expect(abs((value / lh).rounded() * lh - value) < 0.001)
        }
        #expect(offset(m, caretLine: 3) == 0)
    }

    @Test("A one-line field (the numpad's line) shows the caret's line")
    func oneLine() {
        let m = metrics(lines: 3, visibleLines: 1)
        #expect(offset(m, caretLine: 1) == 0)
        #expect(offset(m, caretLine: 2) == line)
        #expect(offset(m, caretLine: 3) == 2 * line)
    }

    @Test("Never past the end, never above the top; no caret shows the top")
    func bounds() {
        let m = metrics(lines: 5, visibleLines: 2)
        #expect(offset(m, caretLine: nil) == 0)
        // A caret rect past the text (stale) clamps to the end.
        let far = TextSyncFieldScroll.offset(m, caretMinY: 1000, caretMaxY: 1020)
        #expect(far == m.maximumOffset)
        #expect(TextSyncFieldScroll.offset(m, caretMinY: .nan, caretMaxY: .nan) == 0)
        let empty = TextSyncFieldScroll.Metrics(contentHeight: 40, viewportHeight: 0, insetTop: 10, insetBottom: 10, lineHeight: 20)
        #expect(TextSyncFieldScroll.offset(empty, caretMinY: 10, caretMaxY: 30) == 0)
    }

    @Test("Moves only past rounding")
    func needsMove() {
        #expect(!TextSyncFieldScroll.needsMove(from: 20.2, to: 20))
        #expect(TextSyncFieldScroll.needsMove(from: 20, to: 0))
    }
}

// MARK: - E: Accept ⇥'s result shows in the synced field

@Suite("E: what keys did on the Mac shows in the synced field")
struct AcceptAfterKeysTests {
    let field = FieldToken(34)

    func state(_ value: String, rev: UInt32, sel: Int? = nil) -> FocusedTextState {
        FocusedTextState(
            field: field,
            revision: rev,
            readable: .yes,
            window: TextWindow(start: 0, value: value),
            length: value.utf16.count,
            selection: .caret(sel ?? value.utf16.count),
            canSetSelection: true,
            canEdit: true
        )
    }

    func shown(_ effects: [TextSyncReconciler.Effect]) -> (String, PixelHandCore.TextRange)? {
        for case let .show(text, selection) in effects { return (text, selection) }
        return nil
    }

    /// The walk: "accept" typed and answered, then Accept ⇥.
    func typedAccept() -> TextSyncReconciler {
        var r = TextSyncReconciler()
        _ = r.receive(state("Hello ", rev: 1), now: 0)
        let out = r.localChange(text: "Hello accept", selection: .caret(12), composing: false, now: 1)
        var request: UInt32 = 0
        for case let .sendEdit(edit) in out { request = edit.request }
        _ = r.receive(state("Hello accept", rev: 2), now: 1.1)
        _ = r.receive(TextEditResult(field: field, request: request, outcome: .applied, revision: 2), now: 1.2)
        return r
    }

    @Test("The Tab goes, and the Mac's next state shows, despite a repeated selection callback")
    func tabShows() {
        var r = typedAccept()
        let pressed = r.localRaw(.keys(["tab"]), now: 2)
        #expect(pressed == [.sendRaw(.keys(["tab"]))])
        // UIKit repeats the caret it already has: not a move.
        #expect(r.localSelection(.caret(12), fieldText: "Hello accept", now: 2.05).isEmpty)
        let after = r.receive(state("Hello accept\t", rev: 3), now: 2.1)
        let show = try! #require(shown(after))
        #expect(show.0 == "Hello accept\t" && show.1 == .caret(13))
        _ = r.tick(now: 2.7)
        #expect(r.text == "Hello accept\t" && r.badge(now: 2.7) == .sync)
    }

    @Test("A Tab whose state comes after the raw timeout still shows")
    func lateState() {
        var r = typedAccept()
        _ = r.localRaw(.keys(["tab"]), now: 2)
        _ = r.tick(now: 2 + TextSyncReconciler.rawTimeout + 0.01)
        let late = r.receive(state("Hello accept\t", rev: 3), now: 3.5)
        #expect(shown(late)?.0 == "Hello accept\t")
    }

    @Test("A state with only the caret first, then the Tab's text: both show")
    func caretThenText() {
        var r = typedAccept()
        _ = r.localRaw(.keys(["tab"]), now: 2)
        _ = r.receive(state("Hello accept", rev: 3, sel: 12), now: 2.2)
        let text = r.receive(state("Hello accept\t", rev: 4), now: 2.4)
        #expect(shown(text)?.0 == "Hello accept\t")
    }

    @Test("Joystick ←: a repeated selection callback doesn't send the old caret back")
    func arrowNotUndone() {
        var r = TextSyncReconciler()
        _ = r.receive(state("abcdef", rev: 1), now: 0)
        #expect(r.localRaw(.keys(["left"]), now: 1) == [.sendRaw(.keys(["left"]))])
        _ = r.localSelection(.caret(6), fieldText: "abcdef", now: 1.02)
        let moved = r.receive(state("abcdef", rev: 2, sel: 5), now: 1.05)
        #expect(shown(moved)?.1 == .caret(5))
        let settled = r.tick(now: 1.7)
        for case let .sendSelect(select) in settled {
            Issue.record("Sent the caret back to \(select.range)")
        }
        #expect(r.selection == .caret(5))
    }

    @Test("A real caret move while keys are out still wins")
    func realMove() {
        var r = TextSyncReconciler()
        _ = r.receive(state("abcdef", rev: 1), now: 0)
        _ = r.localRaw(.keys(["left"]), now: 1)
        _ = r.localSelection(.caret(2), fieldText: "abcdef", now: 1.02)
        _ = r.receive(state("abcdef", rev: 2, sel: 5), now: 1.05)
        let settled = r.tick(now: 1.7)
        var sent: PixelHandCore.TextRange?
        for case let .sendSelect(select) in settled { sent = select.range }
        #expect(sent == .caret(2))
    }
}

// MARK: - The headerless field row's mode toggle

@Suite("No header: the field's row has a compact Live │ Compose toggle")
struct HeaderlessModeToggleTests {
    /// iPhone landscape with the keyboard up (no header), and others.
    static let phones: [(width: Double, height: Double, overlap: Double)] = [
        (874, 402, 200), (874, 402, 230), (852, 393, 200), (956, 440, 220), (932, 430, 210),
    ]

    @Test("Every headerless layout has the toggle; every layout with a header has none")
    func everyLayout() {
        for phone in Self.phones {
            for mode in TypeMode.allCases {
                for panel in [nil, 360.0, 420, 500, 600, 760] as [Double?] {
                    for height in [nil, 120.0, 200, 400] as [Double?] {
                        let layout = TypePanelLayout(
                            width: phone.width, height: phone.height, keyboard: .software,
                            keyboardOverlap: phone.overlap, panelWidth: panel, panelHeight: height, mode: mode
                        )
                        let tag = "\(phone) \(mode) panel \(panel ?? -1) height \(height ?? -1)"
                        #expect(!layout.showsHeader, "\(tag)")
                        #expect(layout.showsCompactModeSwitch, "\(tag)")
                        let flat = layout.fieldRowColumns.flatMap { $0 }
                        #expect(Set(flat) == Set(TypePanelLayout.FieldRowControl.allCases), "\(tag)")
                        #expect(flat.filter { $0 == .mode }.count == 1, "\(tag)")
                        // Close trails the field; the grip leads.
                        #expect(layout.fieldRowColumns.first?.first == .grip && layout.fieldRowColumns.last == [.close], "\(tag)")
                    }
                }
            }
        }
        for (width, height) in [(1180.0, 820.0), (820, 1180), (402, 874), (874, 402)] {
            let layout = TypePanelLayout(width: width, height: height, keyboard: .none)
            #expect(layout.showsHeader)
            #expect(layout.fieldRowColumns.isEmpty && !layout.showsCompactModeSwitch)
            #expect(layout.fieldTextMinimumWidth == layout.fieldWidth)
        }
    }

    @Test("A two-row field puts the toggle under the grip: the text loses no width")
    func stacksUnderGrip() {
        let layout = TypePanelLayout(width: 874, height: 402, keyboard: .software, keyboardOverlap: 200)
        let field = try! #require(layout.grid(.field))
        #expect(field.rect.height >= 88)
        #expect(layout.fieldRowColumns == [[.grip, .mode], [.target], [.close]])
        // The same three columns as before the toggle (grip, target, close).
        #expect(layout.fieldTextMinimumWidth == layout.fieldWidth - 3 * 48)
        // Each control keeps a 44 pt target: two stacked fit the field's height.
        #expect(field.rect.height >= 2 * TypePanelLayout.keyPitch)
    }

    @Test("A one-row field gives the toggle its own column")
    func ownColumn() {
        let layout = TypePanelLayout(width: 874, height: 402, keyboard: .software, keyboardOverlap: 200, panelWidth: 500)
        let field = try! #require(layout.grid(.field))
        #expect(field.rect.height < 88)
        #expect(layout.fieldRowColumns == [[.grip], [.mode], [.target], [.close]])
        #expect(layout.fieldTextMinimumWidth > 0)
    }

    @Test("Left in Compose with no header: the toggle reaches Live, which has Accept")
    func composeBackToAccept() {
        let compose = TypePanelLayout(width: 874, height: 402, keyboard: .software, keyboardOverlap: 200, mode: .compose)
        #expect(!compose.actionCells.contains { $0.action == .accept })
        #expect(compose.showsCompactModeSwitch)
        let next = TypeMode.compose.other
        #expect(next == .live && TypeMode.live.other == .compose)
        let live = TypePanelLayout(width: 874, height: 402, keyboard: .software, keyboardOverlap: 200, mode: next)
        #expect(live.actionCells.contains { $0.action == .accept })
        #expect(live.showsCompactModeSwitch)
        #expect(TypeMode.compose.compactToggleHint.hasPrefix("Switches to Live."))
    }
}
