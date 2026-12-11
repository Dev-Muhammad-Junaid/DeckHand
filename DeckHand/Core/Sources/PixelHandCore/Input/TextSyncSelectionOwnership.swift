//
//  TextSyncSelectionOwnership.swift
//  PixelHandCore
//
//  Build 39, bug B (fourth attempt): who owns the synced Live field's
//  caret after the person places it here (a tap, the space-bar trackpad,
//  the selection handles).
//
//  Before build 39 the reconciler ignored the Mac's states that still
//  showed the old caret for a fixed 0.5 s (`selectGrace`). After that,
//  any Mac state with the same text and the old caret put the field's
//  caret back on the Mac's: a tap, a pause of a second (the walks wait
//  one), and what was typed next went in at the Mac's old caret. A Mac
//  that drops the `textSelect` (its field token changed, transient UI in
//  front) or answers it late makes exactly that state.
//
//  The rule: **a caret placed here wins until the Mac acknowledges it.**
//
//  - The Mac shows the placed selection: acknowledged; the Mac's states
//    apply as usual again.
//  - The Mac still shows the caret it had before the placement (a late
//    echo, or a `textSelect` it dropped): the local caret stands, however
//    long it takes. Nothing is lost by waiting: an edit carries its own
//    position (`TextEditRequest.range`), and raw keys send the field's
//    caret first.
//  - The Mac shows a third selection: within `settleGrace` that's the Mac
//    on its way there (arrow-key placement passes through other carets),
//    and it is ignored; after it, the caret moved on the Mac (a click
//    there), and the Mac wins.
//  - The Mac's text changed, an edit went out, or the field was reset:
//    the ownership ends (the change decides where the caret is).
//
//  Offsets are absolute UTF-16 units in the Mac's field, as on the wire.
//

import Foundation

public struct TextSyncSelectionOwnership: Sendable, Hashable {
    /// How long the Mac may show a selection other than the placed one or
    /// its own earlier one, while it moves its caret there.
    public static let settleGrace = 0.5

    /// What to do with a Mac state's selection while a placement is owned.
    public enum Decision: Equatable, Sendable {
        /// Nothing is owned here: the Mac's selection applies.
        case notOwned
        /// The Mac shows the placed selection: ownership ends, nothing to
        /// show (the field already has it).
        case acknowledged
        /// A stale or in-between selection: the field keeps its own.
        case keepLocal
        /// The caret moved on the Mac after the placement: it shows.
        case macMoved
    }

    /// The placement waiting for the Mac, if any.
    public private(set) var owned: Owned?

    public struct Owned: Sendable, Hashable {
        /// The selection placed here (absolute).
        public var range: TextRange
        /// The Mac's selection when it was placed (absolute).
        public var macBefore: TextRange
        /// The Mac's revision the `textSelect` was based on.
        public var baseRevision: UInt32
        public var at: Double
    }

    public init() {}

    /// Whether a placement waits for the Mac.
    public var isOwned: Bool { owned != nil }

    /// A selection placed here went out as a `textSelect`.
    public mutating func placed(_ range: TextRange, macSelection: TextRange, baseRevision: UInt32, now: Double) {
        // A second placement before the first was acknowledged keeps the
        // Mac's caret from before the first: that is still the stale one.
        let before = owned?.macBefore ?? macSelection
        owned = Owned(range: range, macBefore: before, baseRevision: baseRevision, at: now)
    }

    /// The same selection is already owned (don't send it again).
    public func owns(_ range: TextRange) -> Bool { owned?.range == range }

    /// A Mac state with the field's text unchanged showed `selection`.
    public mutating func macState(selection: TextRange, now: Double) -> Decision {
        guard let current = owned else { return .notOwned }
        if selection == current.range {
            owned = nil
            return .acknowledged
        }
        if selection == current.macBefore { return .keepLocal }
        if now - current.at < Self.settleGrace { return .keepLocal }
        owned = nil
        return .macMoved
    }

    /// The text changed (here or on the Mac), an edit or keys went out, or
    /// the field was reset: the placement no longer decides the caret.
    public mutating func release() {
        owned = nil
    }
}
