//
//  B39SyncTests.swift
//  PixelHandCoreTests
//
//  Build 39, lane b39-sync: bug B on the iPad (a tap in the synced Live
//  field didn't place the caret), fourth attempt. Who owns the caret after
//  a tap (`TextSyncSelectionOwnership`), the field held to its scroll plan
//  (`TextSyncScrollPin`), and the caret trace's log lines.
//

import Foundation
import Testing
@testable import PixelHandCore

private let field = FieldToken(39)

private func state(_ value: String, rev: UInt32, sel: Int? = nil, length: Int? = nil, start: Int = 0) -> FocusedTextState {
    FocusedTextState(
        field: field,
        revision: rev,
        readable: .yes,
        window: TextWindow(start: start, value: value),
        length: length ?? (start + value.utf16.count),
        selection: .caret(start + (sel ?? value.utf16.count)),
        canSetSelection: true,
        canEdit: true
    )
}

/// Synced on `value`, the Mac's caret at its end (as the walks' scratch
/// document is after the QA reset).
private func synced(_ value: String, rev: UInt32 = 1) -> TextSyncReconciler {
    var r = TextSyncReconciler()
    _ = r.receive(state(value, rev: rev), now: 0)
    return r
}

private func sentEdit(_ effects: [TextSyncReconciler.Effect]) -> TextEditRequest? {
    for case let .sendEdit(edit) in effects { return edit }
    return nil
}

private func sentSelect(_ effects: [TextSyncReconciler.Effect]) -> TextSelectRequest? {
    for case let .sendSelect(select) in effects { return select }
    return nil
}

/// Types `typed` at the field's caret, as UIKit would: the text change.
private func type(_ typed: String, into r: inout TextSyncReconciler, now: Double) -> [TextSyncReconciler.Effect] {
    let units = Array(r.text.utf16)
    let at = min(r.selection.start, units.count)
    let before = String(decoding: units[..<at], as: UTF16.self)
    let after = String(decoding: units[(at + r.selection.length)...], as: UTF16.self)
    let text = before + typed + after
    return r.localChange(text: text, selection: .caret(at + typed.utf16.count), composing: false, now: now)
}

// MARK: - The ownership rule on its own

@Suite("Selection ownership: a local tap wins until the Mac acknowledges it (build 39)")
struct B39SelectionOwnershipTests {
    @Test("Nothing placed: the Mac's selection applies")
    func notOwned() {
        var o = TextSyncSelectionOwnership()
        #expect(o.macState(selection: .caret(3), now: 1) == .notOwned)
        #expect(!o.isOwned)
    }

    @Test("The Mac showing the placed selection acknowledges it, once")
    func acknowledged() {
        var o = TextSyncSelectionOwnership()
        o.placed(.caret(0), macSelection: .caret(40), baseRevision: 2, now: 1)
        #expect(o.owns(.caret(0)))
        #expect(o.macState(selection: .caret(0), now: 1.2) == .acknowledged)
        #expect(!o.isOwned)
        #expect(o.macState(selection: .caret(7), now: 1.3) == .notOwned)
    }

    @Test("The Mac's old caret never takes it back, however late (the build 38 clobber)")
    func staleEchoNeverWins() {
        var o = TextSyncSelectionOwnership()
        o.placed(.caret(0), macSelection: .caret(40), baseRevision: 2, now: 1)
        #expect(o.macState(selection: .caret(40), now: 1.1) == .keepLocal)
        #expect(o.macState(selection: .caret(40), now: 1.6) == .keepLocal)
        #expect(o.macState(selection: .caret(40), now: 30) == .keepLocal)
        #expect(o.isOwned)
    }

    @Test("A third selection: the Mac on its way within the grace, the Mac's own move after it")
    func thirdSelection() {
        var o = TextSyncSelectionOwnership()
        o.placed(.caret(0), macSelection: .caret(40), baseRevision: 2, now: 1)
        #expect(o.macState(selection: .caret(20), now: 1.2) == .keepLocal)
        #expect(o.macState(selection: .caret(12), now: 1 + TextSyncSelectionOwnership.settleGrace + 0.01) == .macMoved)
        #expect(!o.isOwned)
    }

    @Test("A second tap before the first is acknowledged keeps the Mac's original caret as the stale one")
    func secondTap() {
        var o = TextSyncSelectionOwnership()
        o.placed(.caret(5), macSelection: .caret(40), baseRevision: 2, now: 1)
        o.placed(.caret(0), macSelection: .caret(40), baseRevision: 2, now: 1.1)
        #expect(o.owned?.macBefore == .caret(40))
        // The first placement's echo, then the old caret: neither wins.
        #expect(o.macState(selection: .caret(5), now: 1.2) == .keepLocal)
        #expect(o.macState(selection: .caret(40), now: 3) == .keepLocal)
        #expect(o.macState(selection: .caret(0), now: 3.1) == .acknowledged)
    }

