//
//  B37LiveSyncTests.swift
//  PixelHandCoreTests
//
//  Build 36 walk bugs (lane b37-livesync): the Mac's text held back from
//  the Live field (`test28`), bug B's wrapped first line (`test30`), the
//  Mac observer's start and stop, and the loupe over the iPhone panel's
//  controls (`test22`).
//

import Foundation
import Testing
@testable import PixelHandCore

// MARK: - 1. Mac → iPad: a composition nobody ended holds the Mac's text

@Suite("b37 test28: the Mac's text shows once marked text is gone")
struct B37MacTextShowsTests {
    let field = FieldToken(37)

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

    func shown(_ effects: [TextSyncReconciler.Effect]) -> String? {
        for case let .show(text, _) in effects { return text }
        return nil
    }

    @Test("Marked text dismissed without a text change: the held Mac text shows at the next caret report")
    func strandedComposition() {
        var r = TextSyncReconciler()
        _ = r.receive(state("Pixel Hand QA scratch", rev: 1), now: 0)
        // The keyboard put marked text up (an inline prediction, a
        // candidate) and the view reported it as composing.
        #expect(r.localChange(text: "Pixel Hand QA scratch typ", selection: .caret(21), composing: true, now: 1).isEmpty)
        #expect(r.holdingReason == "composing")
        // The Mac's document changes meanwhile: held.
        #expect(r.receive(state("Pixel Hand QA scratch typed on the Mac", rev: 2), now: 2).isEmpty)
        // The marked text went away with no text change; the view's next
        // report is a caret, with the field's own text (no marked text).
        let effects = r.localSelection(.caret(21), fieldText: "Pixel Hand QA scratch", now: 3)
        #expect(shown(effects) == "Pixel Hand QA scratch typed on the Mac")
        #expect(r.text == "Pixel Hand QA scratch typed on the Mac")
        #expect(r.holdingReason == nil)
        #expect(r.badge(now: 3) == .sync)
        // And later Mac changes show straight away.
        let later = r.receive(state("Pixel Hand QA scratch typed on the Mac!", rev: 3), now: 4)
        #expect(shown(later) == "Pixel Hand QA scratch typed on the Mac!")
    }

    @Test("A committed composition whose caret comes first goes out as one edit, once")
    func commitCaretFirst() {
        var r = TextSyncReconciler()
        _ = r.receive(state("ab", rev: 1), now: 0)
        _ = r.localChange(text: "abか", selection: .caret(3), composing: true, now: 1)
        // UIKit reports the committed caret before the text change.
        let first = r.localSelection(.caret(3), fieldText: "ab家", now: 2)
        var edits: [TextEditRequest] = []
        for case let .sendEdit(edit) in first { edits.append(edit) }
        #expect(edits.count == 1 && edits.first?.replacement == "家")
        // The text change that follows sends nothing more.
        let second = r.localChange(text: "ab家", selection: .caret(3), composing: false, now: 2.01)
        for effect in second {
            if case .sendEdit = effect { Issue.record("Sent the commit twice") }
        }
    }

    @Test("Nothing local: a Mac change after a tap's caret shows (the walk's order)")
    func tapThenMacTypes() {
        var r = TextSyncReconciler()
        let doc = "Pixel Hand QA scratch: typing from the UI walk lands here."
        _ = r.receive(state(doc, rev: 1), now: 0)
        let tap = r.localSelection(.caret(22), fieldText: doc, now: 1)
        var selected: PixelHandCore.TextRange?
        for case let .sendSelect(select) in tap { selected = select.range }
        #expect(selected == .caret(22))
        #expect(r.receive(state(doc, rev: 2, sel: 22), now: 1.2).isEmpty)
        let typed = doc.replacingOccurrences(of: ": typing", with: ":typed on the Mac typing")
        #expect(shown(r.receive(state(typed, rev: 3, sel: 37), now: 5)) == typed)
    }

