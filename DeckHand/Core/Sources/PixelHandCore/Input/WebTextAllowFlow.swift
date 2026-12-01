//
//  WebTextAllowFlow.swift
//  PixelHandCore
//
//  Live text sync, Phase 2 (protocol 18): the iPad's side of "Allow" for
//  web text (`RD-live-sync-and-caret.md` §1.3). When the Mac says
//  `webOff(app, bundleID, denied: false)`, the status explains "Web text
//  is off for Claude" and offers **Allow**. A tap sends
//  `system.allowTextReading(app:)`; the Mac shows its confirmation and
//  answers (`textReadingAnswer`). This holds where that stands and the
//  words to show, so it's tested here.
//

import Foundation

public struct WebTextAllowFlow: Sendable, Hashable {
    public enum Phase: Sendable, Hashable {
        case idle
        /// Sent; no answer yet.
        case sending(app: String, at: Double)
        /// The Mac shows its confirmation.
        case asking(app: String, at: Double)
        /// The last answer, shown until the Mac's field changes or a while
        /// passes.
        case answered(app: String, outcome: TextReadingOutcome, at: Double)
        /// No answer in time.
        case noAnswer(app: String, at: Double)
    }

    /// How long a sent request waits for the Mac's first answer.
    public static let sendTimeout = 8.0
    /// How long the Mac's confirmation may take before the iPad stops
    /// waiting (the Mac's own is `WebTextPolicy.promptTimeout`).
    public static let askTimeout = WebTextPolicy.promptTimeout + 10
    /// How long an answer stays on screen.
    public static let answerShown = 6.0

    public private(set) var phase: Phase = .idle

    public init() {}

    /// What the status shows for the Mac's `readability` now.
    public struct Offer: Sendable, Hashable {
        /// "Web text is off for Claude".
        public var line: String
        /// The button's title, when there is one ("Allow").
        public var button: String?
        /// A second line: waiting, the answer, or how to change a
        /// remembered Don't Allow.
        public var detail: String?
        /// The bundle ID a tap asks about.
        public var bundleID: String?
        /// Waiting on the Mac.
        public var isWaiting: Bool
    }

    /// The offer for `readability`, or `nil` when it isn't `webOff`.
    public func offer(for readability: TextReadability?, now: Double) -> Offer? {
        guard case let .webOff(app, bundleID, denied) = readability else { return nil }
        let line = readability?.reasonLine ?? "Web text is off for \(app)"
        if denied {
            return Offer(line: line, button: nil,
                         detail: "Not allowed on your Mac. To change it, open Pixel Hand on the Mac: Settings › Privacy.",
                         bundleID: nil, isWaiting: false)
        }
        guard let bundleID, !bundleID.isEmpty else {
            return Offer(line: line, button: nil, detail: nil, bundleID: nil, isWaiting: false)
        }
        switch current(now: now) {
        case let .sending(asked, _) where asked == bundleID,
             let .asking(asked, _) where asked == bundleID:
            return Offer(line: line, button: nil, detail: "Check your Mac to allow \(app).", bundleID: bundleID, isWaiting: true)
        case let .answered(asked, outcome, _) where asked == bundleID:
            return Offer(line: line, button: Self.retries(outcome) ? "Allow" : nil, detail: Self.detail(outcome, app: app), bundleID: bundleID, isWaiting: false)
        case let .noAnswer(asked, _) where asked == bundleID:
            return Offer(line: line, button: "Allow", detail: "Your Mac didn't answer. Try again.", bundleID: bundleID, isWaiting: false)
        default:
            return Offer(line: line, button: "Allow", detail: "Allow shows \(app)'s text here. Your Mac asks you first.", bundleID: bundleID, isWaiting: false)
        }
    }

    /// The person tapped Allow: whether to send `allowTextReading` (not
    /// while the same request waits).
    public mutating func request(_ bundleID: String, now: Double) -> Bool {
        switch current(now: now) {
        case let .sending(app, _) where app == bundleID: return false
        case let .asking(app, _) where app == bundleID: return false
        default:
            phase = .sending(app: bundleID, at: now)
            return true
        }
    }

    /// The Mac's `textReadingAnswer`.
    public mutating func receive(_ answer: TextReadingAnswer, now: Double) {
        switch answer.outcome {
        case .asking:
            phase = .asking(app: answer.app, at: now)
        default:
            phase = .answered(app: answer.app, outcome: answer.outcome, at: now)
        }
    }

    /// Time passed: waits run out, answers fade.
    public mutating func tick(now: Double) {
        phase = current(now: now)
    }

    /// When `tick` next has something to do.
    public func nextDeadline() -> Double? {
        switch phase {
        case .idle: nil
        case let .sending(_, at): at + Self.sendTimeout
        case let .asking(_, at): at + Self.askTimeout
        case let .answered(_, _, at), let .noAnswer(_, at): at + Self.answerShown
        }
    }

    /// Watching stopped or the session ended.
    public mutating func reset() {
        phase = .idle
    }

    private func current(now: Double) -> Phase {
        switch phase {
        case .idle:
            return .idle
        case let .sending(app, at):
            return now - at >= Self.sendTimeout ? .noAnswer(app: app, at: now) : phase
        case let .asking(app, at):
            return now - at >= Self.askTimeout ? .noAnswer(app: app, at: now) : phase
        case let .answered(_, _, at), let .noAnswer(_, at):
            return now - at >= Self.answerShown ? .idle : phase
        }
    }

    static func retries(_ outcome: TextReadingOutcome) -> Bool {
        switch outcome {
        case .refused(.locked), .refused(.busy), .refused(.timedOut), .refused(.notInFront): true
        case .asking, .allowed, .denied, .refused(.unsupported): false
        }
    }

    static func detail(_ outcome: TextReadingOutcome, app: String) -> String {
        switch outcome {
        case .asking: "Check your Mac to allow \(app)."
        case .allowed: "Allowed. \(app)'s text shows in a moment."
        case .denied: "Not allowed on your Mac. To change it, open Pixel Hand on the Mac: Settings › Privacy."
        case .refused(.notInFront): "\(app) isn't in front on your Mac any more."
        case .refused(.unsupported): "\(app) can't share its text."
        case .refused(.locked): "Unlock your Mac first."
        case .refused(.busy): "Your Mac is already asking about another app."
        case .refused(.timedOut): "Nobody answered on your Mac. Try again."
        }
    }
}
