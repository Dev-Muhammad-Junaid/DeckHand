//
//  MirrorFrameHandoff.swift
//  PixelHandCore
//
//  Build 38 perf (part 2): the mirror delivered a median 20 fps (p90 30)
//  at a 30 fps request, and the Mac used 34–36 % CPU while mirroring.
//  Two limiters, both on the Mac and both fixed here:
//
//  1. **The JPEG path dropped every frame that arrived during a main-actor
//     hop.** Its encoder flag ("busy") was set before the encode and
//     cleared only once the main actor had handed the frame to the
//     remotes. ScreenCaptureKit calls the sample handler on one serial
//     queue and the encode runs inside it, so the flag could only ever be
//     set at a new frame's arrival because of that hop: a frame lost to
//     main-actor latency, not to encode time. At 30 fps a frame comes
//     every 33 ms; an encode of 11–22 ms plus a hop of a few ms under load
//     drops the next frame often, and every other frame is 15 fps. The
//     median of that mix is the 20 fps measured.
//
//     Now the encode's end frees the encoder, and the hop to the main
//     actor goes through `MirrorFrameHandoff`: one slot, the latest frame
//     wins. A frame still waiting for the main actor when the next is
//     encoded is replaced (and counted as dropped), so a slow main actor
//     costs frames there, never memory or latency, and never the capture.
//
//  2. **The simulator always asked for JPEG.** It asked for HEVC only
//     when `VTIsHardwareDecodeSupported(HEVC)`, which is false in the iOS
//     Simulator, though the simulator decodes HEVC through the Mac's own
//     VideoToolbox. JPEG costs the Mac a GPU read-back and a CPU encode
//     per frame (most of the 34–36 %); HEVC is the hardware encoder's.
//     `MirrorHEVCSupport` now counts the simulator as able to decode; the
//     remote's watchdog still falls back to JPEG if decoding fails.
//

import Foundation

/// One frame waiting to be handed to the remotes: latest wins.
///
/// Pure and not thread-safe; the Mac keeps it behind a lock, puts frames
/// from the capture's queue and takes them on the main actor.
public struct MirrorFrameHandoff<Frame> {
    private var waiting: Frame?
    /// A hand-off to the taker is scheduled and hasn't run yet.
    private var scheduled = false
    /// Frames replaced before they were taken, since the last `take`.
    private var replaced = 0

    public init() {}

    /// Puts `frame` in the slot. Returns whether the caller must schedule
    /// a take (none is scheduled yet); `false` means a scheduled take will
    /// find this frame, and any frame it replaced is counted as dropped.
    public mutating func put(_ frame: Frame) -> Bool {
        if waiting != nil { replaced += 1 }
        waiting = frame
        if scheduled { return false }
        scheduled = true
        return true
    }

    /// The frame to hand on (if any), and how many frames it replaced.
    /// The next `put` schedules a new take.
    public mutating func take() -> (frame: Frame?, dropped: Int) {
        let frame = waiting
        let dropped = replaced
        waiting = nil
        replaced = 0
        scheduled = false
        return (frame, dropped)
    }

    /// Whether a frame waits.
    public var isWaiting: Bool { waiting != nil }
}

/// Whether this remote can show the HEVC mirror (S5), so it asks for it.
public enum MirrorHEVCSupport {
    /// HEVC decodes in hardware on a device, and through the Mac's own
    /// VideoToolbox in the simulator (where the hardware check says no).
    public static func decodeAvailable(hardwareDecode: Bool, isSimulator: Bool) -> Bool {
        hardwareDecode || isSimulator
    }
}

/// Why the Mac dropped a captured frame, for the `mirror.drop` signpost's
/// value (Instruments shows it as a number).
public enum MirrorFrameDrop: Int, Sendable, CaseIterable {
    /// The HEVC encoder already had its maximum of frames in flight.
    case encoderFull = 1
    /// A JPEG frame still waiting for the main actor was replaced by a
    /// newer one (`MirrorFrameHandoff`).
    case handoffReplaced = 2
    /// A remote's previous frame was still on the wire.
    case remoteBusy = 3
}

/// The time from a captured frame's display time to its arrival in the
/// sample handler: ScreenCaptureKit's own latency, for the
/// `mirror.captureLatency` signpost (microseconds, never negative).
public enum MirrorCaptureLatency {
    public static func micros(presentationSeconds: Double, arrivalSeconds: Double) -> Int? {
        guard presentationSeconds.isFinite, arrivalSeconds.isFinite, presentationSeconds > 0 else { return nil }
        let micros = (arrivalSeconds - presentationSeconds) * 1_000_000
        guard micros >= 0, micros < 10_000_000 else { return nil }
        return Int(micros.rounded())
    }
}
