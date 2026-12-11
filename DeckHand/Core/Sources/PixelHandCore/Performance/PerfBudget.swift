//
//  PerfBudget.swift
//  PixelHandCore – Performance
//
//  The performance budgets both apps are measured against
//  (`Integration/BRIEF-performance.md`, DECISIONS 2026-11-30). The Mac
//  build session measures each one with Instruments (p50 and p95) and
//  records "measured against budget" in STATUS.md; anything over budget
//  becomes a P2. The table lives in Core so the numbers have one home, the
//  tests pin them, and the signposts (`PerfSignpost`) name what each one
//  is measured with.
//

import Foundation

/// One thing that is measured.
public enum PerfMetric: String, Sendable, Hashable, CaseIterable, Codable {
    case keyToMacEvent
    case pointerToMacEvent
    case liveSyncRoundTrip
    case mirrorGlassToGlass
    case macIdleCPU
    case macConnectedCPU
    case macMirrorCPU
    case iPadPointerIdleCPU
    case iPadMemoryWithMirror
    case iPadColdLaunch
    case reconnectAfterBlip
    case leaksOverTenMinutes
}

/// The unit a budget's limit is in.
public enum PerfUnit: String, Sendable, Hashable, Codable {
    case milliseconds
    /// Percent of one CPU core.
    case percentOfCore
    case megabytes
    /// A count (leaks).
    case count
}

/// One budget: a metric, its limit and how it is read.
public struct PerfBudget: Sendable, Hashable, Identifiable {
    public var id: PerfMetric { metric }
    public let metric: PerfMetric
    /// What is measured, as STATUS.md names it.
    public let title: String
    /// The limit, in `unit`. The measurement must be at or under it
    /// (`isStrict` makes it strictly under).
    public let limit: Double
    public let unit: PerfUnit
    /// The percentile compared with the limit (95 for latencies; 50 for a
    /// steady average such as idle CPU).
    public let percentile: Int
    /// `true` when the measurement must be strictly under the limit
    /// ("< 1%"), `false` for "≤".
    public let isStrict: Bool
    /// How the Mac session measures it (Part B).
    public let howToMeasure: String
    /// The signposts that bracket it, if any.
    public let signposts: [PerfSignpost]

    public init(
        metric: PerfMetric,
        title: String,
        limit: Double,
        unit: PerfUnit,
        percentile: Int,
        isStrict: Bool,
        howToMeasure: String,
        signposts: [PerfSignpost]
    ) {
        self.metric = metric
        self.title = title
        self.limit = limit
        self.unit = unit
        self.percentile = percentile
        self.isStrict = isStrict
        self.howToMeasure = howToMeasure
        self.signposts = signposts
    }

    /// Whether `measured` (in `unit`) is within the budget.
    public func isMet(by measured: Double) -> Bool {
        guard measured.isFinite else { return false }
        return isStrict ? measured < limit : measured <= limit
    }
}

public extension PerfBudget {
    /// Every budget, in the brief's order.
    static let all: [PerfBudget] = [
        PerfBudget(
            metric: .keyToMacEvent, title: "Key press → Mac event, Wi-Fi",
            limit: 30, unit: .milliseconds, percentile: 95, isStrict: false,
            howToMeasure: "System Trace on both devices; iPad input.send to Mac input.key interval end",
            signposts: [.inputSend, .macKeyPost]
        ),
        PerfBudget(
            metric: .pointerToMacEvent, title: "Pointer move → Mac event",
            limit: 20, unit: .milliseconds, percentile: 95, isStrict: false,
            howToMeasure: "System Trace; iPad pointer.flush to Mac pointer.post",
            signposts: [.pointerFlush, .macPointerPost]
        ),
        PerfBudget(
            metric: .liveSyncRoundTrip, title: "Live-sync edit round trip",
            limit: 120, unit: .milliseconds, percentile: 95, isStrict: false,
            howToMeasure: "Points of Interest on the iPad: liveSync.roundTrip; Mac liveSync.apply for the Mac's share",
            signposts: [.liveSyncRoundTrip, .macLiveSyncApply]
        ),
        PerfBudget(
            metric: .mirrorGlassToGlass, title: "Mirror glass-to-glass at 30 fps or more",
            limit: 120, unit: .milliseconds, percentile: 95, isStrict: false,
            howToMeasure: "Mac mirror.captureLatency + mirror.encode + mirror.send, iPad mirror.decode + mirror.display; a filmed clock for the total. Delivered fps from mirror.capture events, drops (and why) from mirror.drop",
            signposts: [.macMirrorCaptureLatency, .macMirrorEncode, .macMirrorSend, .mirrorDecode, .mirrorDisplay]
        ),
        PerfBudget(
            metric: .macIdleCPU, title: "Mac idle CPU, nothing connected",
            limit: 1, unit: .percentOfCore, percentile: 50, isStrict: true,
            howToMeasure: "Time Profiler or Activity Monitor over 2 minutes, panel closed",
            signposts: []
        ),
        PerfBudget(
            metric: .macConnectedCPU, title: "Mac CPU, connected, mirror off",
            limit: 5, unit: .percentOfCore, percentile: 50, isStrict: true,
            howToMeasure: "Time Profiler over 2 minutes with the iPad on the Pointer surface",
            signposts: []
        ),
        PerfBudget(
            metric: .macMirrorCPU, title: "Mac CPU, mirror on",
            limit: 25, unit: .percentOfCore, percentile: 50, isStrict: true,
            howToMeasure: "Time Profiler over 2 minutes mirroring the main display, with only the mirror running and something moving on screen (a static screen sends almost no frames)",
            signposts: [.macMirrorCapture, .macMirrorEncode]
        ),
        PerfBudget(
            metric: .iPadPointerIdleCPU, title: "iPad CPU, Pointer surface, idle",
            limit: 3, unit: .percentOfCore, percentile: 50, isStrict: true,
            howToMeasure: "Time Profiler on the iPad, connected, no touches, 2 minutes",
            signposts: []
        ),
        PerfBudget(
            metric: .iPadMemoryWithMirror, title: "iPad memory with the mirror",
            limit: 250, unit: .megabytes, percentile: 95, isStrict: true,
            howToMeasure: "Allocations (persistent bytes) with the mirror on for 5 minutes",
            signposts: []
        ),
        PerfBudget(
            metric: .iPadColdLaunch, title: "Cold launch to interactive, iPad",
            limit: 1500, unit: .milliseconds, percentile: 95, isStrict: true,
            howToMeasure: "App Launch template; launch.firstInteractive interval",
            signposts: [.launchToInteractive]
        ),
        PerfBudget(
            metric: .reconnectAfterBlip, title: "Reconnect after a Wi-Fi blip",
            limit: 2000, unit: .milliseconds, percentile: 95, isStrict: true,
            howToMeasure: "Points of Interest: connect.reconnect interval, Wi-Fi toggled off for 3 s",
            signposts: [.reconnect]
        ),
        PerfBudget(
            metric: .leaksOverTenMinutes, title: "Leaks over 10 minutes of use",
            limit: 0, unit: .count, percentile: 50, isStrict: false,
            howToMeasure: "Leaks instrument on both apps: connect, mirror, Type, Deck, disconnect, reconnect",
            signposts: []
        ),
    ]

    /// The budget for `metric`.
    static func budget(for metric: PerfMetric) -> PerfBudget? {
        all.first { $0.metric == metric }
    }
}