    @Test("Release ends it")
    func release() {
        var o = TextSyncSelectionOwnership()
        o.placed(.caret(0), macSelection: .caret(40), baseRevision: 2, now: 1)
        o.release()
        #expect(o.macState(selection: .caret(40), now: 2) == .notOwned)
    }
}

// MARK: - The reconciler with the rule

@Suite("Synced Live caret after a tap (build 39, bug B)")
struct B39TapThenTypeTests {
    /// The walks' scratch document (`test30`), the Mac's caret at its end.
    let doc = "Pixel Hand QA scratch: typing from the UI walk lands here.\n"

    @Test("A tap then type: the edit goes in at the tap")
    func tapThenType() {
        var r = synced(doc)
        let select = sentSelect(r.localSelection(.caret(0), fieldText: doc, now: 1))
        #expect(select?.range == .caret(0))
        #expect(r.ownsLocalSelection)
        // The Mac acknowledges.
        #expect(r.receive(state(doc, rev: 2, sel: 0), now: 1.1).isEmpty)
        #expect(!r.ownsLocalSelection)
        let edit = sentEdit(type("pixel hand", into: &r, now: 2))
        #expect(edit?.range == .caret(0))
        #expect(edit?.replacement == "pixel hand")
        #expect(r.text == "pixel hand" + doc)
    }

    @Test("A tap, the Mac's old caret echoed after the old 0.5 s grace, then type: still at the tap")
    func tapEchoThenType() {
        var r = synced(doc)
        let end = doc.utf16.count
        _ = r.localSelection(.caret(0), fieldText: doc, now: 1)
        // Build 38's walk: tap, wait a second, type. A Mac state with its
        // old caret (a dropped or late `textSelect`) came in that second.
        let echo = r.receive(state(doc, rev: 2, sel: end), now: 1.7)
        #expect(echo.isEmpty, "the Mac's old caret must not move the field's")
        #expect(r.selection == .caret(0))
        let edit = sentEdit(type("pixel hand", into: &r, now: 2.1))
        #expect(edit?.range == .caret(0))
        #expect(r.text == "pixel hand" + doc)
        #expect(!r.ownsLocalSelection, "the edit carries the position now")
    }

    @Test("A tap, a late echo, the acknowledgement, then the Mac's own move shows")
    func macMovesAfterAcknowledgement() {
        var r = synced(doc)
        let end = doc.utf16.count
        _ = r.localSelection(.caret(6), fieldText: doc, now: 1)
        #expect(r.receive(state(doc, rev: 2, sel: end), now: 1.2).isEmpty)
        #expect(r.receive(state(doc, rev: 3, sel: 6), now: 1.3).isEmpty)
        // Someone clicks on the Mac: the field follows.
        #expect(r.receive(state(doc, rev: 4, sel: 11), now: 5) == [.show(text: doc, selection: .caret(11))])
    }

    @Test("A click on the Mac after a tap (a third caret, past the grace) shows")
    func macClickWins() {
        var r = synced(doc)
        _ = r.localSelection(.caret(6), fieldText: doc, now: 1)
        #expect(r.receive(state(doc, rev: 2, sel: 11), now: 1.1).isEmpty) // on its way
        #expect(r.receive(state(doc, rev: 3, sel: 11), now: 2) == [.show(text: doc, selection: .caret(11))])
        #expect(!r.ownsLocalSelection)
    }

    @Test("Text typed on the Mac after a tap: the Mac's text and caret show")
    func macTextWins() {
        var r = synced(doc)
        _ = r.localSelection(.caret(0), fieldText: doc, now: 1)
        let changed = doc + "more"
        let effects = r.receive(state(changed, rev: 2), now: 1.2)
        #expect(effects == [.show(text: changed, selection: .caret(changed.utf16.count))])
        #expect(!r.ownsLocalSelection)
    }

