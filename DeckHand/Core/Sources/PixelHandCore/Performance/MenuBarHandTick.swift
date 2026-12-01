//
//  MenuBarHandTick.swift
//  PixelHandCore – Performance
//
//  How often the Mac's status item needs to look again (perf lane). It
//  used to wake twice a second for ever, even with nothing connected,
//  only to find the hand unchanged. Now it wakes as often as the current
//  state needs: the blink and the beam at their frame rate, a hold
//  ("being controlled", "receiving") exactly when it runs out, the lock
//  state at the lock monitor's pace while a device is connected, and a
//  slow safety net otherwise. Changes it is told about (a request, a
//  connection, input, an arrival) redraw at once and restart the wait.
//

import Foundation

public extension MenuBarHandState {
    /// The blink's half period ("asking", 1 Hz).
    static let blinkFrameInterval: Double = 0.5
    /// The beam's frame ("receiving").
    static let beamFrameInterval: Double = 0.1
    /// Connected or locked: the lock state is read at the lock monitor's
    /// pace (it polls once a second while a device is connected).
    static let connectedTickInterval: Double = 1
    /// Ready or failed, nothing animating: a safety net only.
    static let idleTickInterval: Double = 5
    /// Starting: look again soon, the app is about to be ready.
    static let startingTickInterval: Double = 0.5
    /// The shortest wait, so a hold that just ran out never spins.
    static let minimumTickInterval: Double = 0.05

    /// Seconds until the status item should look again in this state.
    static func nextTick(for state: MenuBarHandState, inputs: Inputs, reduceMotion: Bool) -> Double {
        let wait: Double
        switch state {
        case .asking:
            wait = reduceMotion ? idleTickInterval : blinkFrameInterval
        case .receiving:
            if reduceMotion {
                wait = remaining(receiveHold, since: inputs.secondsSinceReceive) ?? connectedTickInterval
            } else {
                wait = beamFrameInterval
            }
        case .active:
            wait = min(connectedTickInterval, remaining(activeHold, since: inputs.secondsSinceInput) ?? connectedTickInterval)
        case .connected, .locked:
            wait = connectedTickInterval
        case .notReady:
            wait = inputs.failedToStart ? idleTickInterval : startingTickInterval
        case .ready:
            wait = idleTickInterval
        }
        return max(minimumTickInterval, wait)
    }

    /// Seconds left of a `hold` that started `age` seconds ago.
    private static func remaining(_ hold: Double, since age: Double?) -> Double? {
        guard let age, age.isFinite, age >= 0 else { return nil }
        return max(0, hold - age)
    }
}
