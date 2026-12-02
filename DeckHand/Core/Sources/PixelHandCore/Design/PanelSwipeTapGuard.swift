//
//  PanelSwipeTapGuard.swift
//  PixelHandCore – Design
//
//  Build 36 walks (`test40`, `test41`, `test59`, iPad landscape): the Macs
//  sidebar closes when it is swiped back toward the leading edge
//  (`EdgeSwipeOut`), but that swipe is a simultaneous gesture over the
//  cards, which are buttons. A short sideways swipe that ended on the card
//  it started on counted as a tap too: the sidebar hid *and* the current
//  Mac's card opened My Macs. My Macs then sat over the window, so the
//  next tap on the Mac pill or the left handle only dismissed it, and the
//  sidebar never came back.
//
//  The guard: once a swipe on an open panel has moved (its drag gesture
//  reports a change, which it does only past its minimum distance), a tap
//  on a control inside the panel is not a tap, until a moment after the
//  swipe ends. The two orders the touch's end can arrive in (the button's
//  action first, or the drag's end first) both land inside that moment.
//

import Foundation

public struct PanelSwipeTapGuard: Sendable, Equatable {
    /// How long after a swipe ends a tap from the same touch is still
    /// ignored, in seconds.
    public static let holdAfterEnd = 0.35

    /// How far a drag must travel before it counts as a swipe, in points.
    /// The panel's drag gesture only reports past its own minimum distance
    /// (16 pt), so this only matters to callers that report every move.
    public static let tapSlop = 10.0

    public private(set) var isSwiping = false
    public private(set) var endedAt: Double?

    public init() {}

    /// The panel's drag moved by this much from where it started.
    public mutating func dragChanged(translationX: Double, translationY: Double) {
        guard translationX.isFinite, translationY.isFinite else { return }
        if (translationX * translationX + translationY * translationY).squareRoot() >= Self.tapSlop {
            isSwiping = true
            endedAt = nil
        }
    }

    /// The drag ended at `now` (any clock in seconds, the same one as
    /// `suppressesTap(at:)`).
    public mutating func dragEnded(at now: Double) {
        guard isSwiping else { return }
        isSwiping = false
        endedAt = now
    }

    /// Whether a tap on a control inside the panel at `now` belongs to a
    /// swipe and must do nothing.
    public func suppressesTap(at now: Double) -> Bool {
        if isSwiping { return true }
        guard let endedAt else { return false }
        let since = now - endedAt
        return since >= 0 && since <= Self.holdAfterEnd
    }
}