    @Test("A tap at offset 0, then a second tap at 0 once the Mac's caret is after the typed text (test30)")
    func tapAtZeroTwice() {
        var r = synced(doc)
        _ = r.localSelection(.caret(0), fieldText: doc, now: 1)
        let first = sentEdit(type("pixel hand", into: &r, now: 2))
        #expect(first?.range == .caret(0))
        let afterFirst = "pixel hand" + doc
        // The Mac types it and its caret ends after it.
        _ = r.receive(state(afterFirst, rev: 3, sel: 10), now: 2.1)
        _ = r.receive(TextEditResult(field: field, request: first!.request, outcome: .applied, revision: 3), now: 2.2)
        #expect(r.selection == .caret(10))
        // The second tap at the start, an echo of the caret after "pixel hand", then "X".
        #expect(sentSelect(r.localSelection(.caret(0), fieldText: afterFirst, now: 3))?.range == .caret(0))
        #expect(r.receive(state(afterFirst, rev: 4, sel: 10), now: 3.8).isEmpty)
        let second = sentEdit(type("X", into: &r, now: 4))
        #expect(second?.range == .caret(0))
        #expect(r.text == "X" + "pixel hand" + doc)
    }

    @Test("A tap at the end where the Mac's caret already is sends nothing and types at the end")
    func tapAtEndOnMacCaret() {
        var r = synced(doc)
        let end = doc.utf16.count
        #expect(r.localSelection(.caret(end), fieldText: doc, now: 1).isEmpty)
        #expect(!r.ownsLocalSelection)
        #expect(sentEdit(type("!", into: &r, now: 2))?.range == .caret(end))
    }

    @Test("A tap at the end with the Mac's caret at the start: selected, kept through an echo, typed there")
    func tapAtEnd() {
        var r = TextSyncReconciler()
        _ = r.receive(state(doc, rev: 1, sel: 0), now: 0)
        let end = doc.utf16.count
        #expect(sentSelect(r.localSelection(.caret(end), fieldText: doc, now: 1))?.range == .caret(end))
        #expect(r.receive(state(doc, rev: 2, sel: 0), now: 2).isEmpty)
        #expect(sentEdit(type("!", into: &r, now: 2.5))?.range == .caret(end))
    }

    @Test("Back on the Mac's caret before the first tap was acknowledged: that goes out too")
    func backToMacCaret() {
        var r = synced("Hello world")
        _ = r.localSelection(.caret(0), fieldText: "Hello world", now: 1)
        let back = sentSelect(r.localSelection(.caret(11), fieldText: "Hello world", now: 1.1))
        #expect(back?.range == .caret(11), "else the Mac would end at 0 while the field shows 11")
    }

    @Test("Absolute offsets in a window deep in a long field")
    func deepWindow() {
        var r = TextSyncReconciler()
        _ = r.receive(state("middle text", rev: 5, sel: 11, length: 9_000, start: 2_000), now: 0)
        #expect(sentSelect(r.localSelection(.caret(0), fieldText: "middle text", now: 1))?.range == .caret(2_000))
        #expect(r.receive(state("middle text", rev: 6, sel: 11, length: 9_000, start: 2_000), now: 3).isEmpty)
        #expect(r.selection == .caret(0))
    }
}

// MARK: - Wrapped lines: the field held to its plan

@Suite("Synced field scroll pin and wrapped lines (build 39, bug B on the iPad)")
struct B39ScrollPinTests {
    /// A one-line-tall field (the iPad panel at its shortest) on a
    /// document that wraps to four lines.
    let metrics = TextSyncFieldScroll.Metrics(contentHeight: 20 + 4 * 22, viewportHeight: 20 + 22, insetTop: 10, insetBottom: 10, lineHeight: 22)

    @Test("Builds 37 and 38: a field scrolled to the Mac's caret puts a tap at its visible start on a lower line")
    func scrolledFieldMissesTheStart() {
        // Following the Mac's caret on the last line, the field scrolls
        // three lines down; the walk's tap (14 pt below the top) is on
        // line 3, the line the typed text landed on.
        let followed = TextSyncFieldScroll.offset(metrics, caretMinY: 10 + 3 * 22, caretMaxY: 10 + 4 * 22)
        #expect(followed == 66)
        #expect(TextSyncFieldScroll.line(atViewY: 14, offset: followed, metrics: metrics) == 3)
        // One line down (build 37's iPad): the second line.
        #expect(TextSyncFieldScroll.line(atViewY: 14, offset: 22, metrics: metrics) == 1)
    }

    @Test("Not following the caret, the plan is the top, and a tap at the visible start is line 0, offset 0")
    func topPlan() {
        let planned = TextSyncFieldScroll.offset(metrics, caretMinY: nil, caretMaxY: nil)
        #expect(planned == 0)
        #expect(TextSyncFieldScroll.line(atViewY: 14, offset: planned, metrics: metrics) == 0)
        #expect(TextSyncTapPlacement.line(atContentY: 14 + planned, insetTop: 10, lineHeight: 22) == 0)
    }

