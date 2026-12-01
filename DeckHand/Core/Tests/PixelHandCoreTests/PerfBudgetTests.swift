//
//  PerfBudgetTests.swift
//  PixelHandCoreTests
//
//  The perf lane's Core pieces: the budget table (`PerfBudget`), the
//  signpost names (`PerfSignpost`), the timed cache the Mac's input path
//  uses for the Accessibility check, the status item's tick and the live
//  dot's pace.
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("Perf: the budget table")
struct PerfBudgetTableTests {
    @Test("Every metric has exactly one budget")
    func everyMetricHasOne() {
        #expect(PerfBudget.all.count == PerfMetric.allCases.count)
        #expect(Set(PerfBudget.all.map(\.metric)) == Set(PerfMetric.allCases))
        for metric in PerfMetric.allCases {
            #expect(PerfBudget.budget(for: metric) != nil)
        }
    }

    @Test("The brief's numbers are the table's numbers")
    func numbers() {
        func limit(_ metric: PerfMetric) -> Double? { PerfBudget.budget(for: metric)?.limit }
        #expect(limit(.keyToMacEvent) == 30)
        #expect(limit(.pointerToMacEvent) == 20)
        #expect(limit(.liveSyncRoundTrip) == 120)
        #expect(limit(.mirrorGlassToGlass) == 120)
        #expect(limit(.macIdleCPU) == 1)
        #expect(limit(.macConnectedCPU) == 5)
        #expect(limit(.macMirrorCPU) == 25)
        #expect(limit(.iPadPointerIdleCPU) == 3)
        #expect(limit(.iPadMemoryWithMirror) == 250)
        #expect(limit(.iPadColdLaunch) == 1500)
        #expect(limit(.reconnectAfterBlip) == 2000)
        #expect(limit(.leaksOverTenMinutes) == 0)
    }

    @Test("Latencies are read at p95 in milliseconds, CPU in percent of a core")
    func unitsAndPercentiles() {
        for metric in [PerfMetric.keyToMacEvent, .pointerToMacEvent, .liveSyncRoundTrip, .mirrorGlassToGlass] {
            #expect(PerfBudget.budget(for: metric)?.unit == .milliseconds)
            #expect(PerfBudget.budget(for: metric)?.percentile == 95)
        }
        for metric in [PerfMetric.macIdleCPU, .macConnectedCPU, .macMirrorCPU, .iPadPointerIdleCPU] {
            #expect(PerfBudget.budget(for: metric)?.unit == .percentOfCore)
        }
        #expect(PerfBudget.budget(for: .iPadMemoryWithMirror)?.unit == .megabytes)
    }

    @Test("≤ budgets accept the limit, < budgets don't")
    func isMet() throws {
        let key = try #require(PerfBudget.budget(for: .keyToMacEvent))
        #expect(key.isMet(by: 30))
        #expect(!key.isMet(by: 30.1))
        let idle = try #require(PerfBudget.budget(for: .macIdleCPU))
        #expect(idle.isMet(by: 0.4))
        #expect(!idle.isMet(by: 1))
        #expect(!idle.isMet(by: .nan))
        let leaks = try #require(PerfBudget.budget(for: .leaksOverTenMinutes))
        #expect(leaks.isMet(by: 0))
        #expect(!leaks.isMet(by: 1))
    }

    @Test("Every budget says how to measure it, with a title")
    func described() {
        for budget in PerfBudget.all {
            #expect(!budget.title.isEmpty)
            #expect(!budget.howToMeasure.isEmpty)
            #expect(budget.limit >= 0)
        }
    }

    @Test("Each latency budget names the signposts that bracket it")
    func latencySignposts() {
        #expect(PerfBudget.budget(for: .keyToMacEvent)?.signposts.contains(.macKeyPost) == true)
        #expect(PerfBudget.budget(for: .pointerToMacEvent)?.signposts.contains(.macPointerPost) == true)
        #expect(PerfBudget.budget(for: .liveSyncRoundTrip)?.signposts.contains(.liveSyncRoundTrip) == true)
        #expect(PerfBudget.budget(for: .mirrorGlassToGlass)?.signposts.contains(.mirrorDecode) == true)
        #expect(PerfBudget.budget(for: .iPadColdLaunch)?.signposts == [.launchToInteractive])
        #expect(PerfBudget.budget(for: .reconnectAfterBlip)?.signposts == [.reconnect])
    }
}

@Suite("Perf: signpost names")
struct PerfSignpostTests {
    @Test("Names are unique, short and free of anything but dotted words")
    func names() {
        let names = PerfSignpost.allCases.map(\.nameText)
        #expect(Set(names).count == names.count)
        for name in names {
            #expect(!name.isEmpty && name.count <= 32)
            #expect(name.allSatisfy { $0.isLetter || $0 == "." })
        }
    }

