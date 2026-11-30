//
//  LoupePointer.swift
//  PixelHandCore
//
//  Live sync phase 3 (`RD-live-sync-and-caret.md`, "Tap or drag in the
//  loupe"; `LANE-live-sync-loupe.md`): a tap in the Type panel's loupe
//  clicks the Mac at the mapped point, and a hold-then-drag selects with a
//  real mouse drag. The pointer then goes back to where it was, so the
//  trackpad doesn't jump.
//
//  - `PointAtRequest`: the wire message (`input.pointAt`, protocol 18). A
//    point in one display's top-left points, the display's size as the
//    remote knew it, a phase (`click`, `down`, `move`, `up`, `cancel`) and
//    a gesture number tying a press to its moves.
//  - `LoupePointerMapping`: loupe point ↔ display point, through the
//    loupe's crop (`FocusLoupe`'s normalized rect). Pure scaling: the
//    mirror shows the whole display without letterbox, so a loupe point is
//    `crop.origin + point / loupeSize × crop.size` of the display.
//  - `LoupePointerPlacement`: the Mac's side. Display-local points →
//    global points (`CGDisplayBounds` origin, multi-display safe), clamped
//    inside the focused window (and that window's part on this display).
//    Refuses an unknown display, a display whose size changed since the
//    remote mapped it (resolution or scaled mode), and a missing window.
//  - `LoupePointerHost`: the Mac's state for one press: who holds the
//    button, where the pointer was (to restore it), click counting
//    (double/triple click from taps in a row), the keep-alive release, and
//    the guards (locked, secure, Universal Control in front).
//  - `LoupePointerAvailability`: the remote's guard, and the line the
//    loupe shows when it can't take taps.
//

import Foundation

// MARK: - Wire

/// `input.pointAt` (protocol 18): click or drag at a point on one of the
/// Mac's displays, then (optionally) put the pointer back where it was.
public struct PointAtRequest: Codable, Sendable, Hashable {
    public enum Phase: String, Codable, Sendable, Hashable, CaseIterable {
        /// Move there, press and release the left button, restore.
        case click
        /// Move there and press the left button (a drag starts).
        case down
        /// Drag to the point (also the keep-alive while the button is down).
        case move
        /// Release the button at the point, restore.
        case up
        /// Release the button where it is, restore (the touch was cancelled).
        case cancel
    }

    public var phase: Phase
    /// Ties `down`, `move` and `up` together; a `move` or `up` for another
    /// gesture than the held one is ignored.
    public var gesture: UInt32
    /// `CGDirectDisplayID` of the display the point is on (the focused
    /// field's display, `FocusedFieldSnapshot.displayID`).
    public var displayID: UInt32
    /// The display's size in points as the remote mapped it
    /// (`FocusedFieldSnapshot.displayWidth/Height`).
    public var displayWidth: Double
    public var displayHeight: Double
    /// The point, in that display's top-left points.
    public var x: Double
    public var y: Double
    /// Put the pointer back where it was when the gesture began
    /// (`CGWarpMouseCursorPosition`, no event) after `click`, `up` or
    /// `cancel`. The loupe always sets it.
    public var restorePointer: Bool

    public init(phase: Phase, gesture: UInt32, displayID: UInt32, displayWidth: Double, displayHeight: Double, x: Double, y: Double, restorePointer: Bool = true) {
        self.phase = phase
        self.gesture = gesture
        self.displayID = displayID
        self.displayWidth = displayWidth
        self.displayHeight = displayHeight
        self.x = x
        self.y = y
        self.restorePointer = restorePointer
    }

    /// Bounds for `RemoteInputValidation`: finite numbers, a positive
    /// display no larger than `maxDisplayPoints`, a point on it (a drag may
    /// run `maxOvershoot` past the edges; the Mac clamps it anyway).
    public static let maxDisplayPoints: Double = 32_768
    public static let maxOvershoot: Double = 64

