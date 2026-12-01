//
//  PixelHandPerf.swift
//  Pixel Hand – Shared
//
//  The performance pass's signposts (`Integration/BRIEF-performance.md`):
//  `os_signpost` intervals and events in the private `PixelHandPerf`
//  subsystem, named by Core's `PerfSignpost`. Instruments shows them in
//  Points of Interest and the os_signpost instrument; the Mac build
//  session measures the budgets in `PerfBudget` with them (Part B).
//
//  Privacy: a signpost carries its static name and at most a number (a
//  byte count, a request number). Never text, a field's contents, an app
//  or window name. When nobody is recording, a signpost costs a check of
//  one flag.
//

import Foundation
import os

enum PixelHandPerf {
    static let signposter = OSSignposter(subsystem: PerfSignpost.subsystem, category: PerfSignpost.category)

    /// A running interval, ended with `end(_:)`.
    struct Interval: @unchecked Sendable {
        fileprivate let signpost: PerfSignpost
        fileprivate let state: OSSignpostIntervalState
    }

    /// Starts `signpost`'s interval. `id` pairs overlapping intervals of
    /// the same kind (a request number); leave it out for one at a time.
    static func begin(_ signpost: PerfSignpost, id: UInt64? = nil) -> Interval {
        let signpostID = id.map { OSSignpostID($0) } ?? signposter.makeSignpostID()
        return Interval(signpost: signpost, state: signposter.beginInterval(signpost.name, id: signpostID))
    }

    /// Ends an interval started with `begin`.
    static func end(_ interval: Interval) {
        signposter.endInterval(interval.signpost.name, interval.state)
    }

    /// One event, such as a coalesced pointer flush or a displayed frame.
    static func event(_ signpost: PerfSignpost) {
        signposter.emitEvent(signpost.name)
    }

    /// One event with a number (a byte count, a frame number).
    static func event(_ signpost: PerfSignpost, value: Int) {
        signposter.emitEvent(signpost.name, "\(value, privacy: .public)")
    }

    /// Intervals that begin in one place and end in another (an edit sent
    /// here, its answer handled there), by request number. At most 64 are
    /// held; a lost answer's interval is dropped, never ended late.
    private static let keyed = OSAllocatedUnfairLock(initialState: [KeyedInterval: Interval]())

    private struct KeyedInterval: Hashable {
        let signpost: PerfSignpost
        let key: UInt64
    }

    /// Starts `signpost`'s interval for `key`, to end with `endKeyed`.
    static func beginKeyed(_ signpost: PerfSignpost, key: UInt64) {
        let interval = begin(signpost, id: key)
        keyed.withLock { book in
            if book.count >= 64 { book.removeAll() }
            book[KeyedInterval(signpost: signpost, key: key)] = interval
        }
    }

    /// Ends `signpost`'s interval for `key`, if one is running.
    static func endKeyed(_ signpost: PerfSignpost, key: UInt64) {
        let interval = keyed.withLock { $0.removeValue(forKey: KeyedInterval(signpost: signpost, key: key)) }
        if let interval { end(interval) }
    }

    /// Runs `body` inside `signpost`'s interval.
    @discardableResult
    static func measure<T>(_ signpost: PerfSignpost, _ body: () throws -> T) rethrows -> T {
        let interval = begin(signpost)
        defer { end(interval) }
        return try body()
    }
}