    @Test("The subsystem is PixelHandPerf, shown under Points of Interest")
    func subsystem() {
        #expect(PerfSignpost.subsystem == "PixelHandPerf")
        #expect(PerfSignpost.category == "PointsOfInterest")
    }

    @Test("Names stay stable: Part B's trace filters use them")
    func stable() {
        #expect(PerfSignpost.macKeyPost.nameText == "input.key")
        #expect(PerfSignpost.macPointerPost.nameText == "pointer.post")
        #expect(PerfSignpost.liveSyncRoundTrip.nameText == "liveSync.roundTrip")
        #expect(PerfSignpost.mirrorDecode.nameText == "mirror.decode")
        #expect(PerfSignpost.launchToInteractive.nameText == "launch.firstInteractive")
        #expect(PerfSignpost.reconnect.nameText == "connect.reconnect")
    }

    @Test("Coalesced flushes and single frames are events; the rest are intervals")
    func kinds() {
        #expect(!PerfSignpost.pointerFlush.isInterval)
        #expect(!PerfSignpost.mirrorDisplay.isInterval)
        #expect(!PerfSignpost.macMirrorCapture.isInterval)
        #expect(PerfSignpost.macKeyPost.isInterval)
        #expect(PerfSignpost.paletteSearch.isInterval)
    }

    @Test("Each side's signposts are the ones that side can see")
    func sides() {
        #expect(PerfSignpost.macKeyPost.side == .mac)
        #expect(PerfSignpost.macMirrorEncode.side == .mac)
        #expect(PerfSignpost.inputSend.side == .remote)
        #expect(PerfSignpost.mirrorDecode.side == .remote)
        #expect(PerfSignpost.launchToInteractive.side == .both)
    }
}

@Suite("Perf: timed cache")
struct TimedCacheTests {
    @Test("A read is reused within its lifetime and read again after")
    func reuse() {
        var cache = TimedCache<Bool>(lifetime: 1)
        var reads = 0
        let read = { () -> Bool in reads += 1; return true }
        let v1 = cache.value(now: 10, read: read)
        #expect(v1)
        let v2 = cache.value(now: 10.5, read: read)
        #expect(v2)
        let v3 = cache.value(now: 10.99, read: read)
        #expect(v3)
        #expect(reads == 1)
        let v4 = cache.value(now: 11, read: read)
        #expect(v4)
        #expect(reads == 2)
    }

    @Test("120 pointer moves a second cost one read a second")
    func pointerRate() {
        var cache = TimedCache<Bool>(lifetime: 1)
        var reads = 0
        for i in 0..<240 {
            _ = cache.value(now: 100 + Double(i) / 120) { reads += 1; return true }
        }
        #expect(reads == 2)
    }

    @Test("A changed answer shows after the lifetime, or at once after invalidate")
    func change() {
        var cache = TimedCache<Bool>(lifetime: 1)
        let v101 = cache.value(now: 0) { false }
        #expect(v101 == false)
        let v102 = cache.value(now: 0.5) { true }
        #expect(v102 == false)
        let v103 = cache.value(now: 1.0) { true }
        #expect(v103 == true)
        cache.invalidate()
        #expect(!cache.hasValue)
        let v104 = cache.value(now: 1.1) { false }
        #expect(v104 == false)
    }

    @Test("A clock that goes backwards reads again; a zero lifetime always reads")
    func edges() {
        var cache = TimedCache<Int>(lifetime: 1)
        let v105 = cache.value(now: 5) { 1 }
        #expect(v105 == 1)
        let v106 = cache.value(now: 4) { 2 }
        #expect(v106 == 2)
        var never = TimedCache<Int>(lifetime: 0)
        let v107 = never.value(now: 1) { 1 }
        #expect(v107 == 1)
        let v108 = never.value(now: 1) { 2 }
        #expect(v108 == 2)
        #expect(TimedCache<Int>(lifetime: -3).lifetime == 0)
    }
}

@Suite("Perf: the status item's tick")
struct MenuBarHandTickTests {
    typealias State = MenuBarHandState

    @Test("Ready with nothing connected wakes only as a slow safety net")
    func idle() {
        let inputs = State.Inputs(isRunning: true)
        #expect(State.resolve(inputs) == .ready)
        #expect(State.nextTick(for: .ready, inputs: inputs, reduceMotion: false) == State.idleTickInterval)
        #expect(State.idleTickInterval >= 5)
    }

