//
//  MirrorFramePacing.swift
//  PixelHandCore
//
//  Build 37 perf Part B: the mirror delivered 15 fps (a 67 ms capture
//  interval). Three things could hold it there, and each is handled here:
//
//  1. The default frame rate was 20 fps. It is 30 now: the Mac's mirror
//     CPU was 12 % at 15 fps against a 25 % budget. Devices that saved
//     the old default (in Settings or in a Mac's memory) are raised once,
//     by `MirrorFrameRateDefault.migrated(_:)`.
//  2. The capture's minimum frame interval was exactly 1 / fps. Frames
//     arrive on the display's refresh (16.7 ms at 60 Hz), so at 20 fps the
//     third refresh (50.0 ms) lands a hair under 1 / 20 s as often as not,
//     and the capture waits for the fourth: 66.7 ms, 15 fps. The interval
//     asked of the capture now has 10 % slack, so the refresh at 1 / fps
//     is kept (`MirrorCapturePacing`).
//  3. The away policy (`AwayQualityPolicy`) caps at 15 fps. It now ignores
//     the round trip on loopback and waits for a few samples before a slow
//     round trip counts, so one slow pong at launch doesn't latch it.
//

import Foundation

/// The mirror's frame-rate default and the one-time raise from the old one.
public enum MirrorFrameRateDefault {
    /// Frames per second asked for when nothing else is chosen.
    public static let fps = 30
    /// The default before build 38.
    public static let previousFPS = 20
    /// `UserDefaults` key set once the old default has been raised.
    public static let migrationKey = "settings.mirrorFrameRate.default30"
    /// The same, for the per-Mac memory book.
    public static let bookMigrationKey = "settings.macMemory.mirrorDefault30"

    /// A stored rate after the build 38 raise: the old default (and an
    /// unset 0) becomes the new default; any other choice is kept.
    public static func migrated(_ stored: Int) -> Int {
        stored == previousFPS || stored == 0 ? fps : stored
    }
}

extension MacMemoryBook {
    /// Raises every remembered Mac whose mirror kept the old default frame
    /// rate. Returns whether anything changed.
    @discardableResult
    public mutating func raiseOldDefaultMirrorFrameRate() -> Bool {
        var changed = false
        for mac in macs {
            guard let mirror = mac.mirror else { continue }
            let raised = MirrorFrameRateDefault.migrated(mirror.frameRate)
            guard raised != mirror.frameRate else { continue }
            update(mac.deviceID) { $0.mirror?.frameRate = raised }
            changed = true
        }
        return changed
    }
}

/// The minimum frame interval the Mac asks its screen capture for.
public enum MirrorCapturePacing {
    /// The fraction of 1 / fps asked for. Below 1 so the display refresh
    /// that lands at 1 / fps (give or take its jitter) is kept, not
    /// skipped for the next one. Still above the refresh before it at
    /// every supported rate, so the capture doesn't run faster than asked.
    public static let slack = 0.9

    /// The interval as a fraction `value / timescale` seconds, ready for
    /// `CMTime(value:timescale:)`. `fps` is clamped to 1...120.
    public static func minimumFrameInterval(fps: Int) -> (value: Int64, timescale: Int32) {
        let clamped = Int32(min(max(fps, 1), 120))
        return (value: Int64((slack * 10).rounded()), timescale: clamped * 10)
    }

    /// The same interval in seconds.
    public static func minimumFrameIntervalSeconds(fps: Int) -> Double {
        let interval = minimumFrameInterval(fps: fps)
        return Double(interval.value) / Double(interval.timescale)
    }

    /// The interval a capture paced at `intervalSeconds` actually delivers
    /// on a display refreshing every `refreshSeconds`: the first refresh
    /// that lands at or after the interval. Each refresh lands `jitter`
    /// late (negative: early) against its nominal time.
    public static func deliveredInterval(
        intervalSeconds: Double,
        refreshSeconds: Double,
        jitter: Double
    ) -> Double {
        guard refreshSeconds > 0 else { return intervalSeconds }
        var refreshes = 1.0
        while refreshes * refreshSeconds + jitter < intervalSeconds - 1e-12 {
            refreshes += 1
        }
        return refreshes * refreshSeconds
    }
}
