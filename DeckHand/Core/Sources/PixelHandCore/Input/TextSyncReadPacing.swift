//
//  TextSyncReadPacing.swift
//  PixelHandCore
//
//  Build 37 perf Part B: the live-sync round trip was p95 ≈ 130 ms against
//  a 120 ms budget, and the Mac's apply step (`liveSync.apply`: type, then
//  read back) was p50 90 ms of it. Most of that was fixed waits, not reads:
//
//  - Before checking an edit, the Mac read the field until two reads 25 ms
//    apart agreed, in case keys it had posted were still on their way. It
//    did so even when it had posted nothing since the field last settled.
//  - After typing, it polled for the text every 25 ms. Typing usually
//    lands within a few milliseconds, so the first poll at 25 ms was
//    mostly waiting.
//  - It then read the field once more to answer, right after the read
//    that saw the typing land.
//
//  This plans the reads so the guarantees stay (nothing is typed against a
//  field that keys are still changing; the answer follows the state that
//  shows the edit) and the waits go where they're needed.
//

import Foundation

public enum TextSyncReadPacing {
    /// Delay between reads while waiting for posted keys to settle.
    public static let stableInterval: Duration = .milliseconds(25)
    /// Reads while waiting for posted keys to settle, at most.
    public static let stableReads = 8
    /// Keys posted at least this long ago have reached the field.
    public static let settledAfterPost: Duration = .milliseconds(200)

    /// Whether the field must be read until it's stable before an edit is
    /// checked, or one read is enough.
    ///
    /// - Parameters:
    ///   - postSerial: the Mac's count of input events posted so far.
    ///   - settledSerial: that count when the field was last seen settled
    ///     (a stable read, or typing seen landing). `nil` if never.
    ///   - sinceLastPost: time since the last posted event; `nil` if none
    ///     was ever posted.
    public static func needsStableRead(
        postSerial: UInt64,
        settledSerial: UInt64?,
        sinceLastPost: Duration?
    ) -> Bool {
        guard let sinceLastPost else { return false }
        if settledSerial == postSerial { return false }
        return sinceLastPost < settledAfterPost
    }

    /// How long the Mac waits, in all, for its typing to show.
    public static let landedBudget: Duration = .milliseconds(500)

    /// Delays between reads while waiting for typing to land: short at
    /// first, when it usually lands, then the old 25 ms. They add up to at
    /// least `landedBudget`, so a slow app gets as long as before.
    public static let landedDelays: [Duration] = {
        var delays: [Duration] = [.milliseconds(3), .milliseconds(5), .milliseconds(8), .milliseconds(12)]
        var total = delays.reduce(Duration.zero, +)
        while total < landedBudget {
            delays.append(stableInterval)
            total += stableInterval
        }
        return delays
    }()

    /// Reads while waiting for typing to land, at most: one before each
    /// delay and one after the last.
    public static var landedReads: Int { landedDelays.count + 1 }

    /// The delay after landed read `index` (0-based), or `nil` after the
    /// last read.
    public static func landedDelay(after index: Int) -> Duration? {
        landedDelays.indices.contains(index) ? landedDelays[index] : nil
    }
}
