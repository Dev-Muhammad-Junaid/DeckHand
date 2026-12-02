//
//  Build37ShellTests.swift
//  PixelHandCoreTests
//
//  `LANE-b37-shell.md`: build 36 walk bugs. A swipe that closes a panel
//  isn't also a tap on what it ended on (`test40`, `test41`, `test59`),
//  and Ask's field stays in view in the column while the palette grows
//  above it (`test19`).
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("A swipe that closes a panel isn't a tap (build 36, test59)")
struct PanelSwipeTapGuardTests {
    @Test("A plain tap goes through")
    func plainTap() {
        let guardState = PanelSwipeTapGuard()
        #expect(!guardState.suppressesTap(at: 100))
    }

    @Test("A tap during a swipe is dropped")
    func duringSwipe() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: -30, translationY: 2)
        #expect(guardState.isSwiping)
        #expect(guardState.suppressesTap(at: 100))
    }

    @Test("The touch's end can come in either order: the tap is dropped both ways")
    func eitherOrder() {
        // The button's action first, then the drag's end.
        var first = PanelSwipeTapGuard()
        first.dragChanged(translationX: -40, translationY: 0)
        #expect(first.suppressesTap(at: 10))
        first.dragEnded(at: 10)
        // The drag's end first, then the button's action.
        var second = PanelSwipeTapGuard()
        second.dragChanged(translationX: -40, translationY: 0)
        second.dragEnded(at: 10)
        #expect(second.suppressesTap(at: 10.01))
        #expect(second.suppressesTap(at: 10 + PanelSwipeTapGuard.holdAfterEnd))
    }

    @Test("A tap a moment after the swipe goes through again")
    func laterTap() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: -40, translationY: 0)
        guardState.dragEnded(at: 10)
        #expect(!guardState.suppressesTap(at: 10 + PanelSwipeTapGuard.holdAfterEnd + 0.05))
        #expect(!guardState.suppressesTap(at: 30))
    }

    @Test("A wobble inside the tap slop isn't a swipe")
    func wobble() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: 4, translationY: -3)
        #expect(!guardState.isSwiping)
        guardState.dragEnded(at: 5)
        #expect(!guardState.suppressesTap(at: 5))
    }

    @Test("A clock that goes back doesn't drop later taps for ever")
    func clockBack() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: -40, translationY: 0)
        guardState.dragEnded(at: 10)
        #expect(!guardState.suppressesTap(at: 5))
    }

    @Test("Non-finite translations are ignored")
    func nonFinite() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: .nan, translationY: 0)
        guardState.dragChanged(translationX: .infinity, translationY: 0)
        #expect(!guardState.isSwiping)
    }

    @Test("A new swipe after one ended starts over")
    func secondSwipe() {
        var guardState = PanelSwipeTapGuard()
        guardState.dragChanged(translationX: -40, translationY: 0)
        guardState.dragEnded(at: 10)
        guardState.dragChanged(translationX: -20, translationY: 0)
        #expect(guardState.endedAt == nil)
        #expect(guardState.suppressesTap(at: 50))
    }

    @Test("The sidebar's swipe always reports past the slop (its minimum distance is 16 pt)")
    func swipeMinimumPastSlop() {
        #expect(16 >= PanelSwipeTapGuard.tapSlop)
        #expect(EdgeHandlePlan.swipeThreshold >= PanelSwipeTapGuard.tapSlop)
    }
}

@Suite("Ask's field stays in view in the column (build 36, test19)")
struct AskFieldRevealTests {
    // The iPad Pro 11" in portrait: the column's scroll view from y 140 to
    // 1160; a 52 pt field.

    @Test("A field in view stays where it is while typing")
    func inView() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 400, fieldMaxY: 452, viewMinY: 140, viewMaxY: 1160, keyboardMinY: nil)
        #expect(scroll == .none)
    }

    @Test("Pushed under the keyboard by the palette: scrolled up to the keyboard's top")
    func underKeyboard() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 900, fieldMaxY: 952, viewMinY: 140, viewMaxY: 1160, keyboardMinY: 850)
        #expect(scroll == .bottom)
    }

    @Test("Pushed past the column's end without a keyboard: scrolled up")
    func pastEnd() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 1150, fieldMaxY: 1202, viewMinY: 140, viewMaxY: 1160, keyboardMinY: nil)
        #expect(scroll == .bottom)
    }

    @Test("Above the column's top: scrolled down")
    func aboveTop() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 60, fieldMaxY: 112, viewMinY: 140, viewMaxY: 1160, keyboardMinY: 850)
        #expect(scroll == .top)
    }

    @Test("A hairline over the edge doesn't scroll")
    func tolerance() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 799, fieldMaxY: 851, viewMinY: 140, viewMaxY: 1160, keyboardMinY: 850)
        #expect(scroll == .none)
    }

    @Test("A keyboard below the scroll view, or above its top, is ignored")
    func keyboardOutside() {
        #expect(AskFieldReveal.scroll(fieldMinY: 1000, fieldMaxY: 1052, viewMinY: 140, viewMaxY: 1160, keyboardMinY: 1300) == .none)
        #expect(AskFieldReveal.scroll(fieldMinY: 1000, fieldMaxY: 1052, viewMinY: 140, viewMaxY: 1160, keyboardMinY: 100) == .none)
    }

    @Test("A field taller than the room left keeps its top in view")
    func tallField() {
        let scroll = AskFieldReveal.scroll(fieldMinY: 500, fieldMaxY: 700, viewMinY: 400, viewMaxY: 1160, keyboardMinY: 560)
        #expect(scroll == .top)
    }

    @Test("Nonsense frames do nothing")
    func nonsense() {
        #expect(AskFieldReveal.scroll(fieldMinY: .nan, fieldMaxY: 10, viewMinY: 0, viewMaxY: 100, keyboardMinY: nil) == .none)
        #expect(AskFieldReveal.scroll(fieldMinY: 0, fieldMaxY: 10, viewMinY: 100, viewMaxY: 100, keyboardMinY: nil) == .none)
        #expect(AskFieldReveal.scroll(fieldMinY: 20, fieldMaxY: 10, viewMinY: 0, viewMaxY: 100, keyboardMinY: nil) == .none)
    }
}
