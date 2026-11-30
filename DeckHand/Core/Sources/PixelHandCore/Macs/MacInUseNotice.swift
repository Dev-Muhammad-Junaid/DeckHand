//
//  MacInUseNotice.swift
//  PixelHandCore – Multi-Mac
//
//  Build 33 fixes (P3, build 32 walks): while another device held the
//  Mac, a second device sat at "Connecting to <Mac>…" for two minutes with
//  no word why. The Mac can't tell a device that never reaches it (its
//  Bonjour record is fixed at launch, and nothing in protocol 17 names the
//  devices it serves), so the remote works it out: a dial or reconnect
//  that has gone on for `stallLimit` while the Mac is still seen nearby
//  turns the toast into
//
//      "<Mac> is in use by <device>"         the device is known
//      "<Mac> may be in use by another device"  it isn't (the usual case)
//
//  with Try again and Cancel. It says "may" when it is a guess: a Mac that
//  is waking, or a network that drops the dial, looks the same from here.
//  A Mac that has dropped off the network keeps the plain "Connecting to"
//  line (it isn't in use, it's gone), and so does the launch reconnect
//  still waiting for the network to start.
//
//  Pure, tested on Linux; `ContentRootView` shows it, `MacSwitcher` retries.
//

import Foundation

public enum MacInUseNotice {
    /// How long "Connecting to <Mac>…" runs before the toast says the Mac
    /// may be in use. A paired Mac on the same network answers in 1–3 s;
    /// a Mac waking from sleep in under 10.
    public static let stallLimit: Double = 12

    /// Why the remote is waiting, as far as the notice cares.
    public enum Wait: String, Sendable, Hashable {
        /// A dial (a tap, a switch, the launch reconnect's dial).
        case dialing
        /// Redialling a Mac that dropped.
        case reconnecting
        /// The launch reconnect waiting for the network to start: not the
        /// Mac's doing.
        case waitingForNetwork
    }

    /// Whether the toast should say the Mac may be in use.
    /// - Parameters:
    ///   - wait: what the remote is doing.
    ///   - seconds: how long it has been at it, for this Mac.
    ///   - isNearby: the Mac is still seen on the network (Bonjour).
    public static func shows(wait: Wait, seconds: Double, isNearby: Bool) -> Bool {
        guard wait != .waitingForNetwork, isNearby, seconds.isFinite else { return false }
        return seconds >= stallLimit
    }

    /// The toast's line. Names the device only when it's known.
    public static func line(macName: String, holderName: String? = nil) -> String {
        let mac = clean(macName) ?? "The Mac"
        if let holder = clean(holderName) {
            return "\(mac) is in use by \(holder)"
        }
        return "\(mac) may be in use by another device"
    }

    /// What VoiceOver adds after the line.
    public static let hint = "Try again once the other device lets go, or cancel."

    /// The retry button's title.
    public static let retryTitle = "Try again"

    private static func clean(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