    @Test("Animated states tick at their frame rate; Reduce Motion doesn't animate")
    func animated() {
        let asking = State.Inputs(isRunning: true, pendingRequests: 1)
        #expect(State.nextTick(for: .asking, inputs: asking, reduceMotion: false) == 0.5)
        #expect(State.nextTick(for: .asking, inputs: asking, reduceMotion: true) == State.idleTickInterval)
        let receiving = State.Inputs(isRunning: true, liveConnections: 1, secondsSinceReceive: 0.5)
        #expect(State.nextTick(for: .receiving, inputs: receiving, reduceMotion: false) == 0.1)
        // Reduce Motion: wake when the beam's hold ends (1.5 − 0.5 s).
        #expect(abs(State.nextTick(for: .receiving, inputs: receiving, reduceMotion: true) - 1.0) < 1e-9)
    }

    @Test("Being controlled wakes when the hold runs out, at most a second away")
    func activeHold() {
        let early = State.Inputs(isRunning: true, liveConnections: 1, secondsSinceInput: 0.2)
        #expect(State.nextTick(for: .active, inputs: early, reduceMotion: false) == 1)
        let late = State.Inputs(isRunning: true, liveConnections: 1, secondsSinceInput: 1.7)
        #expect(abs(State.nextTick(for: .active, inputs: late, reduceMotion: false) - 0.3) < 1e-9)
        let over = State.Inputs(isRunning: true, liveConnections: 1, secondsSinceInput: 2.5)
        #expect(State.nextTick(for: .active, inputs: over, reduceMotion: false) == State.minimumTickInterval)
    }

    @Test("Connected and locked follow the lock monitor's second; starting looks again soon")
    func others() {
        let connected = State.Inputs(isRunning: true, liveConnections: 1)
        #expect(State.nextTick(for: .connected, inputs: connected, reduceMotion: false) == 1)
        #expect(State.nextTick(for: .locked, inputs: connected, reduceMotion: false) == 1)
        let starting = State.Inputs(isRunning: false)
        #expect(State.nextTick(for: .notReady, inputs: starting, reduceMotion: false) == 0.5)
        let failed = State.Inputs(isRunning: false, failedToStart: true)
        #expect(State.nextTick(for: .notReady, inputs: failed, reduceMotion: false) == State.idleTickInterval)
    }

    @Test("Every state's wait is positive and finite")
    func bounded() {
        let inputs = State.Inputs(isRunning: true, liveConnections: 1, secondsSinceInput: .nan, secondsSinceReceive: -1)
        for state in State.allCases {
            for reduce in [false, true] {
                let wait = State.nextTick(for: state, inputs: inputs, reduceMotion: reduce)
                #expect(wait.isFinite && wait >= State.minimumTickInterval)
            }
        }
    }
}

@Suite("Perf: the live dot's pace")
struct LivePixelPaceTests {
    @Test("Calm breath at 20 fps, urgent at 30, Low Power slower for both")
    func intervals() {
        #expect(abs(LivePixelBreath.frameInterval(isUrgent: false, lowPower: false) - 0.05) < 1e-9)
        #expect(abs(LivePixelBreath.frameInterval(isUrgent: true, lowPower: false) - 1.0 / 30) < 1e-9)
        #expect(abs(LivePixelBreath.frameInterval(isUrgent: false, lowPower: true) - 0.1) < 1e-9)
        #expect(LivePixelBreath.frameInterval(isUrgent: true, lowPower: true) > LivePixelBreath.frameInterval(isUrgent: true, lowPower: false))
    }

    @Test("No step between two frames is bigger than 6 % opacity")
    func smooth() {
        for urgent in [false, true] {
            for lowPower in [false, true] {
                let interval = LivePixelBreath.frameInterval(isUrgent: urgent, lowPower: lowPower)
                #expect(LivePixelBreath.largestOpacityStep(isUrgent: urgent, interval: interval) <= 0.06)
            }
        }
        // The calm breath at its normal pace: about 3 %.
        #expect(LivePixelBreath.largestOpacityStep(isUrgent: false, interval: LivePixelBreath.calmFrameInterval) < 0.035)
    }

    @Test("The measured step agrees with sampling the breath")
    func sampled() {
        let interval = LivePixelBreath.calmFrameInterval
        var largest = 0.0
        var t = LivePixelBreath.settleDelay
        while t < LivePixelBreath.settleDelay + LivePixelBreath.period {
            let a = LivePixelBreath.frame(elapsed: t, size: 6).opacity
            let b = LivePixelBreath.frame(elapsed: t + interval, size: 6).opacity
            largest = max(largest, abs(a - b))
            t += interval / 3
        }
        #expect(largest <= LivePixelBreath.largestOpacityStep(isUrgent: false, interval: interval) + 1e-9)
    }
}

