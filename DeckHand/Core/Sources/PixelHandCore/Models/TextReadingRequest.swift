//
//  TextReadingRequest.swift
//  PixelHandCore
//
//  Live text sync, Phase 2 (protocol 18, `RD-live-sync-and-caret.md` §1.3,
//  `DECISIONS.md` 2026-11-27): web and Electron text is off by default and
//  allowed per app. A remote asks with `system.allowTextReading(app:)`
//  (the app's bundle ID, from `TextReadability.webOff`); the Mac shows a
//  one-time confirmation with the app's icon, remembers the answer, and
//  says what happened in `system.textReadingAnswer(answer:)`. Once allowed,
//  the next `textState` simply reads `.yes`.
//

import Foundation

/// Why the Mac turned an `allowTextReading` down without asking anyone.
public enum TextReadingRefusal: String, Codable, Sendable, Hashable, CaseIterable {
    /// The app named isn't the one whose web text the Mac reports as off
    /// right now (only the app in front can be asked about).
    case notInFront
    /// The app can't share its text at all (Chromium browsers, terminals,
    /// auth prompts, System Settings), or the name isn't a bundle ID.
    case unsupported
    /// The Mac is locked or another user is on its screen.
    case locked
    /// The Mac is already asking about another app.
    case busy
    /// Nobody answered the Mac's confirmation in time (not remembered).
    case timedOut
}

/// What became of an `allowTextReading`.
public enum TextReadingOutcome: Codable, Sendable, Hashable {
    /// The Mac shows its confirmation now; the decision follows.
    case asking
    /// Allowed (now, or remembered from before).
    case allowed
    /// Don't Allow (now, or remembered from before).
    case denied
    case refused(reason: TextReadingRefusal)

    /// The flow is over (anything but `asking`).
    public var isFinal: Bool { self != .asking }
}

/// `system.textReadingAnswer` (Mac → remote).
public struct TextReadingAnswer: Codable, Sendable, Hashable {
    /// The bundle ID the remote asked about.
    public var app: String
    public var outcome: TextReadingOutcome

    public init(app: String, outcome: TextReadingOutcome) {
        self.app = app
        self.outcome = outcome
    }
}
