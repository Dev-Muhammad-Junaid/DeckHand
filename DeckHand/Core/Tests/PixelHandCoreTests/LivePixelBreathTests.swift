//
//  LivePixelBreathTests.swift
//  PixelHandCoreTests
//
//  The live dot breathes in brightness and glow only, holds still while
//  its container settles, and freezes lit under Reduce Motion.
//

import Testing
@testable import PixelHandCore

@Suite("Live pixel breath")
struct LivePixelBreathTests {
    @Test("Holds lit while its container settles")
    func settleHold() {
        for t in stride(from: 0.0, through: LivePixelBreath.settleDelay, by: 0.05) {
            #expect(LivePixelBreath.frame(elapsed: t, size: 8) == LivePixelBreath.lit)
        }
        #expect(LivePixelBreath.frame(elapsed: -1, size: 8) == LivePixelBreath.lit)
        #expect(LivePixelBreath.frame(elapsed: .nan, size: 8) == LivePixelBreath.lit)
    }

    @Test("One breath is 2.4 s, 1.2 s when urgent, dimmest halfway")
    func period() {
        let start = LivePixelBreath.settleDelay
        #expect(abs(LivePixelBreath.dimness(elapsed: start + 1.2) - 1) < 1e-9)
        #expect(abs(LivePixelBreath.dimness(elapsed: start + 2.4)) < 1e-9)
        #expect(abs(LivePixelBreath.dimness(elapsed: start + 0.6, isUrgent: true) - 1) < 1e-9)
        #expect(abs(LivePixelBreath.dimness(elapsed: start + 1.2, isUrgent: true)) < 1e-9)
    }

    @Test("Brightness and glow stay within the lit and dim ends")
    func ranges() {
        for step in 0..<200 {
            let f = LivePixelBreath.frame(elapsed: Double(step) * 0.037, size: 8)
            #expect(f.opacity >= 0.55 - 1e-9 && f.opacity <= 1 + 1e-9)
            #expect(f.glowOpacity >= 0.1 - 1e-9 && f.glowOpacity <= 0.55 + 1e-9)
            #expect(f.glowRadiusFraction >= 1.0 / 8 - 1e-9 && f.glowRadiusFraction <= 0.7 + 1e-9)
        }
        let dim = LivePixelBreath.frame(elapsed: LivePixelBreath.settleDelay + 1.2, size: 8)
        #expect(abs(dim.opacity - 0.55) < 1e-9)
        #expect(abs(dim.glowOpacity - 0.1) < 1e-9)
    }

    @Test("Reduce Motion freezes the dot lit")
    func reduceMotion() {
        for t in [0.0, 1.0, 1.65, 10] {
            #expect(LivePixelBreath.frame(elapsed: t, size: 6, reduceMotion: true) == LivePixelBreath.lit)
        }
    }
}
