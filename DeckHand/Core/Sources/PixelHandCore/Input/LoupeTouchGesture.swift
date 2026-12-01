//
//  LoupeTouchGesture.swift
//  PixelHandCore
//
//  The touch rules for the Type panel's loupe (live sync phase 3,
//  `LANE-live-sync-loupe.md`). One recognizer decides every touch, so a
//  tap, a hold-then-drag, the loupe's own pan and its pinch never fight:
//
//  - **Tap** — one finger, lifted before it travels `tapSlop` (whatever
//    the duration): the Mac clicks there (with a ripple). Taps in a row
//    become double and triple clicks on the Mac (it counts them).
//  - **Pan** — one finger that travels past `tapSlop` *before*
//    `holdDelay`: the loupe's picture follows the finger (a look around;
//    nothing reaches the Mac).
//  - **Hold, then drag** — one finger still (within `tapSlop`) for
//    `holdDelay`: the drag arms (a haptic; the anchor lights). Moving past
//    `dragStart` presses the Mac's button at the anchor and drags: a text
//    selection. Lifting releases it. Armed and lifted without moving: a
//    click, as a tap.
//  - **Pinch** — a second finger before the drag starts zooms the loupe
//    (pan by the midpoint). A second finger during a drag ends the drag
//    where it is; nothing more happens until every finger lifts.
//  - **Cancel** (a system gesture, the panel closing): an armed press does
//    nothing; a drag is released where it is.
//
//  Moves are sent at most every `moveInterval` (the last point always goes
//  with the release), and a still finger re-sends its point every
//  `keepAliveInterval` so the Mac's `DragPolicy.hostReleaseAfter` never
//  releases a drag someone still holds. Distances are loupe points; times
//  seconds on any monotonic clock (`systemUptime` on iOS). Call `tick` at
//  least every 50 ms while `needsTicks`.
//

import Foundation

public struct LoupeGestureConfiguration: Sendable, Hashable {
    /// A still finger held this long arms the drag. Longer than a tap,
    /// shorter than the system's long press (0.5 s), the same order as the
    /// trackpad's 0.4 s (`DragPolicy.holdDelay`).
    public var holdDelay: TimeInterval
    /// Travel (from where the finger landed) that still counts as still: a
    /// tap, or a hold. Past it before `holdDelay`, the touch pans.
    public var tapSlop: Double
    /// Travel from the anchor, once armed, that starts the drag.
    public var dragStart: Double
    /// The fastest the drag's points go to the Mac.
    public var moveInterval: TimeInterval
    /// A held drag re-sends its point this often when the finger is still.
    public var keepAliveInterval: TimeInterval

    public init(holdDelay: TimeInterval = 0.35, tapSlop: Double = 8, dragStart: Double = 2, moveInterval: TimeInterval = 1.0 / 60.0, keepAliveInterval: TimeInterval = DragPolicy.keepDownInterval) {
        self.holdDelay = holdDelay
        self.tapSlop = tapSlop
        self.dragStart = dragStart
        self.moveInterval = moveInterval
        self.keepAliveInterval = keepAliveInterval
    }

    public static let standard = LoupeGestureConfiguration()
}