    @Test("UIKit's own scroll to the caret is undone while the field shows from the top")
    func pinRestoresUIKitScroll() {
        #expect(TextSyncScrollPin.restores(followsCaret: false, personScrolling: false, handScrolled: false, current: 66, planned: 0))
        #expect(TextSyncScrollPin.restores(followsCaret: false, personScrolling: false, handScrolled: false, current: 22, planned: 0))
        #expect(!TextSyncScrollPin.restores(followsCaret: false, personScrolling: false, handScrolled: false, current: 0.3, planned: 0))
    }

    @Test("The pin leaves a field following the caret, a finger on it, and a hand scroll alone")
    func pinLeavesAlone() {
        #expect(!TextSyncScrollPin.restores(followsCaret: true, personScrolling: false, handScrolled: false, current: 66, planned: 0))
        #expect(!TextSyncScrollPin.restores(followsCaret: false, personScrolling: true, handScrolled: false, current: 66, planned: 0))
        #expect(!TextSyncScrollPin.restores(followsCaret: false, personScrolling: false, handScrolled: true, current: 66, planned: 0))
    }

    @Test("Wrapped lines: the tap watch keeps UIKit's caret on the tapped line, corrects one on another line")
    func wrappedTapPlacement() {
        // UIKit put the caret on line 1 for a tap on line 0 (the first
        // wrapped line taken for the second): the tap's offset wins.
        #expect(TextSyncTapPlacement.correction(before: .caret(80), after: .caret(31), tapped: 0, tappedLine: 0, caretLine: 1) == 0)
        // On the tapped line: UIKit's stands.
        #expect(TextSyncTapPlacement.correction(before: .caret(80), after: .caret(0), tapped: 0, tappedLine: 0, caretLine: 0) == nil)
    }
}

// MARK: - The caret trace

@Suite("Caret trace log lines (build 39)")
struct B39CaretTraceTests {
    @Test("Every line has offsets and points, never the field's text")
    func neverText() {
        let secret = "hunter2 Pixel Hand QA scratch"
        let s = state(secret, rev: 4, sel: 3)
        let select = TextSelectRequest(field: field, baseRevision: 4, range: .caret(0))
        let lines = [
            TextSyncCaretTrace.touch(x: 2.4, y: 14.6, offsetY: 22, plannedY: 0, followsCaret: false, selection: .caret(29)),
            TextSyncCaretTrace.tap(tapped: 0, line: 0, after: .caret(0), caretLine: 0, corrected: nil),
            TextSyncCaretTrace.local(.caret(0), owned: true),
            TextSyncCaretTrace.sent(select),
            TextSyncCaretTrace.macState(s, outcome: "kept the local caret (not acknowledged yet)"),
            TextSyncCaretTrace.applied(requested: .caret(0), read: .caret(0), forEdit: 7),
            TextSyncCaretTrace.applied(requested: .caret(0), read: nil, forEdit: nil),
        ]
        for line in lines {
            #expect(!line.contains("hunter2"))
            #expect(!line.contains("scratch"))
        }
        #expect(lines[0] == "Live caret: touch at 2,15 (content) offset 22 plan 0 top sel 29+0")
        #expect(lines[1] == "Live caret: tap at 0 (line 0) UIKit 0+0 (line 0) → kept")
        #expect(lines[3] == "Live caret: sent textSelect field 39 rev 4 range 0+0")
        #expect(lines[5] == "Focus caret: edit #7 at 0+0 applied, read 0+0")
        #expect(lines[6] == "Focus caret: select at 0+0 not placed")
    }
}

// MARK: - Mirror: the limiter and the codec (perf P2)

@Suite("Mirror frame hand-off, codec choice and signposts (build 39)")
struct B39MirrorTests {
    @Test("The hand-off schedules one take; newer frames replace a waiting one and are counted")
    func handoffLatestWins() {
        var slot = MirrorFrameHandoff<Int>()
        let first = slot.put(1), second = slot.put(2), third = slot.put(3)
        #expect(first, "the first frame schedules a take")
        #expect(!second, "a take is already scheduled")
        #expect(!third)
        let taken = slot.take()
        #expect(taken.frame == 3)
        #expect(taken.dropped == 2)
        #expect(!slot.isWaiting)
        // The next frame schedules again.
        let fourth = slot.put(4)
        #expect(fourth)
        let again = slot.take()
        #expect(again.frame == 4 && again.dropped == 0)
    }

