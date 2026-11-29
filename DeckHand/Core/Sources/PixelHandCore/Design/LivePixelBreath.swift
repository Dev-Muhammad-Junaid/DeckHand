//
//  LivePixelBreath.swift
//  PixelHandCore – Design
//
//  The live dot's breathing as a pure function of time
//  (`08-Deck-Rethink.md` §9, DECISIONS 2026-11-30). Only brightness and
//  glow change; the dot never moves or resizes. It holds at full
//  brightness while its container settles (a sidebar, the Send sheet or
//  any sheet sliding in), then breathes. The app draws it from a
//  `TimelineView`, so no animation transaction can reach its position.
//

import Foundation

/// One frame of the live dot.
public struct LivePixelFrame: Equatable, Sendable {
    /// 0.55 (dim) ... 1 (lit).
    public let opacity: Double
    /// The glow's opacity, 0.1 ... 0.55.
    public let glowOpacity: Double
    /// The glow's radius as a fraction of the dot's side, 1/size ... 0.7.
    public let glowRadiusFraction: Double

    public init(opacity: Double, glowOpacity: Double, glowRadiusFraction: Double) {
        self.opacity = opacity
        self.glowOpacity = glowOpacity
        self.glowRadiusFraction = glowRadiusFraction
    }
}

public enum LivePixelBreath {
    /// One full breath, `DeckHandMotion.ambient`'s 2.4 s.
    public static let period = 2.4
    /// Twice as fast for transient states such as reconnecting.
    public static let urgentPeriod = 1.2
    /// Held lit this long after the dot appears, so the breathing starts
    /// once a sliding sidebar or sheet has come to rest.
    public static let settleDelay = 0.45

    public static let litOpacity = 1.0
    public static let dimOpacity = 0.55
    public static let litGlowOpacity = 0.55
    public static let dimGlowOpacity = 0.1
    public static let litGlowRadius = 0.7

    /// The lit frame: what Reduce Motion shows, and the settle hold.
    public static let lit = LivePixelFrame(opacity: litOpacity, glowOpacity: litGlowOpacity, glowRadiusFraction: litGlowRadius)

    /// How dim the dot is, 0 (lit) ... 1 (dim), `elapsed` seconds after it
    /// appeared. Eases in and out like the old `.easeInOut` half-breaths.
    public static func dimness(elapsed: Double, isUrgent: Bool = false) -> Double {
        guard elapsed.isFinite else { return 0 }
        let breathing = elapsed - settleDelay
        guard breathing > 0 else { return 0 }
        let p = isUrgent ? urgentPeriod : period
        let phase = breathing.truncatingRemainder(dividingBy: p) / p
        return (1 - cos(2 * Double.pi * phase)) / 2
    }

    /// The dot's frame `elapsed` seconds after it appeared. `size` is the
    /// dot's side in points (the dim glow is a 1 pt radius).
    public static func frame(elapsed: Double, size: Double, isUrgent: Bool = false, reduceMotion: Bool = false) -> LivePixelFrame {
        guard !reduceMotion else { return lit }
        let d = dimness(elapsed: elapsed, isUrgent: isUrgent)
        let dimRadius = size > 0 ? 1 / size : 0
        return LivePixelFrame(
            opacity: litOpacity + (dimOpacity - litOpacity) * d,
            glowOpacity: litGlowOpacity + (dimGlowOpacity - litGlowOpacity) * d,
            glowRadiusFraction: litGlowRadius + (dimRadius - litGlowRadius) * d
        )
    }
}