    @Test("Hold reasons name the state, never text")
    func holdingReasons() {
        var r = TextSyncReconciler()
        _ = r.receive(state("abc", rev: 1), now: 0)
        #expect(r.holdingReason == nil)
        _ = r.localChange(text: "abcd", selection: .caret(4), composing: false, now: 1)
        #expect(r.holdingReason == "edit in flight")
        r.pause(reason: "Universal Control")
        #expect(r.holdingReason == "paused")
    }
}

// MARK: - 2. Bug B: the wrapped first line

@Suite("b37 bug B: a tap at the field's visible start is offset 0")
struct B37WrappedFirstLineTests {
    /// The walk's field: 88 pt tall (three lines of 17 pt body text), 10 pt
    /// insets, and the scratch document wrapped to five lines (154 pt wide
    /// on iPhone; on iPad a panel left at its narrowest).
    static let lineHeight = 20.29
    static let metrics = TextSyncFieldScroll.Metrics(
        contentHeight: 10 + 5 * lineHeight + 10,
        viewportHeight: 88,
        insetTop: 10,
        insetBottom: 10,
        lineHeight: lineHeight
    )
    /// The Mac's caret at the document's end, on line 5.
    static let caretMinY = 10 + 4 * lineHeight
    static let caretMaxY = 10 + 5 * lineHeight
    /// Where the walk taps: 14 pt under the field's top.
    static let tapY = 14.0

    @Test("Following the Mac's caret at open hid line 1: the tap hit line 2 (build 36)")
    func followingHidesLineOne() {
        let offset = TextSyncFieldScroll.offset(Self.metrics, caretMinY: Self.caretMinY, caretMaxY: Self.caretMaxY)
        // As far as the field scrolls (just under two lines).
        #expect(abs(offset - Self.metrics.maximumOffset) < 0.01)
        #expect(TextSyncFieldScroll.line(atViewY: Self.tapY, offset: offset, metrics: Self.metrics) == 1)
    }

    @Test("A field just shown starts from the top: the tap hits line 1")
    func freshFieldShowsTop() {
        var follow = TextSyncScrollFollow()
        follow.shown(field: FieldToken(1), text: "Pixel Hand QA scratch: typing from the UI walk lands here.")
        #expect(!follow.followsCaret)
        let caret = follow.caret(minY: Self.caretMinY, maxY: Self.caretMaxY)
        let offset = TextSyncFieldScroll.offset(Self.metrics, caretMinY: caret.minY, caretMaxY: caret.maxY)
        #expect(offset == 0)
        #expect(TextSyncFieldScroll.line(atViewY: Self.tapY, offset: offset, metrics: Self.metrics) == 0)
        // The top inset and the first line both count as line 0.
        #expect(TextSyncFieldScroll.line(atViewY: 2, offset: 0, metrics: Self.metrics) == 0)
        #expect(TextSyncFieldScroll.line(atViewY: 10 + Self.lineHeight + 1, offset: 0, metrics: Self.metrics) == 1)
    }

    @Test("The person's caret, or the Mac's new text, is followed; the Mac's caret alone isn't")
    func whoseCaret() {
        var follow = TextSyncScrollFollow()
        let doc = "Pixel Hand QA scratch"
        follow.shown(field: FieldToken(1), text: doc)
        // The Mac moved its selection only: the same text.
        follow.shown(field: FieldToken(1), text: doc)
        #expect(!follow.followsCaret)
        // A tap (or typing, the space bar, keys sent).
        follow.personActed()
        #expect(follow.followsCaret)
        #expect(follow.caret(minY: 1, maxY: 2) == (1, 2))
        // Another field starts from the top again.
        follow.shown(field: FieldToken(2), text: doc)
        #expect(!follow.followsCaret)
        // Its text changed on the Mac: the change is at its caret.
        follow.shown(field: FieldToken(2), text: doc + " typed")
        #expect(follow.followsCaret)
        follow.reset()
        #expect(!follow.followsCaret)
        follow.shown(field: FieldToken(2), text: doc)
        #expect(!follow.followsCaret)
    }