    /// The request with its numbers checked, or `nil` when they can't be
    /// trusted.
    public func sanitized() -> PointAtRequest? {
        guard displayWidth.isFinite, displayHeight.isFinite,
              displayWidth >= 1, displayHeight >= 1,
              displayWidth <= Self.maxDisplayPoints, displayHeight <= Self.maxDisplayPoints,
              x.isFinite, y.isFinite,
              x >= -Self.maxOvershoot, y >= -Self.maxOvershoot,
              x <= displayWidth + Self.maxOvershoot, y <= displayHeight + Self.maxOvershoot
        else { return nil }
        return self
    }
}

// MARK: - Loupe ↔ display

/// A point in loupe points, top-left of the loupe.
public struct LoupePoint: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: LoupePoint) -> Double {
        let dx = other.x - x, dy = other.y - y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// A point in one display's top-left points.
public struct DisplayPoint: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum LoupePointerMapping {
    /// The display point under `point` in a loupe of `loupeWidth` ×
    /// `loupeHeight` showing `crop` (normalized display coordinates) of a
    /// display of `displayWidth` × `displayHeight` points.
    ///
    /// `clampToLoupe`: a drag whose finger leaves the loupe keeps going
    /// along its edge (`true`); a tap outside it maps to nothing (`false`,
    /// `nil`). `nil` too for sizes that aren't positive and finite.
    public static func displayPoint(
        _ point: LoupePoint,
        loupeWidth: Double,
        loupeHeight: Double,
        crop: LoupeRect,
        displayWidth: Double,
        displayHeight: Double,
        clampToLoupe: Bool = false
    ) -> DisplayPoint? {
        guard loupeWidth.isFinite, loupeHeight.isFinite, loupeWidth > 0, loupeHeight > 0,
              displayWidth.isFinite, displayHeight.isFinite, displayWidth > 0, displayHeight > 0,
              crop.width > 0, crop.height > 0, crop.width.isFinite, crop.height.isFinite,
              point.x.isFinite, point.y.isFinite else { return nil }
        var px = point.x, py = point.y
        if clampToLoupe {
            px = min(max(0, px), loupeWidth)
            py = min(max(0, py), loupeHeight)
        } else if px < 0 || py < 0 || px > loupeWidth || py > loupeHeight {
            return nil
        }
        let nx = crop.x + px / loupeWidth * crop.width
        let ny = crop.y + py / loupeHeight * crop.height
        // Inside the display (a crop is clamped to it already; this keeps
        // rounding from stepping off the last point).
        let x = min(max(0, nx * displayWidth), displayWidth)
        let y = min(max(0, ny * displayHeight), displayHeight)
        return DisplayPoint(x: x, y: y)
    }

    /// Where display point `point` is drawn in the loupe (the inverse of
    /// `displayPoint`), for the ripple and the selection highlight. May lie
    /// outside the loupe.
    public static func loupePoint(
        _ point: DisplayPoint,
        loupeWidth: Double,
        loupeHeight: Double,
        crop: LoupeRect,
        displayWidth: Double,
        displayHeight: Double
    ) -> LoupePoint? {
        guard loupeWidth > 0, loupeHeight > 0, displayWidth > 0, displayHeight > 0,
              crop.width > 0, crop.height > 0 else { return nil }
        let nx = point.x / displayWidth, ny = point.y / displayHeight
        return LoupePoint(
            x: (nx - crop.x) / crop.width * loupeWidth,
            y: (ny - crop.y) / crop.height * loupeHeight
        )
    }

    /// Display points per loupe point (1 / zoom); a finger's slop in
    /// display terms.
    public static func displayPointsPerLoupePoint(crop: LoupeRect, loupeWidth: Double, displayWidth: Double) -> Double {
        guard loupeWidth > 0 else { return 0 }
        return crop.width * displayWidth / loupeWidth
    }
}

// MARK: - The Mac: where the click lands

/// Why the Mac does nothing with a `pointAt`.
public enum LoupePointerRefusal: String, Error, Sendable, Hashable, CaseIterable {
    /// The Mac is locked or another user has the screen.
    case locked
    /// Secure event input is on, or the focused field is a password field.
    case secure
    /// Universal Control (or other transient system UI) has the pointer.
    case pointerElsewhere
    /// No display with that id.
    case unknownDisplay
    /// The display's size changed since the remote mapped the point.
    case displayChanged
    /// No focused window to clamp to, or it isn't on that display.
    case noWindow
    /// A `move` or `up` for a gesture that holds no button.
    case notHeld
}

public enum LoupePointerPlacement {
    /// How far (points) a display's size may differ from the request's.
    public static let displayTolerance: Double = 1
    /// A clamped point stays this far inside the window's edges, so it
    /// never lands on the resize border or outside by rounding.
    public static let windowInset: Double = 2