public struct LoupeTouchGesture: Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        /// One finger down, still so far.
        case pressing(id: Int, start: LoupePoint, downAt: TimeInterval)
        /// Held still past `holdDelay`: moving starts a drag.
        case armed(id: Int, anchor: LoupePoint)
        /// The Mac's button is down; the finger drags.
        case dragging(id: Int, anchor: LoupePoint)
        /// One finger looks around the loupe.
        case panning(id: Int)
        /// Two fingers zoom (and pan) the loupe.
        case pinching
        /// Nothing more until every finger lifts.
        case passive
    }

    public enum Output: Equatable, Sendable {
        /// A tap: click at the point (draw the ripple there).
        case click(LoupePoint)
        /// The hold passed: haptic, light the anchor.
        case armed(LoupePoint)
        /// Press the button at the anchor (`pointAt` `down`).
        case dragBegan(LoupePoint)
        /// Drag to the point (`pointAt` `move`), also the keep-alive.
        case dragMoved(LoupePoint)
        /// Release at the point (`pointAt` `up`).
        case dragEnded(LoupePoint)
        /// Release where it is (`pointAt` `cancel`).
        case dragCancelled
        /// Move the loupe's picture by this many loupe points (the content
        /// follows the finger).
        case panned(dx: Double, dy: Double)
        /// Zoom the loupe by `scale` (relative to the last step) around
        /// `anchor`, after panning by the midpoint's travel.
        case zoomed(scale: Double, anchor: LoupePoint, dx: Double, dy: Double)
        /// An armed hold came to nothing (a second finger, a cancel).
        case disarmed
    }

    public let configuration: LoupeGestureConfiguration
    public private(set) var phase: Phase = .idle
    private var touches: [Int: LoupePoint] = [:]
    /// The drag's last point, when it was last sent, and one not sent yet.
    private var dragLast: LoupePoint?
    private var dragSentAt: TimeInterval = 0
    private var dragPending = false
    /// The pinch's last gap and midpoint.
    private var pinchGap: Double = 0
    private var pinchMid = LoupePoint(x: 0, y: 0)

    public init(configuration: LoupeGestureConfiguration = .standard) {
        self.configuration = configuration
    }

    /// The loupe holds its crop still (no caret following) while a finger
    /// is armed or dragging: the text under the finger must not slide.
    public var freezesCrop: Bool {
        switch phase {
        case .armed, .dragging: return true
        default: return false
        }
    }

    /// `tick` must be called (≤ 50 ms apart) while this is true.
    public var needsTicks: Bool {
        switch phase {
        case .pressing, .dragging: return true
        default: return false
        }
    }

    /// The anchor of an armed hold or a drag, for drawing.
    public var anchor: LoupePoint? {
        switch phase {
        case let .armed(_, anchor), let .dragging(_, anchor): return anchor
        default: return nil
        }
    }

    /// The drag's current point, for drawing the highlight.
    public var dragPoint: LoupePoint? {
        if case .dragging = phase { return dragLast }
        return nil
    }

    // MARK: Events

    public mutating func began(id: Int, at point: LoupePoint, now: TimeInterval) -> [Output] {
        touches[id] = point
        switch phase {
        case .idle:
            phase = touches.count == 1 ? .pressing(id: id, start: point, downAt: now) : .passive
            return []
        case .pressing, .panning:
            return startPinch()
        case .armed:
            return [.disarmed] + startPinch()
        case .dragging:
            // Second finger mid-drag: release where it is.
            let out = endDrag(at: dragLast)
            phase = .passive
            return out
        case .pinching, .passive:
            return []
        }
    }

    public mutating func moved(id: Int, to point: LoupePoint, now: TimeInterval) -> [Output] {
        let previous = touches[id]
        guard previous != nil else { return [] }
        touches[id] = point
        switch phase {
        case let .pressing(pid, start, _) where pid == id:
            if start.distance(to: point) > configuration.tapSlop {
                phase = .panning(id: id)
                // The whole travel so far, so the picture lands under the finger.
                return [.panned(dx: point.x - start.x, dy: point.y - start.y)]
            }
            return []
        case let .armed(aid, anchor) where aid == id:
            guard anchor.distance(to: point) > configuration.dragStart else { return [] }
            phase = .dragging(id: id, anchor: anchor)
            dragLast = point
            dragSentAt = now
            dragPending = false
            return [.dragBegan(anchor), .dragMoved(point)]
        case let .dragging(did, _) where did == id:
            dragLast = point
            if now - dragSentAt >= configuration.moveInterval {
                dragSentAt = now
                dragPending = false
                return [.dragMoved(point)]
            }
            dragPending = true
            return []
        case let .panning(pid) where pid == id:
            guard let previous else { return [] }
            return [.panned(dx: point.x - previous.x, dy: point.y - previous.y)]
        case .pinching:
            return pinchStep()
        default:
            return []
        }
    }

    public mutating func ended(id: Int, at point: LoupePoint, now: TimeInterval) -> [Output] {
        guard touches[id] != nil else { return [] }
        touches[id] = point
        var out: [Output] = []
        switch phase {
        case let .pressing(pid, start, _) where pid == id:
            out = start.distance(to: point) <= configuration.tapSlop ? [.click(start)] : []
            phase = .idle
        case let .armed(aid, anchor) where aid == id:
            out = [.click(anchor)]
            phase = .idle
        case let .dragging(did, _) where did == id:
            out = endDrag(at: point)
            phase = .idle
        case let .panning(pid) where pid == id:
            phase = .idle
        case .pinching:
            phase = .passive
        default:
            break
        }
        touches[id] = nil
        if touches.isEmpty { phase = .idle } else if phase == .idle { phase = .passive }
        return out
    }

    /// Every touch was cancelled (a system gesture, the loupe went away).
    public mutating func cancelled(now: TimeInterval) -> [Output] {
        var out: [Output] = []
        switch phase {
        case .armed: out = [.disarmed]
        case .dragging:
            out = [.dragCancelled]
            dragLast = nil
            dragPending = false
        default: break
        }
        touches.removeAll()
        phase = .idle
        return out
    }

    /// Time passing: arms a held finger, flushes a throttled move, keeps a
    /// still drag alive.
    public mutating func tick(now: TimeInterval) -> [Output] {
        switch phase {
        case let .pressing(id, start, downAt):
            guard now - downAt >= configuration.holdDelay else { return [] }
            phase = .armed(id: id, anchor: start)
            return [.armed(start)]
        case .dragging:
            guard let last = dragLast else { return [] }
            if dragPending, now - dragSentAt >= configuration.moveInterval {
                dragSentAt = now
                dragPending = false
                return [.dragMoved(last)]
            }
            if now - dragSentAt >= configuration.keepAliveInterval {
                dragSentAt = now
                return [.dragMoved(last)]
            }
            return []
        default:
            return []
        }
    }

    // MARK: Helpers

    private mutating func endDrag(at point: LoupePoint?) -> [Output] {
        defer {
            dragLast = nil
            dragPending = false
        }
        guard let point = point ?? dragLast else { return [.dragCancelled] }
        return [.dragEnded(point)]
    }

    private mutating func startPinch() -> [Output] {
        guard touches.count == 2 else {
            phase = .passive
            return []
        }
        phase = .pinching
        let (gap, mid) = pinchGeometry()
        pinchGap = gap
        pinchMid = mid
        return []
    }

    private mutating func pinchStep() -> [Output] {
        guard touches.count == 2 else { return [] }
        let (gap, mid) = pinchGeometry()
        defer {
            pinchGap = gap
            pinchMid = mid
        }
        let scale = pinchGap > 1 && gap > 1 ? gap / pinchGap : 1
        let dx = mid.x - pinchMid.x, dy = mid.y - pinchMid.y
        guard abs(scale - 1) > 1e-6 || dx != 0 || dy != 0 else { return [] }
        return [.zoomed(scale: scale, anchor: mid, dx: dx, dy: dy)]
    }

    private func pinchGeometry() -> (gap: Double, mid: LoupePoint) {
        let points = touches.sorted { $0.key < $1.key }.map(\.value)
        guard points.count == 2 else { return (0, points.first ?? LoupePoint(x: 0, y: 0)) }
        let a = points[0], b = points[1]
        return (a.distance(to: b), LoupePoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
    }
}
