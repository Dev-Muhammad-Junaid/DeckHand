//
//  DeckScrollStep.swift
//  PixelHandCore – Deck
//
//  The Deck's Scroll up / Scroll down keys (`08-Deck-Rethink.md`,
//  DECISIONS 2026-11-30): one press moves the content one third of the
//  visible screen in the labelled direction, and holding the key repeats
//  (first repeat after 0.4 s, then every 0.12 s).
//
//  The keys always scroll the way the label says. They ignore the iPad's
//  own natural-scrolling switch (that one belongs to the trackpad), and
//  they send the raw wire convention that `InputInjector` posts as-is, so
//  the Mac's natural-scrolling setting doesn't flip them either.
//
//  Wire convention (`.mouseScroll`): the Mac posts `wheel1 = -dy × 3`
//  pixels (`RemoteInputValidation.wheelUnits`). A positive wheel value
//  reveals content above, so "Scroll up" sends a negative `dy`.
//

import Foundation

/// Which way a Deck scroll key moves the view over the content.
public enum DeckScrollDirection: String, CaseIterable, Codable, Sendable {
    /// Toward the top of the document.
    case up
    /// Toward the bottom of the document.
    case down
}

/// One `.mouseScroll` message of a press.
public struct DeckScrollChunk: Equatable, Sendable {
    public let dy: Float
    public let phase: ScrollPhase
    /// Seconds after the press starts.
    public let delay: Double

    public init(dy: Float, phase: ScrollPhase, delay: Double) {
        self.dy = dy
        self.phase = phase
        self.delay = delay
    }
}

public enum DeckScrollStep {
    /// One press moves a third of the visible screen.
    public static let screenFraction = 1.0 / 3.0
    /// Used until the Mac has listed its displays.
    public static let fallbackVisibleHeight = 900.0
    /// A step never goes below or above these (points on the Mac).
    public static let minimumStep = 120.0
    public static let maximumStep = 600.0

    /// Holding the key: the first repeat comes after 0.4 s ...
    public static let firstRepeatDelay = 0.4
    /// ... then one every 0.12 s.
    public static let repeatInterval = 0.12

    /// A press is spread over this many messages so the page glides rather
    /// than jumps; they all fit inside one repeat interval.
    public static let chunkCount = 6
    public static let chunkSpacing = 0.016

    /// Mac pixels per wire `dy` unit: the Mac posts `dy × 3` pixels.
    static let wirePixelsPerUnit = 3.0

    /// Points the content moves for one press, from the visible height of
    /// the Mac's screen (in points). Unknown or nonsense heights use the
    /// fallback; the result is clamped to 120...600.
    public static func distance(visibleHeight: Double?) -> Double {
        let height: Double
        if let visibleHeight, visibleHeight.isFinite, visibleHeight > 0 {
            height = visibleHeight
        } else {
            height = fallbackVisibleHeight
        }
        return min(max((height * screenFraction).rounded(), minimumStep), maximumStep)
    }

    /// The signed wire `dy` that moves `distance` points in `direction`.
    /// Independent of any natural-scrolling setting by design.
    public static func wireDelta(direction: DeckScrollDirection, distance: Double) -> Float {
        let magnitude = Float(distance / wirePixelsPerUnit)
        return direction == .up ? -magnitude : magnitude
    }

    /// The messages of one press: `.begin`, `.changed` ×(n−1) carrying the
    /// step in equal parts, then `.end` with no movement.
    public static func chunks(direction: DeckScrollDirection, visibleHeight: Double?) -> [DeckScrollChunk] {
        let total = wireDelta(direction: direction, distance: distance(visibleHeight: visibleHeight))
        let part = total / Float(chunkCount)
        var out: [DeckScrollChunk] = []
        for index in 0..<chunkCount {
            out.append(DeckScrollChunk(
                dy: part,
                phase: index == 0 ? .begin : .changed,
                delay: Double(index) * chunkSpacing
            ))
        }
        out.append(DeckScrollChunk(dy: 0, phase: .end, delay: Double(chunkCount) * chunkSpacing))
        return out
    }

    /// When press `index` fires, in seconds after the key went down: the
    /// first at once, the second after 0.4 s, then every 0.12 s.
    public static func pressTime(index: Int) -> Double {
        guard index > 0 else { return 0 }
        return firstRepeatDelay + Double(index - 1) * repeatInterval
    }

    /// How many presses have fired once the key has been held `heldFor`
    /// seconds (at least one: the key fires on touch-down).
    public static func pressCount(heldFor: Double) -> Int {
        guard heldFor.isFinite, heldFor >= firstRepeatDelay else { return 1 }
        return 2 + Int(((heldFor - firstRepeatDelay) / repeatInterval + 1e-9).rounded(.down))
    }

    /// The wait before press `index + 1`, after press `index` has fired.
    public static func delayAfterPress(index: Int) -> Double {
        pressTime(index: index + 1) - pressTime(index: index)
    }
}