    /// The global point (top-left, the coordinate space of `CGEvent` and
    /// `CGDisplayBounds`) for `request`, given the display's global bounds
    /// and the focused window's global frame.
    ///
    /// The point is clamped to the part of the window on that display (a
    /// window spanning two displays is cut to this one), inset by
    /// `windowInset`.
    public static func resolve(
        _ request: PointAtRequest,
        display: DisplayBounds?,
        window: DisplayBounds?
    ) -> Result<DisplayPoint, LoupePointerRefusal> {
        guard let display, display.width > 0, display.height > 0 else { return .failure(.unknownDisplay) }
        guard abs(display.width - request.displayWidth) <= displayTolerance,
              abs(display.height - request.displayHeight) <= displayTolerance else { return .failure(.displayChanged) }
        guard let window, window.width > 0, window.height > 0,
              let area = intersection(window, display) else { return .failure(.noWindow) }
        let gx = display.x + request.x
        let gy = display.y + request.y
        return .success(clamp(DisplayPoint(x: gx, y: gy), to: area, inset: windowInset))
    }

    /// `point` moved inside `rect`, `inset` from its edges (or to its
    /// centre on an axis narrower than twice the inset).
    public static func clamp(_ point: DisplayPoint, to rect: DisplayBounds, inset: Double) -> DisplayPoint {
        func axis(_ v: Double, _ lo: Double, _ size: Double) -> Double {
            guard size > 2 * inset else { return lo + size / 2 }
            return min(max(lo + inset, v), lo + size - inset)
        }
        return DisplayPoint(x: axis(point.x, rect.x, rect.width), y: axis(point.y, rect.y, rect.height))
    }

