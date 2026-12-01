//
//  LoupePointerModel.swift
//  DeckHandiOS – Keyboard
//
//  Live sync phase 3 (`LANE-live-sync-loupe.md`): tap and drag in the Type
//  panel's loupe. The touch surface (`LoupeTouchSurface`) feeds every
//  touch here; Core's `LoupeTouchGesture` decides what it is:
//
//  - a **tap** → `input.pointAt(click)` at the mapped point (the Mac clicks
//    there and puts its pointer back), with a pixel ripple;
//  - **hold, then drag** → `down`, `move`s, `up`: the Mac selects; the
//    loupe holds its crop still meanwhile and draws the selection bands;
//  - a **pan** or a **pinch** → the loupe's own look-around
//    (`LoupeLook`), nothing reaches the Mac. The chosen crop gives way when
//    the caret leaves it or another field takes the focus.
//
//  Clicks and presses go only while `availability` says so (Pro, the
//  mirror, the Mac unlocked, not a secure field, the pointer not on
//  another device); a drag already under way finishes (its `up` always
//  goes, and the Mac refuses the rest itself). Requests go in order
//  through one serial queue. Kept free of UIKit and SwiftUI so the Linux
//  type check covers it.
//

import Foundation
import Observation

@MainActor
@Observable
final class LoupePointerModel {
    /// A ripple at a tapped point (loupe points), started at `start`
    /// (`systemUptime`).
    struct Ripple: Equatable {
        var point: LoupePoint
        var start: TimeInterval
    }

    enum Haptic { case armed, click }

    // MARK: What the view draws

    /// The crop the person chose by panning or pinching (`nil`: follow the
    /// Mac's field automatically).
    private(set) var chosen: LoupeRect?
    /// The crop held still while a finger is armed or dragging.
    private(set) var frozen: LoupeRect?
    private(set) var ripple: Ripple?
    /// The anchor of an armed hold or a drag, and the drag's finger.
    private(set) var anchor: LoupePoint?
    private(set) var dragPoint: LoupePoint?
    /// Whether taps and drags reach the Mac now.
    var availability: LoupePointerAvailability = .unavailable(.noField)
    /// QA (`-qa.fakeLoupeMirror`): what the last request was, e.g.
    /// "click 412,318 #3". Only kept while `recordsForQA`.
    private(set) var lastRequestSummary = "none"

    // MARK: Wiring

    /// Sends one request (in order). `nil`: nothing is sent.
    @ObservationIgnored var send: (@MainActor (PointAtRequest) async -> Void)?
    @ObservationIgnored var onHaptic: (@MainActor (Haptic) -> Void)?
    @ObservationIgnored var recordsForQA = false

    // MARK: State

    @ObservationIgnored private var gesture = LoupeTouchGesture()
    @ObservationIgnored private var gestureNumber: UInt32 = 0
    @ObservationIgnored private var snapshot: FocusedFieldSnapshot?
    @ObservationIgnored private var autoCrop: LoupeRect?
    /// Where the caret was when the person chose a crop (normalized).
    @ObservationIgnored private var caretWhenChosen: LoupeRect?
    @ObservationIgnored private var loupeWidth: Double = 0
    @ObservationIgnored private var loupeHeight: Double = 0
    @ObservationIgnored private let queue = SerialTaskQueue()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var rippleEnd: Task<Void, Never>?
    /// A drag under way: its number and the display it maps onto.
    @ObservationIgnored private var drag: (number: UInt32, snapshot: FocusedFieldSnapshot)?

    /// What the loupe shows: held still, chosen, or the automatic crop.
    var displayedCrop: LoupeRect? { frozen ?? chosen ?? autoCrop }

    /// The zoom the loupe shows at (loupe points per display point).
    var displayedZoom: Double? {
        guard let crop = displayedCrop, let snapshot else { return nil }
        return LoupeLook.zoom(of: crop, loupeWidth: loupeWidth, displayWidth: snapshot.displayWidth)
    }

    /// The selection bands to draw while dragging (loupe points).
    var highlightBands: [LoupeBand] {
        guard let anchor, let dragPoint else { return [] }
        let caretHeight = snapshot?.caret?.height ?? 0
        let line = caretHeight > 0 ? caretHeight * (displayedZoom ?? 0) : LoupeSelectionHighlight.fallbackLineHeight
        return LoupeSelectionHighlight.bands(from: anchor, to: dragPoint, width: loupeWidth, lineHeight: line)
    }

    // MARK: - Inputs from the view

    /// The Mac's field and the automatic crop changed (or the loupe's size).
    func update(snapshot next: FocusedFieldSnapshot?, autoCrop crop: LoupeRect?, loupeWidth w: Double, loupeHeight h: Double) {
        let fieldChanged = !LoupeLook.sameField(snapshot, next)
        if let chosen, let next {
            let caret = Self.caret(of: next)
            if LoupeLook.releases(chosen, caret: caret, caretWhenChosen: caretWhenChosen, fieldChanged: fieldChanged) { self.chosen = nil }
        } else if next == nil {
            chosen = nil
        }
        if w != loupeWidth || h != loupeHeight, chosen != nil {
            chosen = nil // a new loupe shape: start from the automatic crop
        }
        snapshot = next
        autoCrop = crop
        loupeWidth = w
        loupeHeight = h
    }

    /// The loupe closed or lost its picture: end any press, forget the look.
    func reset() {
        apply(gesture.cancelled(now: Self.now))
        chosen = nil
        frozen = nil
        anchor = nil
        dragPoint = nil
        ticker?.cancel()
        ticker = nil
    }

    func touchBegan(id: Int, at point: LoupePoint) {
        apply(gesture.began(id: id, at: point, now: Self.now))
        startTickerIfNeeded()
    }

