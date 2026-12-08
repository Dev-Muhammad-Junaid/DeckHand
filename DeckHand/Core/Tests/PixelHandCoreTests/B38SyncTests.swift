//
//  B38SyncTests.swift
//  PixelHandCoreTests
//
//  Build 38, lane b38-sync: the build 37 findings on live sync, the
//  mirror's frame rate and the live-sync round trip.
//

import Foundation
import Testing
@testable import PixelHandCore

// MARK: - Mirror frame rate (perf P2: 15 fps delivered)

@Suite("Mirror frame rate default and capture pacing (build 38)")
struct B38MirrorFrameRateTests {
    @Test("The default is 30 fps; the old default (and unset) is raised once, other choices kept")
    func defaultAndMigration() {
        #expect(MirrorFrameRateDefault.fps == 30)
        #expect(MirrorFrameRateDefault.migrated(20) == 30)
        #expect(MirrorFrameRateDefault.migrated(0) == 30)
        #expect(MirrorFrameRateDefault.migrated(15) == 15)
        #expect(MirrorFrameRateDefault.migrated(30) == 30)
        #expect(MirrorFrameRateDefault.migrationKey != MirrorFrameRateDefault.bookMigrationKey)
    }

    @Test("Remembered Macs on the old default move to 30; others keep theirs")
    func bookMigration() {
        let a = UUID(), b = UUID(), c = UUID()
        let start = Date(timeIntervalSince1970: 1_000)
        var book = MacMemoryBook()
        book.activated(deviceID: a, name: "A", at: start)
        book.activated(deviceID: b, name: "B", at: start.addingTimeInterval(1))
        book.activated(deviceID: c, name: "C", at: start.addingTimeInterval(2))
        book.update(a) { $0.mirror = MacMirrorMemory(sharpness: "auto", frameRate: 20) }
        book.update(b) { $0.mirror = MacMirrorMemory(sharpness: "sharp", frameRate: 15) }
        let r1 = book.raiseOldDefaultMirrorFrameRate()
        #expect(r1)
        #expect(book.memory(for: a)?.mirror?.frameRate == 30)
        #expect(book.memory(for: a)?.mirror?.sharpness == "auto")
        #expect(book.memory(for: b)?.mirror?.frameRate == 15)
        #expect(book.memory(for: c)?.mirror == nil)
        // Once is enough: nothing left to raise.
        let r2 = book.raiseOldDefaultMirrorFrameRate()
        #expect(!r2)
    }

    @Test("Exactly 1/fps at 60 Hz with jitter skips a refresh: 20 fps delivers 15 (the build 37 trace)")
    func exactIntervalSkipsARefresh() {
        let refresh = 1.0 / 60
        let delivered = MirrorCapturePacing.deliveredInterval(intervalSeconds: 1.0 / 20, refreshSeconds: refresh, jitter: -0.0002)
        #expect(abs(delivered - 4 * refresh) < 1e-9) // 66.7 ms
    }

    @Test("The paced interval keeps the refresh at 1/fps, and never the one before it",
          arguments: [15, 20, 30])
    func pacedIntervalKeepsTheRefresh(fps: Int) {
        let interval = MirrorCapturePacing.minimumFrameIntervalSeconds(fps: fps)
        #expect(interval < 1.0 / Double(fps))
        for refresh in [1.0 / 60, 1.0 / 120] {
            let refreshesPerFrame = ((1.0 / Double(fps)) / refresh).rounded()
            // Late by up to 0.2 ms, or early by the same: still that refresh.
            for jitter in [-0.0002, 0.0, 0.0002] {
                let delivered = MirrorCapturePacing.deliveredInterval(intervalSeconds: interval, refreshSeconds: refresh, jitter: jitter)
                #expect(abs(delivered - refreshesPerFrame * refresh) < 1e-9, "fps \(fps), refresh \(refresh), jitter \(jitter)")
            }
        }
    }

    @Test("The interval is a CMTime-ready fraction, clamped")
    func fraction() {
        let thirty = MirrorCapturePacing.minimumFrameInterval(fps: 30)
        #expect(thirty.value == 9)
        #expect(thirty.timescale == 300)
        #expect(MirrorCapturePacing.minimumFrameInterval(fps: 0).timescale == 10)
        #expect(MirrorCapturePacing.minimumFrameInterval(fps: 1_000).timescale == 1_200)
    }
}

// MARK: - Away policy (perf P2: the 15 fps cap)

@Suite("Away quality on loopback and at a session's start (build 38)")
struct B38AwayQualityTests {
    let request = MirrorRequestShape(fps: 30, maxWidth: 1_920, codec: .jpeg)