    /// The overlap of two rects, `nil` when they don't overlap.
    public static func intersection(_ a: DisplayBounds, _ b: DisplayBounds) -> DisplayBounds? {
        let x0 = max(a.x, b.x), y0 = max(a.y, b.y)
        let x1 = min(a.x + a.width, b.x + b.width), y1 = min(a.y + a.height, b.y + b.height)
        guard x1 > x0, y1 > y0 else { return nil }
        return DisplayBounds(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

// MARK: - The Mac: one press at a time

/// The Mac's state for loupe clicks and drags, and the events to post.
/// `DeckHandMac/Input/LoupePointerService.swift` feeds it and posts what
/// it says. Times are seconds on a monotonic clock.
public struct LoupePointerHost: Sendable {
    /// What the Mac knows when a request arrives.
    public struct Context: Sendable {
        public var lock: MacLockState
        /// `IsSecureEventInputEnabled()`.
        public var secureInput: Bool
        /// The focused element is a secure text field.
        public var secureField: Bool
        /// Universal Control or other transient system UI is in front.
        public var pointerElsewhere: Bool
        /// The request's display, in global points.
        public var display: DisplayBounds?
        /// The focused window, in global points.
        public var window: DisplayBounds?
        /// Where the pointer is now, in global points.
        public var pointer: DisplayPoint
        /// `NSEvent.doubleClickInterval`.
        public var doubleClickInterval: TimeInterval

        public init(lock: MacLockState, secureInput: Bool, secureField: Bool, pointerElsewhere: Bool, display: DisplayBounds?, window: DisplayBounds?, pointer: DisplayPoint, doubleClickInterval: TimeInterval = 0.5) {
            self.lock = lock
            self.secureInput = secureInput
            self.secureField = secureField
            self.pointerElsewhere = pointerElsewhere
            self.display = display
            self.window = window
            self.pointer = pointer
            self.doubleClickInterval = doubleClickInterval
        }
    }

    /// What to post, in order.
    public enum Action: Sendable, Hashable {
        /// A plain pointer move to the point.
        case move(DisplayPoint)
        /// Left button down at the point, with this click count.
        case down(DisplayPoint, clickCount: Int)
        /// Left drag to the point.
        case drag(DisplayPoint)
        /// Left button up at the point, with this click count.
        case up(DisplayPoint, clickCount: Int)
        /// `CGWarpMouseCursorPosition` (no event) back to the point.
        case restore(DisplayPoint)
        /// Nothing was posted, and why (for the log).
        case refused(LoupePointerRefusal)
    }

    /// Taps this close (points) and within the double-click interval count
    /// up (double click selects a word, triple a line).
    public static let multiClickRadius: Double = 6
    public static let maxClickCount = 3

    private struct Held: Sendable {
        var owner: UUID
        var gesture: UInt32
        var display: DisplayBounds?
        var displayID: UInt32
        var restoreTo: DisplayPoint?
        var last: DisplayPoint
        var refreshedAt: TimeInterval
    }

    private struct LastClick: Sendable {
        var at: DisplayPoint
        var time: TimeInterval
        var count: Int
    }

    private var held: Held?
    private var lastClick: LastClick?

    public init() {}

    public var isHolding: Bool { held != nil }

    /// The guards every press passes (`up` and `cancel` always pass, so a
    /// button never sticks).
    public static func guardRefusal(_ c: Context) -> LoupePointerRefusal? {
        if c.lock.isLocked { return .locked }
        if c.secureInput || c.secureField { return .secure }
        if c.pointerElsewhere { return .pointerElsewhere }
        return nil
    }

    /// Handles one request from `owner`.
    public mutating func handle(_ request: PointAtRequest, from owner: UUID, context c: Context, now: TimeInterval) -> [Action] {
        switch request.phase {
        case .click:
            var actions = releaseHeld(at: nil, restore: true) // a click ends any press left over
            if let refusal = Self.guardRefusal(c) { return actions + [.refused(refusal)] }
            switch LoupePointerPlacement.resolve(request, display: c.display, window: c.window) {
            case let .failure(refusal):
                return actions + [.refused(refusal)]
            case let .success(point):
                let count = clickCount(at: point, now: now, interval: c.doubleClickInterval)
                actions += [.move(point), .down(point, clickCount: count), .up(point, clickCount: count)]
                if request.restorePointer { actions.append(.restore(c.pointer)) }
                return actions
            }

        case .down:
            var actions = releaseHeld(at: nil, restore: true)
            if let refusal = Self.guardRefusal(c) { return actions + [.refused(refusal)] }
            switch LoupePointerPlacement.resolve(request, display: c.display, window: c.window) {
            case let .failure(refusal):
                return actions + [.refused(refusal)]
            case let .success(point):
                lastClick = nil // a drag breaks a run of clicks
                held = Held(owner: owner, gesture: request.gesture, display: c.display, displayID: request.displayID,
                            restoreTo: request.restorePointer ? c.pointer : nil, last: point, refreshedAt: now)
                actions += [.move(point), .down(point, clickCount: 1)]
                return actions
            }

        case .move:
            guard var h = held, h.owner == owner, h.gesture == request.gesture else { return [.refused(.notHeld)] }
            // The lock, secure input or Universal Control arriving mid-drag
            // ends it where it is.
            if let refusal = Self.guardRefusal(c) {
                return releaseHeld(at: nil, restore: true) + [.refused(refusal)]
            }
            guard case let .success(point) = LoupePointerPlacement.resolve(request, display: c.display, window: c.window) else {
                h.refreshedAt = now // a point we can't place still keeps the press alive
                held = h
                return []
            }
            h.refreshedAt = now
            held = h
            guard point != h.last else { return [] }
            held?.last = point
            return [.drag(point)]

        case .up:
            guard let h = held, h.owner == owner, h.gesture == request.gesture else { return [.refused(.notHeld)] }
            var at: DisplayPoint? = nil
            if Self.guardRefusal(c) == nil,
               case let .success(point) = LoupePointerPlacement.resolve(request, display: c.display, window: c.window) {
                at = point
            }
            return releaseHeld(at: at, restore: request.restorePointer)

        case .cancel:
            guard let h = held, h.owner == owner, h.gesture == request.gesture else { return [] }
            return releaseHeld(at: nil, restore: request.restorePointer)
        }
    }

    /// The remote left: release what it held.
    public mutating func connectionRemoved(_ owner: UUID) -> [Action] {
        guard held?.owner == owner else { return [] }
        return releaseHeld(at: nil, restore: true)
    }

    /// Releases a press nobody refreshed for `DragPolicy.hostReleaseAfter`.
    public mutating func expire(now: TimeInterval) -> [Action] {
        guard let h = held, now - h.refreshedAt >= DragPolicy.hostReleaseAfter else { return [] }
        return releaseHeld(at: nil, restore: true)
    }

    private mutating func releaseHeld(at point: DisplayPoint?, restore: Bool) -> [Action] {
        guard let h = held else { return [] }
        held = nil
        let at = point ?? h.last
        var actions: [Action] = []
        if at != h.last { actions.append(.drag(at)) }
        actions.append(.up(at, clickCount: 1))
        if restore, let back = h.restoreTo { actions.append(.restore(back)) }
        return actions
    }

    private mutating func clickCount(at point: DisplayPoint, now: TimeInterval, interval: TimeInterval) -> Int {
        var count = 1
        if let last = lastClick, now - last.time <= interval,
           abs(last.at.x - point.x) <= Self.multiClickRadius, abs(last.at.y - point.y) <= Self.multiClickRadius {
            count = last.count >= Self.maxClickCount ? 1 : last.count + 1
        }
        lastClick = LastClick(at: point, time: now, count: count)
        return count
    }
}

// MARK: - The remote: may the loupe take taps?

public enum LoupePointerAvailability: Equatable, Sendable {
    /// Taps click, hold-then-drag selects.
    case available
    /// Free plan: the existing upsell (the loupe is Pro, like the mirror).
    case needsPro
    /// Not now; the loupe says why in small print.
    case unavailable(Reason)

    public enum Reason: String, Sendable, Hashable, CaseIterable {
        case mirrorOff
        case windowMirror
        case noField
        case locked
        case secure
        case pointerElsewhere
    }

    public var isAvailable: Bool { self == .available }

    /// The remote's guard. Order: Pro, then the mirror, then the Mac's
    /// state (locked beats secure beats Universal Control), then a field to
    /// aim at.
    public static func decide(
        entitled: Bool,
        mirrorActive: Bool,
        windowMirror: Bool,
        hasCrop: Bool,
        lock: MacLockState,
        secure: Bool,
        pointerElsewhere: Bool
    ) -> LoupePointerAvailability {
        guard entitled else { return .needsPro }
        guard mirrorActive else { return .unavailable(.mirrorOff) }
        guard !windowMirror else { return .unavailable(.windowMirror) }
        if lock.isLocked { return .unavailable(.locked) }
        if secure { return .unavailable(.secure) }
        if pointerElsewhere { return .unavailable(.pointerElsewhere) }
        guard hasCrop else { return .unavailable(.noField) }
        return .available
    }

    /// The loupe's small print when taps do nothing (`nil` when they work,
    /// or when the loupe already explains itself: mirror off, window
    /// mirror, no field).
    public var hint: String? {
        switch self {
        case .available, .needsPro: return nil
        case let .unavailable(reason):
            switch reason {
            case .mirrorOff, .windowMirror, .noField: return nil
            case .locked: return "Taps are off while the Mac is locked."
            case .secure: return "Taps are off in password fields."
            case .pointerElsewhere: return "Your Mac's pointer is on another device."
            }
        }
    }
}
