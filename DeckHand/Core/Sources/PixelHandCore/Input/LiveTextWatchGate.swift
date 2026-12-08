//
//  LiveTextWatchGate.swift
//  PixelHandCore
//
//  Build 37, `test29` on the iPhone: the field went BLIND ("Typing blind:
//  the Mac's text isn't shown") right after "accept" was typed, never came
//  back to SYNC, and the Tab never showed. It passed on the iPad.
//
//  Two things on the remote's side could do that when the Live field
//  leaves the screen and comes back within a moment (the panel's view
//  disappearing and appearing again in a layout pass, or Live → Compose →
//  Live):
//
//  1. Each `watchFocus` went out as its own task. Two tasks can overtake
//     each other on the way to the Mac, so "on" could arrive before "off"
//     and the Mac would stop sending text while the field waits for it:
//     BLIND until Live is closed and opened again.
//  2. "Off" reset the field at once: it went BLIND and dropped what was
//     typed and not yet answered ("accept"), even when Live was back a
//     moment later.
//
//  The gate keeps the Mac's watch through a short gap: "not wanted" only
//  takes effect after `releaseDelay` with nothing wanting it again. The
//  app sends the gate's effects through one ordered chain.
//

import Foundation

public struct LiveTextWatchGate: Equatable, Sendable {
    /// How long Live may be away before the Mac is told to stop reading
    /// and the field resets.
    public static let releaseDelay = 0.4

    public enum Effect: Equatable, Sendable {
        /// Tell the Mac whether to read the focused field's text.
        case watch(Bool)
        /// Forget the field's synced state (it's no longer shown).
        case reset
    }

    /// What the Mac was last told.
    public private(set) var watching = false
    /// When "not wanted" takes effect, while it waits.
    public private(set) var releaseAt: Double?

    public init() {}

    /// Live was wanted (`true`) or not (`false`) at `now`.
    public mutating func set(_ wanted: Bool, now: Double) -> [Effect] {
        if wanted {
            releaseAt = nil
            guard !watching else { return [] }
            watching = true
            return [.watch(true)]
        }
        guard watching, releaseAt == nil else { return [] }
        releaseAt = now + Self.releaseDelay
        return []
    }

    /// Time passed: a release that waited long enough takes effect.
    public mutating func tick(now: Double) -> [Effect] {
        guard let releaseAt, now >= releaseAt else { return [] }
        self.releaseAt = nil
        watching = false
        return [.reset, .watch(false)]
    }

    /// The session ended: nothing is watched and nothing waits.
    public mutating func sessionEnded() {
        self = LiveTextWatchGate()
    }
}