    @Test("A take that finds nothing (the slot was taken already) still re-arms scheduling")
    func handoffEmptyTake() {
        var slot = MirrorFrameHandoff<Int>()
        let empty = slot.take()
        #expect(empty.frame == nil && empty.dropped == 0)
        let rearmed = slot.put(1)
        #expect(rearmed)
    }

    @Test("Build 38's loss: an encoder held through the main-actor hop drops the next 30 fps frame; the hand-off doesn't")
    func handoffVersusHeldEncoder() {
        // Frames every 33.3 ms; encode 18 ms; the main actor takes a frame
        // 20 ms after it's encoded (a loaded Mac).
        let interval = 1.0 / 30, encode = 0.018, hop = 0.020
        var heldDelivered = 0, heldFreeAt = 0.0
        var slot = MirrorFrameHandoff<Int>()
        var slotDelivered = 0, slotFreeAt = 0.0, pendingTakeAt: Double?
        for index in 0..<90 {
            let arrival = Double(index) * interval
            // Before: busy until encoded and handed over on the main actor.
            if arrival >= heldFreeAt {
                heldDelivered += 1
                heldFreeAt = arrival + encode + hop
            }
            // Now: the encoder is free once encoded; the main actor takes
            // the slot's latest frame when its hop runs (before this frame
            // is put, if it runs earlier).
            let start = max(arrival, slotFreeAt)
            slotFreeAt = start + encode
            if let at = pendingTakeAt, at <= slotFreeAt {
                if slot.take().frame != nil { slotDelivered += 1 }
                pendingTakeAt = nil
            }
            if slot.put(index) { pendingTakeAt = slotFreeAt + hop }
        }
        if slot.take().frame != nil { slotDelivered += 1 }
        #expect(heldDelivered == 45, "every other frame: 15 fps")
        #expect(slotDelivered == 90, "every frame: 30 fps")
    }

    @Test("HEVC is asked for on hardware and in the simulator; JPEG only without either, or after a fallback")
    func codecChoice() {
        #expect(MirrorHEVCSupport.decodeAvailable(hardwareDecode: true, isSimulator: false))
        #expect(MirrorHEVCSupport.decodeAvailable(hardwareDecode: false, isSimulator: true))
        #expect(!MirrorHEVCSupport.decodeAvailable(hardwareDecode: false, isSimulator: false))
        let simulator = MirrorHEVCSupport.decodeAvailable(hardwareDecode: false, isSimulator: true)
        #expect(MirrorCodecChoice.requested(prefersHEVC: true, hevcDecodeAvailable: simulator, fellBack: false) == .hevc)
        #expect(MirrorCodecChoice.requested(prefersHEVC: true, hevcDecodeAvailable: simulator, fellBack: true) == .jpeg)
        #expect(MirrorCodecChoice.requested(prefersHEVC: false, hevcDecodeAvailable: simulator, fellBack: false) == .jpeg)
    }

    @Test("Capture latency is display time to arrival, in µs; nonsense is left out")
    func captureLatency() {
        #expect(MirrorCaptureLatency.micros(presentationSeconds: 100, arrivalSeconds: 100.0125) == 12_500)
        #expect(MirrorCaptureLatency.micros(presentationSeconds: 100, arrivalSeconds: 99) == nil)
        #expect(MirrorCaptureLatency.micros(presentationSeconds: 0, arrivalSeconds: 1) == nil)
        #expect(MirrorCaptureLatency.micros(presentationSeconds: .nan, arrivalSeconds: 1) == nil)
        #expect(MirrorCaptureLatency.micros(presentationSeconds: 1, arrivalSeconds: 100) == nil)
    }

    @Test("Capture and encode are separate signposts on the Mac; drops say why")
    func signposts() {
        #expect(PerfSignpost.macMirrorCaptureLatency.nameText == "mirror.captureLatency")
        #expect(PerfSignpost.macMirrorDrop.nameText == "mirror.drop")
        #expect(!PerfSignpost.macMirrorCaptureLatency.isInterval)
        #expect(!PerfSignpost.macMirrorDrop.isInterval)
        #expect(PerfSignpost.macMirrorEncode.isInterval)
        #expect(PerfSignpost.macMirrorCaptureLatency.side == .mac)
        #expect(PerfSignpost.macMirrorDrop.side == .mac)
        #expect(Set(MirrorFrameDrop.allCases.map(\.rawValue)) == [1, 2, 3])
        let glass = PerfBudget.budget(for: .mirrorGlassToGlass)?.signposts ?? []
        #expect(glass.contains(.macMirrorCaptureLatency) && glass.contains(.macMirrorEncode))
    }
}
