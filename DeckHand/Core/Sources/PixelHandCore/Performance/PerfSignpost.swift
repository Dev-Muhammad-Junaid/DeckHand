//
//  PerfSignpost.swift
//  PixelHandCore – Performance
//
//  The names of the `os_signpost` intervals and events both apps emit for
//  the performance pass (`Integration/BRIEF-performance.md`). The apps
//  emit them through `PixelHandPerf` (Shared), in the private
//  `PixelHandPerf` subsystem, and Instruments shows them under Points of
//  Interest and os_signpost.
//
//  Privacy: a signpost carries its name and, at most, a number (a byte
//  count, a frame number, a result count). Never text the person typed, a
//  field's contents, an app's name or a window title. Names here are
//  static strings, so nothing else can reach them.
//

import Foundation

/// One signpost: an interval (begin and end) or a single event.
public enum PerfSignpost: String, Sendable, Hashable, CaseIterable, Codable {
    // Input, iPad side.
    /// A key, chord or typed text, from the tap to the bytes handed to Loom.
    case inputSend
    /// A coalesced pointer delta handed to Loom (event).
    case pointerFlush
    /// A coalesced scroll delta handed to Loom (event).
    case scrollFlush

    // Input, Mac side.
    /// A key, chord or typed text, from the decoded message to the CGEvent posted.
    case macKeyPost
    /// A pointer delta, from the decoded message to the CGEvent posted.
    case macPointerPost
    /// One message, from the bytes received to the handler done (Mac).
    case macMessage

    // Live text sync.
    /// iPad: an edit sent until the Mac's echo (`textEditResult`) arrives.
    case liveSyncRoundTrip
    /// Mac: an edit received until it is applied (typed and read back).
    case macLiveSyncApply
    /// Mac: one Accessibility read of the focused field.
    case macLiveSyncRead

    // Mirror.
    /// Mac: a captured frame (event).
    case macMirrorCapture
    /// Mac: a captured frame's display time to its arrival in the sample
    /// handler, in microseconds (event with a value; build 39). With
    /// `mirror.encode` it tells capture from encode.
    case macMirrorCaptureLatency
    /// Mac: a captured frame dropped, the reason as the value
    /// (`MirrorFrameDrop`; event, build 39).
    case macMirrorDrop
    /// Mac: a frame handed to the encoder until its bytes come back.
    case macMirrorEncode
    /// Mac: one frame's bytes handed to Loom until sent.
    case macMirrorSend
    /// iPad: one frame decoded.
    case mirrorDecode
    /// iPad: a decoded frame handed to the display layer (event).
    case mirrorDisplay

    // Session.
    /// iPad: tapping a Mac until the session is up.
    case connect
    /// iPad: a dropped link until it is back.
    case reconnect
    /// Launch to the first interactive frame (both apps).
    case launchToInteractive

    // UI.
    /// iPad: the Deck page's keys planned for display.
    case deckRender
    /// iPad: the ⌘K palette's catalog and results for one query.
    case paletteSearch
    /// iPad: the app search's results for one query.
    case appSearch

    /// The subsystem every signpost is logged under.
    public static let subsystem = "PixelHandPerf"
    /// The category: Instruments shows these under Points of Interest.
    public static let category = "PointsOfInterest"

    /// Whether this is an interval (begin and end) rather than one event.
    public var isInterval: Bool {
        switch self {
        case .pointerFlush, .scrollFlush, .macMirrorCapture, .macMirrorCaptureLatency, .macMirrorDrop, .mirrorDisplay: false
        default: true
        }
    }

    /// Which app emits it.
    public var side: Side {
        switch self {
        case .macKeyPost, .macPointerPost, .macMessage, .macLiveSyncApply, .macLiveSyncRead,
             .macMirrorCapture, .macMirrorCaptureLatency, .macMirrorDrop, .macMirrorEncode, .macMirrorSend:
            .mac
        case .launchToInteractive:
            .both
        default:
            .remote
        }
    }

    public enum Side: String, Sendable, Hashable {
        case mac, remote, both
    }

    /// The name Instruments shows: a static string, as `OSSignposter`
    /// needs. Stable: Part B's trace templates filter on these.
    public var name: StaticString {
        switch self {
        case .inputSend: "input.send"
        case .pointerFlush: "pointer.flush"
        case .scrollFlush: "scroll.flush"
        case .macKeyPost: "input.key"
        case .macPointerPost: "pointer.post"
        case .macMessage: "message.handle"
        case .liveSyncRoundTrip: "liveSync.roundTrip"
        case .macLiveSyncApply: "liveSync.apply"
        case .macLiveSyncRead: "liveSync.read"
        case .macMirrorCapture: "mirror.capture"
        case .macMirrorCaptureLatency: "mirror.captureLatency"
        case .macMirrorDrop: "mirror.drop"
        case .macMirrorEncode: "mirror.encode"
        case .macMirrorSend: "mirror.send"
        case .mirrorDecode: "mirror.decode"
        case .mirrorDisplay: "mirror.display"
        case .connect: "connect"
        case .reconnect: "connect.reconnect"
        case .launchToInteractive: "launch.firstInteractive"
        case .deckRender: "deck.render"
        case .paletteSearch: "palette.search"
        case .appSearch: "apps.search"
        }
    }

    /// `name` as a `String`, for tests and STATUS.md.
    public var nameText: String { name.description }
}
