//
//  MirrorBackgroundPause.swift
//  PixelHandCore – Performance
//
//  Energy (perf lane): with the remote in the background and no Picture
//  in Picture, nobody sees the mirror, yet the Mac went on capturing and
//  encoding at full rate until its liveness check dropped the silent
//  connection (`LivenessPolicy.hostTimeout`, 15 s). Now the remote stops
//  the Mac's mirror a moment after it leaves the screen and starts it
//  again when it comes back. Never while PiP shows the mirror or may
//  start by itself (it starts as the app leaves), so PiP keeps a live
//  picture. Uses `mirror.stop` and `mirror.start`, as the Mirror switch
//  does; the protocol is unchanged.
//

import Foundation

public enum MirrorBackgroundPause {
    /// Seconds after the app went to the background before the Mac is
    /// asked to stop: long enough for an automatic PiP to have started.
    public static let delay: Double = 1.5

    /// Whether to stop the Mac's mirror now.
    public static func shouldPause(
        isMirrorActive: Bool,
        isInBackground: Bool,
        pipHoldsSession: Bool,
        pipMayStartAutomatically: Bool,
        alreadyPaused: Bool
    ) -> Bool {
        isMirrorActive && isInBackground && !pipHoldsSession && !pipMayStartAutomatically && !alreadyPaused
    }

    /// Whether a paused mirror should start again: the app is in front,
    /// or PiP now shows it.
    public static func shouldResume(
        isPaused: Bool,
        isMirrorActive: Bool,
        isInBackground: Bool,
        pipHoldsSession: Bool
    ) -> Bool {
        isPaused && isMirrorActive && (!isInBackground || pipHoldsSession)
    }
}