    @Test("Loopback is never away, however long the round trip")
    func loopback() {
        var policy = AwayQualityPolicy()
        policy.setLink(.loopback)
        for _ in 0..<10 { policy.noteRoundTrip(0.400) }
        #expect(!policy.isAway)
        #expect(policy.adjust(request, hevcAvailable: false) == request)
    }

    @Test("One slow pong at a session's start doesn't cap the mirror")
    func firstPongAlone() {
        var policy = AwayQualityPolicy()
        policy.setLink(.wifi)
        let changed = policy.noteRoundTrip(0.300)
        #expect(!changed)
        #expect(!policy.isAway)
        #expect(policy.adjust(request, hevcAvailable: false).fps == 30)
    }

    @Test("A round trip still slow after a few samples is away")
    func sustained() {
        var policy = AwayQualityPolicy()
        policy.setLink(.wifi)
        var changed = false
        for _ in 0..<AwayQualityPolicy.minimumRoundTripSamples {
            changed = policy.noteRoundTrip(0.300) || changed
        }
        #expect(changed)
        #expect(policy.isAway)
        #expect(policy.adjust(request, hevcAvailable: false).fps == AwayQualityPolicy.awayFPS)
    }

    @Test("Leaving loopback for a slow link reports the change")
    func loopbackToTunnel() {
        var policy = AwayQualityPolicy()
        policy.setLink(.loopback)
        let r3 = policy.setLink(.tunnel)
        #expect(r3)
        #expect(policy.isAway)
        let r4 = policy.setLink(.loopback)
        #expect(r4)
        #expect(!policy.isAway)
    }
}

// MARK: - Live-sync read-back (perf P2: round trip over budget)

@Suite("Live-sync read pacing on the Mac (build 38)")
struct B38TextSyncReadPacingTests {
    @Test("Nothing posted since the field settled: one read is enough")
    func settled() {
        #expect(!TextSyncReadPacing.needsStableRead(postSerial: 7, settledSerial: 7, sinceLastPost: .milliseconds(5)))
    }

    @Test("Nothing ever posted: one read")
    func neverPosted() {
        #expect(!TextSyncReadPacing.needsStableRead(postSerial: 0, settledSerial: nil, sinceLastPost: nil))
    }

    @Test("Keys posted just now: read until stable")
    func justPosted() {
        #expect(TextSyncReadPacing.needsStableRead(postSerial: 8, settledSerial: 7, sinceLastPost: .milliseconds(5)))
        #expect(TextSyncReadPacing.needsStableRead(postSerial: 1, settledSerial: nil, sinceLastPost: .milliseconds(50)))
    }

    @Test("Keys posted long ago have landed: one read")
    func postedLongAgo() {
        #expect(!TextSyncReadPacing.needsStableRead(postSerial: 8, settledSerial: 7, sinceLastPost: .milliseconds(400)))
    }

    @Test("Landed reads start quickly and wait as long in all as before")
    func landedSchedule() {
        let delays = TextSyncReadPacing.landedDelays
        #expect(delays.first! <= .milliseconds(5))
        #expect(delays.prefix(4).reduce(Duration.zero, +) < .milliseconds(30))
        #expect(delays.reduce(Duration.zero, +) >= TextSyncReadPacing.landedBudget)
        #expect(delays.allSatisfy { $0 <= TextSyncReadPacing.stableInterval })
        #expect(TextSyncReadPacing.landedReads == delays.count + 1)
        #expect(TextSyncReadPacing.landedDelay(after: 0) == delays[0])
        #expect(TextSyncReadPacing.landedDelay(after: delays.count) == nil)
    }
}

// MARK: - test29 on the iPhone: the Live watch through a gap

@Suite("Live text watch gate (build 38, test29)")
struct B38LiveTextWatchGateTests {
    @Test("Wanted: the Mac is told at once")
    func wanted() {
        var gate = LiveTextWatchGate()
        let r5 = gate.set(true, now: 0)
        #expect(r5 == [.watch(true)])
        let r6 = gate.set(true, now: 1)
        #expect(r6 == [])
        #expect(gate.watching)
    }

    @Test("Not wanted takes effect only after the delay: reset, then off")
    func release() {
        var gate = LiveTextWatchGate()
        _ = gate.set(true, now: 0)
        let r7 = gate.set(false, now: 1)
        #expect(r7 == [])
        #expect(gate.watching)
        let r8 = gate.tick(now: 1 + LiveTextWatchGate.releaseDelay / 2)
        #expect(r8 == [])
        let r9 = gate.tick(now: 1 + LiveTextWatchGate.releaseDelay)
        #expect(r9 == [.reset, .watch(false)])
        #expect(!gate.watching)
        #expect(gate.releaseAt == nil)
    }

