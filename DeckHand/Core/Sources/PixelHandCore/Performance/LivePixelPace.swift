//
//  LivePixelPace.swift
//  PixelHandCore – Performance
//
//  How often the live dot redraws (perf lane). The dot sits in the shell
//  header for as long as a Mac is connected, so its `TimelineView` is the
//  one animation that never stops. It redrew at 30 fps, each frame a new
//  shadow blur. A 2.4 s brightness breath needs far less: at 20 fps the
//  largest step between two frames is 3 % opacity, below what an eye
//  picks out on a 6 pt dot. The urgent (1.2 s) breath keeps 30 fps. Low
//  Power Mode slows both (10 and 20 fps), never past a 6 % step.
//

import Foundation

public extension LivePixelBreath {
    /// The calm breath's frame interval.
    static let calmFrameInterval: Double = 1.0 / 20
    /// The urgent breath's frame interval (twice as fast a breath).
    static let urgentFrameInterval: Double = 1.0 / 30

    /// Low Power Mode's frame intervals: the calm breath at 10 fps, the
    /// urgent one at 20 (at 15 its steps would show).
    static let lowPowerCalmFrameInterval: Double = 1.0 / 10
    static let lowPowerUrgentFrameInterval: Double = 1.0 / 20

    /// Seconds between two redraws of the dot.
    static func frameInterval(isUrgent: Bool, lowPower: Bool) -> Double {
        switch (isUrgent, lowPower) {
        case (false, false): calmFrameInterval
        case (true, false): urgentFrameInterval
        case (false, true): lowPowerCalmFrameInterval
        case (true, true): lowPowerUrgentFrameInterval
        }
    }

    /// The largest opacity change between two frames at `interval`: the
    /// breath's steepest slope times the frame time.
    static func largestOpacityStep(isUrgent: Bool, interval: Double) -> Double {
        let p = isUrgent ? urgentPeriod : period
        // d/dt of (1 − cos 2πt/p)/2 peaks at π/p.
        return (litOpacity - dimOpacity) * Double.pi / p * interval
    }
}