    func touchMoved(id: Int, to point: LoupePoint) {
        apply(gesture.moved(id: id, to: point, now: Self.now))
        startTickerIfNeeded() // a drag that just began needs its keep-alive
    }

    func touchEnded(id: Int, at point: LoupePoint) {
        apply(gesture.ended(id: id, at: point, now: Self.now))
    }

    func touchesCancelled() {
        apply(gesture.cancelled(now: Self.now))
    }

    // MARK: - Outputs

    private func apply(_ outputs: [LoupeTouchGesture.Output]) {
        for output in outputs {
            switch output {
            case let .click(point):
                guard availability.isAvailable, let request = request(.click, at: point, clampToLoupe: false, number: nextNumber()) else { continue }
                showRipple(at: point)
                onHaptic?(.click)
                enqueue(request)

            case let .armed(point):
                guard availability.isAvailable, displayedCrop != nil else { continue }
                frozen = displayedCrop
                anchor = point
                onHaptic?(.armed)

            case let .dragBegan(point):
                guard availability.isAvailable, frozen != nil, let snapshot else {
                    anchor = nil
                    frozen = nil
                    continue
                }
                let number = nextNumber()
                drag = (number, snapshot)
                guard let request = request(.down, at: point, clampToLoupe: true, number: number) else {
                    drag = nil
                    continue
                }
                dragPoint = point
                enqueue(request)

            case let .dragMoved(point):
                guard let drag else { continue }
                dragPoint = point
                if let request = request(.move, at: point, clampToLoupe: true, number: drag.number, snapshot: drag.snapshot) {
                    enqueue(request)
                }

            case let .dragEnded(point):
                if let drag, let request = request(.up, at: point, clampToLoupe: true, number: drag.number, snapshot: drag.snapshot) {
                    enqueue(request)
                }
                endDrag()

            case .dragCancelled:
                if let drag {
                    // The point is ignored for a cancel; the Mac releases where it is.
                    enqueue(PointAtRequest(phase: .cancel, gesture: drag.number, displayID: drag.snapshot.displayID,
                                           displayWidth: drag.snapshot.displayWidth, displayHeight: drag.snapshot.displayHeight,
                                           x: 0, y: 0, restorePointer: true))
                }
                endDrag()

            case .disarmed:
                endDrag()

            case let .panned(dx, dy):
                guard let crop = displayedCrop, frozen == nil else { continue }
                if chosen == nil { caretWhenChosen = snapshot.flatMap(Self.caret(of:)) }
                chosen = LoupeLook.panned(crop, dx: dx, dy: dy, loupeWidth: loupeWidth, loupeHeight: loupeHeight)

            case let .zoomed(scale, anchor, dx, dy):
                guard let crop = displayedCrop, frozen == nil, let snapshot else { continue }
                if chosen == nil { caretWhenChosen = Self.caret(of: snapshot) }
                chosen = LoupeLook.zoomed(crop, scale: scale, anchor: anchor, dx: dx, dy: dy,
                                          loupeWidth: loupeWidth, loupeHeight: loupeHeight,
                                          displayWidth: snapshot.displayWidth, displayHeight: snapshot.displayHeight)
            }
        }
        if gesture.phase == .idle || gesture.phase == .passive || gesture.phase == .pinching {
            if drag == nil { frozen = nil; anchor = nil; dragPoint = nil }
        }
    }

    private func endDrag() {
        drag = nil
        frozen = nil
        anchor = nil
        dragPoint = nil
    }

    private func nextNumber() -> UInt32 {
        gestureNumber &+= 1
        return gestureNumber
    }

    /// The request for a loupe point, mapped through the crop on screen
    /// (the frozen one during a drag).
    private func request(_ phase: PointAtRequest.Phase, at point: LoupePoint, clampToLoupe: Bool, number: UInt32, snapshot fixed: FocusedFieldSnapshot? = nil) -> PointAtRequest? {
        guard let s = fixed ?? snapshot, let crop = displayedCrop,
              let p = LoupePointerMapping.displayPoint(point, loupeWidth: loupeWidth, loupeHeight: loupeHeight, crop: crop,
                                                       displayWidth: s.displayWidth, displayHeight: s.displayHeight,
                                                       clampToLoupe: clampToLoupe) else { return nil }
        return PointAtRequest(phase: phase, gesture: number, displayID: s.displayID,
                              displayWidth: s.displayWidth, displayHeight: s.displayHeight,
                              x: p.x, y: p.y, restorePointer: true)
    }

    private func enqueue(_ request: PointAtRequest) {
        if recordsForQA {
            lastRequestSummary = "\(request.phase.rawValue) \(Int(request.x.rounded())),\(Int(request.y.rounded())) #\(request.gesture)"
        }
        guard let send else { return }
        queue.enqueue { await send(request) }
    }

    private func showRipple(at point: LoupePoint) {
        let start = Self.now
        ripple = Ripple(point: point, start: start)
        rippleEnd?.cancel()
        rippleEnd = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(LoupeRipple.duration))
            guard !Task.isCancelled, let self, self.ripple?.start == start else { return }
            self.ripple = nil
        }
    }

    /// Arms a held finger, flushes throttled moves and keeps a still drag
    /// alive, every 30 ms while the gesture needs it.
    private func startTickerIfNeeded() {
        guard ticker == nil, gesture.needsTicks else { return }
        ticker = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                guard let self else { return }
                guard self.gesture.needsTicks else {
                    self.ticker = nil
                    return
                }
                self.apply(self.gesture.tick(now: Self.now))
            }
        }
    }

    private static func caret(of s: FocusedFieldSnapshot) -> LoupeRect? {
        s.caret.flatMap { FocusLoupe.normalized($0, displayWidth: s.displayWidth, displayHeight: s.displayHeight) }
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