    @Test("Back within the gap: the watch and the field's state stay; nothing is sent")
    func blip() {
        var gate = LiveTextWatchGate()
        _ = gate.set(true, now: 0)
        _ = gate.set(false, now: 1)
        let r10 = gate.set(true, now: 1.1)
        #expect(r10 == [])
        #expect(gate.releaseAt == nil)
        let r11 = gate.tick(now: 5)
        #expect(r11 == [])
        #expect(gate.watching)
    }

    @Test("A second 'not wanted' doesn't push the release back")
    func repeatedOff() {
        var gate = LiveTextWatchGate()
        _ = gate.set(true, now: 0)
        _ = gate.set(false, now: 1)
        _ = gate.set(false, now: 1.3)
        #expect(gate.releaseAt == 1 + LiveTextWatchGate.releaseDelay)
    }

    @Test("Not wanted while not watching does nothing")
    func idleOff() {
        var gate = LiveTextWatchGate()
        let r12 = gate.set(false, now: 0)
        #expect(r12 == [])
        #expect(gate.releaseAt == nil)
        let r13 = gate.tick(now: 10)
        #expect(r13 == [])
    }

    @Test("The session ending clears a pending release")
    func sessionEnded() {
        var gate = LiveTextWatchGate()
        _ = gate.set(true, now: 0)
        _ = gate.set(false, now: 1)
        gate.sessionEnded()
        #expect(!gate.watching)
        let r14 = gate.tick(now: 10)
        #expect(r14 == [])
    }
}

// MARK: - Bug B on the iPad: the tap at the field's start

@Suite("Synced Live tap placement (build 38, bug B on the iPad)")
struct B38TextSyncTapPlacementTests {
    @Test("The tap didn't move the caret: it goes where the tap was (test30, test66)")
    func unmoved() {
        let old = PixelHandCore.TextRange.caret(35)
        #expect(TextSyncTapPlacement.correction(before: old, after: old, tapped: 0, tappedLine: 0, caretLine: 1) == 0)
    }

    @Test("A tap at the caret itself changes nothing")
    func atTheCaret() {
        let caret = PixelHandCore.TextRange.caret(12)
        #expect(TextSyncTapPlacement.correction(before: caret, after: caret, tapped: 12, tappedLine: 0, caretLine: 0) == nil)
    }

    @Test("UIKit moved the caret on the tapped line (a word end): it stands (the iPhone path)")
    func movedOnTheLine() {
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: .caret(5), tapped: 3, tappedLine: 0, caretLine: 0) == nil)
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: .caret(0), tapped: 0, tappedLine: 0, caretLine: 0) == nil)
    }

    @Test("UIKit put the caret on another line than the one tapped: it goes where the tap was")
    func wrongLine() {
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: .caret(23), tapped: 0, tappedLine: 0, caretLine: 1) == 0)
    }

    @Test("A selection (a double tap, the handles) is left alone")
    func selection() {
        let selected = PixelHandCore.TextRange(start: 0, length: 5)
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: selected, tapped: 2, tappedLine: 0, caretLine: 0) == nil)
        #expect(TextSyncTapPlacement.correction(before: selected, after: selected, tapped: 40, tappedLine: 2, caretLine: 0) == nil)
    }

    @Test("Unknown caret line: only an unmoved caret is corrected")
    func unknownLine() {
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: .caret(23), tapped: 0, tappedLine: 0, caretLine: nil) == nil)
        #expect(TextSyncTapPlacement.correction(before: .caret(35), after: .caret(35), tapped: 0, tappedLine: 0, caretLine: nil) == 0)
    }

    @Test("Lines from content y: the top inset is line 0")
    func lines() {
        #expect(TextSyncTapPlacement.line(atContentY: 14, insetTop: 10, lineHeight: 20) == 0)
        #expect(TextSyncTapPlacement.line(atContentY: 2, insetTop: 10, lineHeight: 20) == 0)
        #expect(TextSyncTapPlacement.line(atContentY: 31, insetTop: 10, lineHeight: 20) == 1)
        #expect(TextSyncTapPlacement.line(atContentY: 14, insetTop: 10, lineHeight: 0) == 0)
        #expect(TextSyncTapPlacement.line(atContentY: .nan, insetTop: 10, lineHeight: 20) == 0)
    }
}