@Suite("Perf: app search keeps its answers")
struct AppSearchPerfRegressionTests {
    @Test("Fuzzy, ties and limits rank as before the precomputed characters")
    func ranking() {
        let apps = [
            InstalledAppInfo(bundleID: "com.apple.Safari", displayName: "Safari", iconData: nil),
            InstalledAppInfo(bundleID: "com.example.sfr", displayName: "Safari Technology Preview", iconData: nil),
            InstalledAppInfo(bundleID: "com.example.cafe", displayName: "Café", iconData: nil),
            InstalledAppInfo(bundleID: "com.microsoft.VSCode", displayName: "Visual Studio Code", iconData: nil),
        ]
        let index = AppSearchIndex(apps: apps)
        #expect(index.search("sfri").map(\.app.bundleID) == ["com.apple.Safari", "com.example.sfr"])
        #expect(index.search("sfri").first?.kind == .fuzzy)
        #expect(index.search("cafe").first?.app.bundleID == "com.example.cafe")
        #expect(index.search("vsc").first?.kind == .initials)
        #expect(index.search("saf", limit: 1).map(\.app.bundleID) == ["com.apple.Safari"])
        #expect(AppSearchIndex.fuzzyScore("sfri", in: index.entries[0]) == AppSearchIndex.fuzzyScore(Array("sfri"), in: index.entries[0]))
    }
}

@Suite("Perf: the app icon cache key")
struct AppIconCacheKeyTests {
    @Test("The same icon gives the same key; another app, size or ending another")
    func keys() {
        let png = Data((0..<4_000).map { UInt8($0 % 251) })
        let key = AppIconCacheKey.make(bundleID: "com.apple.Safari", data: png)
        #expect(key == AppIconCacheKey.make(bundleID: "com.apple.Safari", data: png))
        #expect(key != AppIconCacheKey.make(bundleID: "com.apple.Notes", data: png))
        #expect(key != AppIconCacheKey.make(bundleID: "com.apple.Safari", data: png + Data([1])))
        var changedEnd = png
        changedEnd[changedEnd.count - 1] ^= 0xFF
        #expect(key != AppIconCacheKey.make(bundleID: "com.apple.Safari", data: changedEnd))
        var changedStart = png
        changedStart[3] ^= 0xFF
        #expect(key != AppIconCacheKey.make(bundleID: "com.apple.Safari", data: changedStart))
    }

    @Test("Small and empty icons work, and the key starts with the bundle ID")
    func small() {
        #expect(AppIconCacheKey.make(bundleID: "a", data: Data()).hasPrefix("a|0|"))
        #expect(AppIconCacheKey.make(bundleID: "a", data: Data([1, 2, 3])) != AppIconCacheKey.make(bundleID: "a", data: Data([1, 2, 4])))
    }

    @Test("A key for a 500-app list costs microseconds, not a hash of every byte")
    func cheap() {
        let icons = (0..<500).map { i in Data(repeating: UInt8(i % 256), count: 6_000) }
        Bench.check("appIcon.keys500", limit: 50_000, iterations: 3) {
            for (i, icon) in icons.enumerated() { _ = AppIconCacheKey.make(bundleID: "app\(i)", data: icon) }
        }
    }
}

@Suite("Perf: the mirror pauses in the background")
struct MirrorBackgroundPauseTests {
    @Test("Pauses only an active mirror, in the background, with no PiP that holds or may start")
    func pause() {
        func pause(active: Bool = true, background: Bool = true, holds: Bool = false, mayStart: Bool = false, paused: Bool = false) -> Bool {
            MirrorBackgroundPause.shouldPause(
                isMirrorActive: active, isInBackground: background,
                pipHoldsSession: holds, pipMayStartAutomatically: mayStart, alreadyPaused: paused
            )
        }
        #expect(pause())
        #expect(!pause(active: false))
        #expect(!pause(background: false))
        #expect(!pause(holds: true))
        #expect(!pause(mayStart: true))
        #expect(!pause(paused: true))
    }

    @Test("Resumes in front, or when PiP takes over; never a mirror that was turned off")
    func resume() {
        #expect(MirrorBackgroundPause.shouldResume(isPaused: true, isMirrorActive: true, isInBackground: false, pipHoldsSession: false))
        #expect(MirrorBackgroundPause.shouldResume(isPaused: true, isMirrorActive: true, isInBackground: true, pipHoldsSession: true))
        #expect(!MirrorBackgroundPause.shouldResume(isPaused: true, isMirrorActive: true, isInBackground: true, pipHoldsSession: false))
        #expect(!MirrorBackgroundPause.shouldResume(isPaused: false, isMirrorActive: true, isInBackground: false, pipHoldsSession: false))
        #expect(!MirrorBackgroundPause.shouldResume(isPaused: true, isMirrorActive: false, isInBackground: false, pipHoldsSession: false))
    }

    @Test("The delay leaves time for an automatic PiP and is well inside the Mac's liveness timeout")
    func delay() {
        #expect(MirrorBackgroundPause.delay >= 1)
        #expect(MirrorBackgroundPause.delay < LivenessPolicy.hostTimeout / 4)
    }
}