    @Test("After the tap at the start, typing there keeps line 1 in view")
    func typingAtStart() {
        var follow = TextSyncScrollFollow()
        follow.shown(field: FieldToken(1), text: "Pixel Hand QA scratch")
        follow.personActed()
        // The caret after "pixel hand" on line 1.
        let caret = follow.caret(minY: 10, maxY: 10 + Self.lineHeight)
        #expect(TextSyncFieldScroll.offset(Self.metrics, caretMinY: caret.minY, caretMaxY: caret.maxY) == 0)
    }
}

// MARK: - 3. The Mac observer's start and stop

@Suite("b37: the Mac text observer re-arms on every start")
struct B37ObserverPlanTests {
    @Test("First start: thread, activation observer, follow")
    func firstStart() {
        var plan = TextSyncObserverPlan()
        #expect(plan.start() == [.startThread, .registerActivation, .followFront])
        #expect(plan.threadRunning && plan.activationRegistered)
    }

    @Test("Stop then start again (the next Live session) registers the activation observer again")
    func secondSession() {
        var plan = TextSyncObserverPlan()
        _ = plan.start()
        #expect(plan.stop() == [.unregisterActivation, .tearDown])
        #expect(plan.threadRunning && !plan.activationRegistered)
        // Build 36 skipped this: the thread was already running.
        #expect(plan.start() == [.registerActivation, .followFront])
        #expect(plan.activationRegistered)
    }

    @Test("Starting twice (an unlock, a real app back in front) registers once")
    func startTwice() {
        var plan = TextSyncObserverPlan()
        _ = plan.start()
        #expect(plan.start() == [.followFront])
        _ = plan.stop()
        #expect(plan.stop() == [.tearDown])
    }
}

// MARK: - 4. iPhone: the loupe keeps the chip and Close clear

@Suite("b37 test22: the loupe never covers the panel's chip and Close")
struct B37LoupeControlsTests {
    @Test("iPhone landscape, the panel filling the room: the loupe overlaps its body, not its controls")
    func landscapeFills() {
        let geometry = TypePanelGeometry(
            container: PanelRect(x: 59, y: 0, width: 756, height: 330),
            windowWidth: 874, windowHeight: 402
        )
        let layout = TypePanelLayout(width: 874, height: 402, keyboard: .none, panelWidth: geometry.widthRange.upperBound, roomHeight: geometry.room.height)
        let panel = geometry.frame(for: .initial, height: geometry.room.height)
        let controls = layout.controlsBandHeight
        #expect(controls == TypePanelLayout.padding + TypePanelLayout.headerHeight)
        // Build 36: the squeezed loupe sat over the panel's top.
        let old = try! #require(geometry.loupeFrame(panel: panel))
        let band = PanelRect(x: panel.x, y: panel.minY, width: panel.width, height: controls)
        #expect(old.intersects(band))
        let loupe = try! #require(geometry.loupeFrame(panel: panel, controlsHeight: controls))
        #expect(!loupe.intersects(band))
        #expect(loupe.minY >= band.maxY + TypePanelGeometry.gap)
        #expect(loupe.height <= TypePanelGeometry.loupeMinimumHeight)
        #expect(loupe.height >= TypePanelGeometry.loupeOverlayMinimumHeight)
        #expect(loupe.maxY <= geometry.room.maxY && loupe.width == panel.width)
    }

    @Test("Headerless (keyboard up): the field's row, which holds the chip and Close, stays clear")
    func headerless() {
        let layout = TypePanelLayout(width: 874, height: 402, keyboard: .software, keyboardOverlap: 200)
        #expect(!layout.showsHeader)
        let field = try! #require(layout.grid(.field))
        #expect(layout.controlsBandHeight == TypePanelLayout.padding + field.rect.maxY)
    }

    @Test("With room above or below, the loupe is where it was")
    func roomUnchanged() {
        let geometry = TypePanelGeometry(
            container: PanelRect(x: 0, y: 0, width: 1180, height: 820),
            windowWidth: 1180, windowHeight: 820, keyboardMinY: 420
        )
        for panel in [PanelRect(x: 230, y: 250, width: 720, height: 160), PanelRect(x: 230, y: 32, width: 720, height: 160)] {
            #expect(geometry.loupeFrame(panel: panel, controlsHeight: 56) == geometry.loupeFrame(panel: panel))
        }
    }
}
