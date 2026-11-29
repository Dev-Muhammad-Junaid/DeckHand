//
//  MacPillSwitchPlan.swift
//  PixelHandCore – Macs
//
//  Layout C (`08-Deck-Rethink.md` §8): with two or more Macs in reach, a
//  sideways swipe on the header's Mac pill switches to the next or previous
//  one. Order is the Macs list's (My Macs, the sidebar, ⌘1–⌘4), and it
//  wraps: past the last Mac comes the first. Swiping left brings in the
//  next Mac, as pages do; the pill's name slides the way the finger went.
//  With one Mac the pill doesn't swipe at all.
//

import Foundation

public enum MacPillSwitchPlan {
    /// How far the finger must travel sideways to switch.
    public static let threshold = 40.0
    /// The pill follows the finger this much, up to `followLimit`.
    public static let followResistance = 0.25
    public static let followLimit = 24.0

    /// Which way the pill's name slides on a switch.
    public enum Slide: String, Sendable, Hashable {
        /// The old name leaves to the leading side; the new one comes in
        /// from the trailing side (a swipe toward leading: next).
        case towardLeading
        /// The reverse (a swipe toward trailing: previous).
        case towardTrailing
    }

    /// The Macs a swipe can land on, in list order: those in reach, the
    /// focused one and one being dialled.
    public static func candidates(_ listings: [MacListing]) -> [MacListing] {
        listings.filter { $0.isReachable || $0.isActive || $0.isConnecting }
    }

    /// Whether the pill swipes (and offers "Next Mac"/"Previous Mac"):
    /// two or more Macs to move between.
    public static func canSwitch(_ listings: [MacListing]) -> Bool {
        candidates(listings).count >= 2
    }

    /// The step for a finished drag: +1 (next) for a swipe toward leading,
    /// -1 (previous) toward trailing, `nil` for a short or mostly-vertical
    /// drag. `translationX` is in leading-to-trailing points.
    public static func step(translationX: Double, translationY: Double) -> Int? {
        guard abs(translationX) > abs(translationY), abs(translationX) >= threshold else { return nil }
        return translationX < 0 ? 1 : -1
    }

    /// The Mac `step` lands on from `activeDeviceID`, wrapping at both
    /// ends. `nil` when there is no other Mac.
    public static func target(from activeDeviceID: UUID?, step: Int, in listings: [MacListing]) -> MacListing? {
        let macs = candidates(listings)
        guard macs.count >= 2, step != 0 else { return nil }
        guard let activeDeviceID, let index = macs.firstIndex(where: { $0.deviceID == activeDeviceID }) else {
            return step > 0 ? macs.first : macs.last
        }
        let count = macs.count
        let next = ((index + step) % count + count) % count
        return macs[next].deviceID == activeDeviceID ? nil : macs[next]
    }

    /// The slide for a step.
    public static func slide(step: Int) -> Slide {
        step > 0 ? .towardLeading : .towardTrailing
    }

    /// How far the pill follows the finger while dragging (0 under Reduce
    /// Motion or with one Mac).
    public static func followOffset(translationX: Double, translationY: Double, canSwitch: Bool, reduceMotion: Bool) -> Double {
        guard canSwitch, !reduceMotion, abs(translationX) > abs(translationY) else { return 0 }
        return max(-followLimit, min(followLimit, translationX * followResistance))
    }

    /// VoiceOver's named actions on the pill.
    public static let nextActionName = "Next Mac"
    public static let previousActionName = "Previous Mac"

    /// The pill's VoiceOver hint.
    public static func hint(canSwitch: Bool, opensSidebar: Bool) -> String {
        let tap = opensSidebar ? "Shows the Macs sidebar." : "Shows My Macs."
        return canSwitch ? "\(tap) Swipe left or right to switch Macs." : tap
    }
}
