//
//  TimedCache.swift
//  PixelHandCore – Performance
//
//  A value read from somewhere slow (a system call, an IPC) and reused for
//  a short while. The Mac's input path asked `AXIsProcessTrusted()` on
//  every pointer move, scroll and click (up to 120 a second while the
//  finger moves); the answer only changes when the person flips the
//  Settings toggle, so a one-second reuse costs nothing a person can see.
//

import Foundation

/// Reuses a value for `lifetime` seconds after it was read.
public struct TimedCache<Value>: Sendable where Value: Sendable {
    /// How long a read is reused, in seconds.
    public let lifetime: Double
    private var stored: Value?
    private var readAt: Double = 0

    public init(lifetime: Double) {
        self.lifetime = max(0, lifetime)
    }

    /// The cached value if it is younger than `lifetime` at `now`, else
    /// `read()`'s answer, which is kept. A clock that went backwards
    /// reads again.
    public mutating func value(now: Double, read: () -> Value) -> Value {
        if let stored, now >= readAt, now - readAt < lifetime {
            return stored
        }
        let fresh = read()
        stored = fresh
        readAt = now
        return fresh
    }

    /// Forgets the value, so the next ask reads (after a known change).
    public mutating func invalidate() {
        stored = nil
    }

    /// Whether a value is held (fresh or not).
    public var hasValue: Bool { stored != nil }
}
