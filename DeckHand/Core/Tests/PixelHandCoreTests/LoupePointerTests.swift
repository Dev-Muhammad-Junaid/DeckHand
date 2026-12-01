//
//  LoupePointerTests.swift
//  PixelHandCoreTests
//
//  Live sync phase 3: tap and drag in the Type panel's loupe
//  (`LANE-live-sync-loupe.md`). Mapping loupe → display through the crop
//  (iPad rotations, zoom levels, portrait displays), the Mac's placement
//  (multi-display, the window clamp, refusals), the Mac's press state
//  (click counts, restore, guards, release), the remote's guard, the touch
//  rules (tap, pan, hold-then-drag, pinch, cancel), the loupe's own pan
//  and zoom, the highlight bands and the ripple, and the wire rules.
//

import Foundation
import PixelHandCore
import Testing

// MARK: - Mapping

@Suite struct LoupePointerMappingTests {
    static let displayW = 1512.0
    static let displayH = 982.0

    static func snapshot(field: FocusRect, caret: FocusRect? = nil, width: Double = displayW, height: Double = displayH, displayID: UInt32 = 1) -> FocusedFieldSnapshot {
        FocusedFieldSnapshot(displayID: displayID, displayWidth: width, displayHeight: height, field: field, caret: caret,
                             pointer: nil, source: .accessibility, app: "TextEdit", role: .textField, text: nil)
    }

    /// Maps the loupe point back and forth through the crop FocusLoupe
    /// would pick for this loupe size.
    static func roundTrip(loupeW: Double, loupeH: Double, s: FocusedFieldSnapshot) throws {
        let crop = try #require(FocusLoupe.crop(for: s, mirroredDisplayID: s.displayID, loupeWidth: loupeW, loupeHeight: loupeH))
        // The field's centre, wherever it lands in the loupe, maps back to
        // the field's centre on the display.
        let field = try #require(s.field)
        let centre = DisplayPoint(x: field.midX, y: field.midY)
        let inLoupe = try #require(LoupePointerMapping.loupePoint(centre, loupeWidth: loupeW, loupeHeight: loupeH, crop: crop.rect, displayWidth: s.displayWidth, displayHeight: s.displayHeight))
        let back = try #require(LoupePointerMapping.displayPoint(inLoupe, loupeWidth: loupeW, loupeHeight: loupeH, crop: crop.rect, displayWidth: s.displayWidth, displayHeight: s.displayHeight))
        #expect(abs(back.x - centre.x) < 1e-6)
        #expect(abs(back.y - centre.y) < 1e-6)
    }

    @Test("A loupe point maps through the crop to the display point under it")
    func mapsThroughCrop() throws {
        // A crop showing x 0.25…0.5, y 0.5…0.6 of the display.
        let crop = LoupeRect(x: 0.25, y: 0.5, width: 0.25, height: 0.1)
        let p = try #require(LoupePointerMapping.displayPoint(LoupePoint(x: 180, y: 60), loupeWidth: 360, loupeHeight: 120, crop: crop, displayWidth: 1000, displayHeight: 800))
        #expect(abs(p.x - 375) < 1e-9 && abs(p.y - 440) < 1e-9)
        let corner = try #require(LoupePointerMapping.displayPoint(LoupePoint(x: 0, y: 0), loupeWidth: 360, loupeHeight: 120, crop: crop, displayWidth: 1000, displayHeight: 800))
        #expect(corner == DisplayPoint(x: 250, y: 400))
    }

    @Test("Portrait and landscape loupes (iPad rotations) map the field back to itself", arguments: [
        (360.0, 108.0),   // portrait panel, 30 % tall
        (560.0, 168.0),   // landscape panel
        (760.0, 200.0),   // widest panel, capped height
        (320.0, 96.0),    // iPhone
    ])
    func rotations(size: (Double, Double)) throws {
        let s = Self.snapshot(field: FocusRect(x: 400, y: 300, width: 240, height: 22), caret: FocusRect(x: 470, y: 302, width: 1, height: 18))
        try Self.roundTrip(loupeW: size.0, loupeH: size.1, s: s)
    }

    @Test("A rotated (portrait) Mac display and a large one map correctly", arguments: [
        (982.0, 1512.0), (1080.0, 1920.0), (3008.0, 1692.0), (1280.0, 800.0),
    ])
    func displayShapes(display: (Double, Double)) throws {
        let s = Self.snapshot(field: FocusRect(x: display.0 * 0.3, y: display.1 * 0.6, width: 200, height: 24), width: display.0, height: display.1)
        try Self.roundTrip(loupeW: 360, loupeH: 108, s: s)
    }

    @Test("At every zoom level one loupe point is 1/zoom display points", arguments: [1.5, 2.0, 3.0, 6.0])
    func zoomLevels(zoom: Double) throws {
        let loupeW = 360.0, loupeH = 120.0
        let crop = LoupeRect(x: 0.1, y: 0.2, width: loupeW / zoom / Self.displayW, height: loupeH / zoom / Self.displayH)
        let a = try #require(LoupePointerMapping.displayPoint(LoupePoint(x: 100, y: 50), loupeWidth: loupeW, loupeHeight: loupeH, crop: crop, displayWidth: Self.displayW, displayHeight: Self.displayH))
        let b = try #require(LoupePointerMapping.displayPoint(LoupePoint(x: 100 + zoom, y: 50 + zoom), loupeWidth: loupeW, loupeHeight: loupeH, crop: crop, displayWidth: Self.displayW, displayHeight: Self.displayH))
        #expect(abs((b.x - a.x) - 1) < 1e-9)
        #expect(abs((b.y - a.y) - 1) < 1e-9)
        #expect(abs(LoupePointerMapping.displayPointsPerLoupePoint(crop: crop, loupeWidth: loupeW, displayWidth: Self.displayW) - 1 / zoom) < 1e-9)
    }

    @Test("A tap outside the loupe maps to nothing; a drag outside slides along its edge")
    func outsideLoupe() throws {
        let crop = LoupeRect(x: 0.25, y: 0.5, width: 0.25, height: 0.1)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: -1, y: 10), loupeWidth: 360, loupeHeight: 120, crop: crop, displayWidth: 1000, displayHeight: 800) == nil)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: 10, y: 121), loupeWidth: 360, loupeHeight: 120, crop: crop, displayWidth: 1000, displayHeight: 800) == nil)
        let edge = try #require(LoupePointerMapping.displayPoint(LoupePoint(x: 500, y: -40), loupeWidth: 360, loupeHeight: 120, crop: crop, displayWidth: 1000, displayHeight: 800, clampToLoupe: true))
        #expect(edge == DisplayPoint(x: 500, y: 400))
    }

    @Test("Nonsense sizes and points map to nothing")
    func nonsense() {
        let crop = LoupeRect(x: 0, y: 0, width: 0.5, height: 0.5)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: 1, y: 1), loupeWidth: 0, loupeHeight: 100, crop: crop, displayWidth: 100, displayHeight: 100) == nil)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: .nan, y: 1), loupeWidth: 100, loupeHeight: 100, crop: crop, displayWidth: 100, displayHeight: 100) == nil)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: 1, y: 1), loupeWidth: 100, loupeHeight: 100, crop: LoupeRect(x: 0, y: 0, width: 0, height: 1), displayWidth: 100, displayHeight: 100) == nil)
        #expect(LoupePointerMapping.displayPoint(LoupePoint(x: 1, y: 1), loupeWidth: 100, loupeHeight: 100, crop: crop, displayWidth: .infinity, displayHeight: 100) == nil)
    }
}

// MARK: - The Mac's placement

@Suite struct LoupePointerPlacementTests {
    static func request(_ phase: PointAtRequest.Phase = .click, x: Double, y: Double, display: UInt32 = 1, w: Double = 1512, h: Double = 982, gesture: UInt32 = 1, restore: Bool = true) -> PointAtRequest {
        PointAtRequest(phase: phase, gesture: gesture, displayID: display, displayWidth: w, displayHeight: h, x: x, y: y, restorePointer: restore)
    }

    // Main display at the origin; a second 1920 × 1080 to its left and
    // lower (negative x, like `system.displayState`'s sample); a third
    // above.
    static let main = DisplayBounds(x: 0, y: 0, width: 1512, height: 982)
    static let left = DisplayBounds(x: -1920, y: 200, width: 1920, height: 1080)
    static let above = DisplayBounds(x: 100, y: -1117, width: 1728, height: 1117)

    @Test("Display-local points become global points on every display (multi-display)")
    func multiDisplay() throws {
        let window = DisplayBounds(x: -1900, y: 220, width: 1800, height: 1000)
        let p = try LoupePointerPlacement.resolve(Self.request(x: 100, y: 50, display: 2, w: 1920, h: 1080), display: Self.left, window: window).get()
        #expect(p == DisplayPoint(x: -1820, y: 250))
        let w2 = DisplayBounds(x: 150, y: -1000, width: 800, height: 600)
        let q = try LoupePointerPlacement.resolve(Self.request(x: 300, y: 400, display: 3, w: 1728, h: 1117), display: Self.above, window: w2).get()
        #expect(q == DisplayPoint(x: 400, y: -717))
    }

    @Test("The point is clamped inside the focused window, 2 pt from its edges")
    func clampToWindow() throws {
        let window = DisplayBounds(x: 200, y: 100, width: 600, height: 400)
        let outside = try LoupePointerPlacement.resolve(Self.request(x: 1000, y: 20), display: Self.main, window: window).get()
        #expect(outside == DisplayPoint(x: 798, y: 102))
        let inside = try LoupePointerPlacement.resolve(Self.request(x: 300, y: 300), display: Self.main, window: window).get()
        #expect(inside == DisplayPoint(x: 300, y: 300))
        let corner = try LoupePointerPlacement.resolve(Self.request(x: 0, y: 900), display: Self.main, window: window).get()
        #expect(corner == DisplayPoint(x: 202, y: 498))
    }

    @Test("A window spanning two displays is cut to the request's display")
    func spanningWindow() throws {
        // Window from x -400 to 600: the part on the main display is 0…600.
        let window = DisplayBounds(x: -400, y: 100, width: 1000, height: 300)
        let p = try LoupePointerPlacement.resolve(Self.request(x: -50, y: 200), display: Self.main, window: window).get()
        #expect(p.x == 2)
    }

    @Test("Unknown display, changed display size, and no window are refused")
    func refusals() {
        let window = DisplayBounds(x: 0, y: 0, width: 400, height: 300)
        #expect(throws: LoupePointerRefusal.unknownDisplay) { try LoupePointerPlacement.resolve(Self.request(x: 10, y: 10), display: nil, window: window).get() }
        // The Mac switched to a scaled mode (1800 × 1169) since the remote mapped it.
        #expect(throws: LoupePointerRefusal.displayChanged) { try LoupePointerPlacement.resolve(Self.request(x: 10, y: 10), display: DisplayBounds(x: 0, y: 0, width: 1800, height: 1169), window: window).get() }
        // Within a point is the same display (rounding).
        #expect((try? LoupePointerPlacement.resolve(Self.request(x: 10, y: 10, w: 1512.6), display: Self.main, window: window).get()) != nil)
        #expect(throws: LoupePointerRefusal.noWindow) { try LoupePointerPlacement.resolve(Self.request(x: 10, y: 10), display: Self.main, window: nil).get() }
        // A window on another display entirely.
        #expect(throws: LoupePointerRefusal.noWindow) { try LoupePointerPlacement.resolve(Self.request(x: 10, y: 10), display: Self.main, window: DisplayBounds(x: -900, y: 300, width: 400, height: 300)).get() }
    }

    @Test("A window thinner than the inset gets its centre")
    func thinWindow() {
        let p = LoupePointerPlacement.clamp(DisplayPoint(x: 50, y: 50), to: DisplayBounds(x: 10, y: 10, width: 3, height: 100), inset: 2)
        #expect(p == DisplayPoint(x: 11.5, y: 50))
    }
}

// MARK: - The Mac's press state

@Suite struct LoupePointerHostTests {
    static let owner = UUID()
    static let other = UUID()
    static let window = DisplayBounds(x: 100, y: 100, width: 800, height: 600)

    static func context(lock: MacLockState = .unlocked, secureInput: Bool = false, secureField: Bool = false, elsewhere: Bool = false,
                        window: DisplayBounds? = window, pointer: DisplayPoint = DisplayPoint(x: 1200, y: 900)) -> LoupePointerHost.Context {
        LoupePointerHost.Context(lock: lock, secureInput: secureInput, secureField: secureField, pointerElsewhere: elsewhere,
                                 display: LoupePointerPlacementTests.main, window: window, pointer: pointer, doubleClickInterval: 0.5)
    }

    static func req(_ phase: PointAtRequest.Phase, _ x: Double, _ y: Double, gesture: UInt32 = 1, restore: Bool = true) -> PointAtRequest {
        LoupePointerPlacementTests.request(phase, x: x, y: y, gesture: gesture, restore: restore)
    }

    @Test("A click moves there, clicks, and puts the pointer back")
    func click() {
        var host = LoupePointerHost()
        let out = host.handle(Self.req(.click, 300, 200), from: Self.owner, context: Self.context(), now: 10)
        let p = DisplayPoint(x: 300, y: 200)
        #expect(out == [.move(p), .down(p, clickCount: 1), .up(p, clickCount: 1), .restore(DisplayPoint(x: 1200, y: 900))])
        let noRestore = host.handle(Self.req(.click, 600, 200, restore: false), from: Self.owner, context: Self.context(), now: 20)
        #expect(!noRestore.contains { if case .restore = $0 { return true } else { return false } })
    }

    @Test("Taps in a row count up to a triple click, then start over")
    func clickCounts() {
        var host = LoupePointerHost()
        func count(_ x: Double, at t: TimeInterval) -> Int? {
            for a in host.handle(Self.req(.click, x, 200), from: Self.owner, context: Self.context(), now: t) {
                if case let .down(_, n) = a { return n }
            }
            return nil
        }
        #expect(count(300, at: 1.0) == 1)
        #expect(count(302, at: 1.3) == 2)   // double click: a word
        #expect(count(301, at: 1.6) == 3)   // triple: a line
        #expect(count(301, at: 1.9) == 1)   // starts over
        #expect(count(301, at: 3.0) == 1)   // too slow
        #expect(count(320, at: 3.2) == 1)   // too far
    }

    @Test("Down, moves and up drag the left button, then restore the pointer")
    func drag() {
        var host = LoupePointerHost()
        let c = Self.context()
        #expect(host.handle(Self.req(.down, 300, 200), from: Self.owner, context: c, now: 0) == [.move(DisplayPoint(x: 300, y: 200)), .down(DisplayPoint(x: 300, y: 200), clickCount: 1)])
        #expect(host.isHolding)
        #expect(host.handle(Self.req(.move, 350, 200), from: Self.owner, context: c, now: 0.1) == [.drag(DisplayPoint(x: 350, y: 200))])
        #expect(host.handle(Self.req(.move, 350, 200), from: Self.owner, context: c, now: 0.5) == []) // keep-alive, same point
        // Out of the window: clamped.
        #expect(host.handle(Self.req(.move, 1400, 200), from: Self.owner, context: c, now: 0.6) == [.drag(DisplayPoint(x: 898, y: 200))])
        #expect(host.handle(Self.req(.up, 400, 220), from: Self.owner, context: c, now: 0.7) == [.drag(DisplayPoint(x: 400, y: 220)), .up(DisplayPoint(x: 400, y: 220), clickCount: 1), .restore(DisplayPoint(x: 1200, y: 900))])
        #expect(!host.isHolding)
    }

    @Test("Moves and ups from another remote or an old gesture do nothing")
    func strangers() {
        var host = LoupePointerHost()
        _ = host.handle(Self.req(.down, 300, 200, gesture: 5), from: Self.owner, context: Self.context(), now: 0)
        #expect(host.handle(Self.req(.move, 310, 200, gesture: 5), from: Self.other, context: Self.context(), now: 0.1) == [.refused(.notHeld)])
        #expect(host.handle(Self.req(.move, 310, 200, gesture: 4), from: Self.owner, context: Self.context(), now: 0.1) == [.refused(.notHeld)])
        #expect(host.handle(Self.req(.up, 310, 200, gesture: 4), from: Self.owner, context: Self.context(), now: 0.1) == [.refused(.notHeld)])
        #expect(host.handle(Self.req(.cancel, 310, 200, gesture: 4), from: Self.owner, context: Self.context(), now: 0.1) == [])
        #expect(host.isHolding)
    }

    @Test("Locked, secure input, a secure field and Universal Control refuse a click or a press", arguments: [
        (MacLockState.screenLocked, false, false, false, LoupePointerRefusal.locked),
        (MacLockState.offConsole, false, false, false, LoupePointerRefusal.locked),
        (MacLockState.unlocked, true, false, false, LoupePointerRefusal.secure),
        (MacLockState.unlocked, false, true, false, LoupePointerRefusal.secure),
        (MacLockState.unlocked, false, false, true, LoupePointerRefusal.pointerElsewhere),
    ])
    func guards(c: (MacLockState, Bool, Bool, Bool, LoupePointerRefusal)) {
        var host = LoupePointerHost()
        let ctx = Self.context(lock: c.0, secureInput: c.1, secureField: c.2, elsewhere: c.3)
        #expect(host.handle(Self.req(.click, 300, 200), from: Self.owner, context: ctx, now: 0) == [.refused(c.4)])
        #expect(host.handle(Self.req(.down, 300, 200), from: Self.owner, context: ctx, now: 0) == [.refused(c.4)])
        #expect(!host.isHolding)
    }

    @Test("The lock arriving mid-drag releases the button where it is and restores")
    func lockMidDrag() {
        var host = LoupePointerHost()
        _ = host.handle(Self.req(.down, 300, 200), from: Self.owner, context: Self.context(), now: 0)
        _ = host.handle(Self.req(.move, 320, 200), from: Self.owner, context: Self.context(), now: 0.1)
        let out = host.handle(Self.req(.move, 340, 200), from: Self.owner, context: Self.context(lock: .screenLocked), now: 0.2)
        #expect(out == [.up(DisplayPoint(x: 320, y: 200), clickCount: 1), .restore(DisplayPoint(x: 1200, y: 900)), .refused(.locked)])
        #expect(!host.isHolding)
    }

    @Test("Up while secure input came on releases where it is (never stuck)")
    func upAlwaysReleases() {
        var host = LoupePointerHost()
        _ = host.handle(Self.req(.down, 300, 200), from: Self.owner, context: Self.context(), now: 0)
        let out = host.handle(Self.req(.up, 500, 200), from: Self.owner, context: Self.context(secureInput: true), now: 0.2)
        #expect(out == [.up(DisplayPoint(x: 300, y: 200), clickCount: 1), .restore(DisplayPoint(x: 1200, y: 900))])
    }

    @Test("Cancel, a disconnect and the keep-alive timeout release the button")
    func releases() {
        var host = LoupePointerHost()
        _ = host.handle(Self.req(.down, 300, 200), from: Self.owner, context: Self.context(), now: 0)
        #expect(host.handle(Self.req(.cancel, 0, 0), from: Self.owner, context: Self.context(), now: 0.1) == [.up(DisplayPoint(x: 300, y: 200), clickCount: 1), .restore(DisplayPoint(x: 1200, y: 900))])

        _ = host.handle(Self.req(.down, 300, 200, gesture: 2), from: Self.owner, context: Self.context(), now: 1)
        #expect(host.connectionRemoved(Self.other) == [])
        #expect(host.connectionRemoved(Self.owner).count == 2)

        _ = host.handle(Self.req(.down, 300, 200, gesture: 3), from: Self.owner, context: Self.context(), now: 10)
        _ = host.handle(Self.req(.move, 300, 200, gesture: 3), from: Self.owner, context: Self.context(), now: 12) // refresh
        #expect(host.expire(now: 16.9) == [])
        #expect(host.expire(now: 17.1).count == 2)
        #expect(!host.isHolding)
    }

    @Test("A new press or click ends a press left over")
    func newPressEndsOld() {
        var host = LoupePointerHost()
        _ = host.handle(Self.req(.down, 300, 200, gesture: 1), from: Self.owner, context: Self.context(), now: 0)
        let out = host.handle(Self.req(.click, 500, 300, gesture: 2), from: Self.owner, context: Self.context(), now: 0.1)
        #expect(out.first == .up(DisplayPoint(x: 300, y: 200), clickCount: 1))
        #expect(!host.isHolding)
    }

    @Test("No window to clamp to: refused, nothing posted")
    func noWindow() {
        var host = LoupePointerHost()
        #expect(host.handle(Self.req(.click, 300, 200), from: Self.owner, context: Self.context(window: nil), now: 0) == [.refused(.noWindow)])
    }
}

// MARK: - The remote's guard

@Suite struct LoupePointerAvailabilityTests {
    static func decide(entitled: Bool = true, mirror: Bool = true, window: Bool = false, crop: Bool = true, lock: MacLockState = .unlocked, secure: Bool = false, elsewhere: Bool = false) -> LoupePointerAvailability {
        LoupePointerAvailability.decide(entitled: entitled, mirrorActive: mirror, windowMirror: window, hasCrop: crop, lock: lock, secure: secure, pointerElsewhere: elsewhere)
    }

    @Test("Free plan gets the upsell before anything else")
    func free() {
        #expect(Self.decide(entitled: false, mirror: false, lock: .screenLocked) == .needsPro)
    }

    @Test("Mirror, Mac state and a field, in that order")
    func order() {
        #expect(Self.decide() == .available)
        #expect(Self.decide(mirror: false) == .unavailable(.mirrorOff))
        #expect(Self.decide(window: true) == .unavailable(.windowMirror))
        #expect(Self.decide(lock: .screenLocked, secure: true) == .unavailable(.locked))
        #expect(Self.decide(secure: true, elsewhere: true) == .unavailable(.secure))
        #expect(Self.decide(elsewhere: true) == .unavailable(.pointerElsewhere))
        #expect(Self.decide(crop: false) == .unavailable(.noField))
    }

    @Test("Only the Mac's state needs a line; the loupe explains the rest")
    func hints() {
        #expect(LoupePointerAvailability.available.hint == nil)
        #expect(LoupePointerAvailability.needsPro.hint == nil)
        #expect(LoupePointerAvailability.unavailable(.mirrorOff).hint == nil)
        #expect(LoupePointerAvailability.unavailable(.locked).hint == "Taps are off while the Mac is locked.")
        #expect(LoupePointerAvailability.unavailable(.secure).hint == "Taps are off in password fields.")
        #expect(LoupePointerAvailability.unavailable(.pointerElsewhere).hint == "Your Mac's pointer is on another device.")
    }
}

// MARK: - Touch rules

@Suite struct LoupeTouchGestureTests {
    static func p(_ x: Double, _ y: Double) -> LoupePoint { LoupePoint(x: x, y: y) }

    @Test("A quick tap clicks where the finger landed")
    func tap() {
        var g = LoupeTouchGesture()
        #expect(g.began(id: 1, at: Self.p(100, 50), now: 0) == [])
        #expect(g.moved(id: 1, to: Self.p(103, 52), now: 0.05) == [])
        #expect(g.tick(now: 0.1) == [])
        #expect(g.ended(id: 1, at: Self.p(104, 52), now: 0.12) == [.click(Self.p(100, 50))])
        #expect(g.phase == .idle)
    }

    @Test("Travel past the slop before the hold pans the loupe; nothing reaches the Mac")
    func pan() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        #expect(g.moved(id: 1, to: Self.p(110, 50), now: 0.1) == [.panned(dx: 10, dy: 0)])
        #expect(g.moved(id: 1, to: Self.p(120, 45), now: 0.15) == [.panned(dx: 10, dy: -5)])
        // Holding still later never arms: it's a pan.
        #expect(g.tick(now: 1.0) == [])
        #expect(g.ended(id: 1, at: Self.p(120, 45), now: 1.1) == [])
        #expect(!g.freezesCrop)
    }

    @Test("Hold still, then drag: arms, presses at the anchor, drags, releases at the finger")
    func holdThenDrag() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        #expect(g.moved(id: 1, to: Self.p(105, 50), now: 0.2) == []) // within slop
        #expect(g.tick(now: 0.34) == [])
        #expect(g.tick(now: 0.35) == [.armed(Self.p(100, 50))])
        #expect(g.freezesCrop)
        #expect(g.moved(id: 1, to: Self.p(101, 50), now: 0.4) == []) // within dragStart of the anchor
        #expect(g.moved(id: 1, to: Self.p(130, 50), now: 0.5) == [.dragBegan(Self.p(100, 50)), .dragMoved(Self.p(130, 50))])
        #expect(g.dragPoint == Self.p(130, 50))
        #expect(g.ended(id: 1, at: Self.p(160, 70), now: 0.9) == [.dragEnded(Self.p(160, 70))])
        #expect(g.phase == .idle)
        #expect(!g.freezesCrop)
    }

    @Test("An armed hold lifted without moving clicks at the anchor")
    func holdThenLift() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        _ = g.tick(now: 0.4)
        #expect(g.ended(id: 1, at: Self.p(101, 50), now: 1.2) == [.click(Self.p(100, 50))])
    }

    @Test("The hold threshold sits between a tap and the system long press, and the slop under a fingertip")
    func thresholds() {
        let c = LoupeGestureConfiguration.standard
        #expect(c.holdDelay > 0.2 && c.holdDelay < 0.5)
        #expect(c.tapSlop >= 6 && c.tapSlop <= 10)
        #expect(c.keepAliveInterval < DragPolicy.hostReleaseAfter)
    }

    @Test("Drag moves are throttled; the held one goes with the next tick; a still finger keeps the press alive")
    func throttleAndKeepAlive() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        _ = g.tick(now: 0.4)
        _ = g.moved(id: 1, to: Self.p(120, 50), now: 0.5)
        #expect(g.moved(id: 1, to: Self.p(121, 50), now: 0.505) == []) // under 1/60 s
        #expect(g.tick(now: 0.52) == [.dragMoved(Self.p(121, 50))])
        #expect(g.tick(now: 1.0) == [])
        #expect(g.tick(now: 1.53) == [.dragMoved(Self.p(121, 50))]) // keep-alive after 1 s
        #expect(g.needsTicks)
    }

    @Test("A second finger before the drag pinches the loupe; during a drag it releases the drag")
    func secondFinger() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        #expect(g.began(id: 2, at: Self.p(200, 50), now: 0.1) == [])
        #expect(g.phase == .pinching)
        let out = g.moved(id: 2, to: Self.p(300, 50), now: 0.2)
        #expect(out == [.zoomed(scale: 2, anchor: Self.p(200, 50), dx: 50, dy: 0)])
        #expect(g.ended(id: 1, at: Self.p(100, 50), now: 0.3) == [])
        #expect(g.phase == .passive)
        #expect(g.ended(id: 2, at: Self.p(300, 50), now: 0.3) == [])
        #expect(g.phase == .idle)

        // Armed, then a second finger: disarmed, pinching.
        _ = g.began(id: 3, at: Self.p(100, 50), now: 1)
        _ = g.tick(now: 1.4)
        #expect(g.began(id: 4, at: Self.p(150, 50), now: 1.5) == [.disarmed])
        #expect(g.phase == .pinching)
        _ = g.cancelled(now: 1.6)

        // Dragging, then a second finger: released where it was.
        _ = g.began(id: 5, at: Self.p(100, 50), now: 2)
        _ = g.tick(now: 2.4)
        _ = g.moved(id: 5, to: Self.p(140, 50), now: 2.5)
        #expect(g.began(id: 6, at: Self.p(20, 20), now: 2.6) == [.dragEnded(Self.p(140, 50))])
        #expect(g.phase == .passive)
        // Moving the leftover fingers does nothing.
        #expect(g.moved(id: 5, to: Self.p(160, 50), now: 2.7) == [])
        #expect(g.ended(id: 5, at: Self.p(160, 50), now: 2.8) == [])
        #expect(g.ended(id: 6, at: Self.p(20, 20), now: 2.8) == [])
        #expect(g.phase == .idle)
    }

    @Test("A cancel during a drag releases it; an armed hold just disarms")
    func cancel() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        _ = g.tick(now: 0.4)
        #expect(g.cancelled(now: 0.5) == [.disarmed])
        _ = g.began(id: 1, at: Self.p(100, 50), now: 1)
        _ = g.tick(now: 1.4)
        _ = g.moved(id: 1, to: Self.p(150, 50), now: 1.5)
        #expect(g.cancelled(now: 1.6) == [.dragCancelled])
        #expect(g.phase == .idle)
    }

    @Test("A tap that slid past the slop without a move event is not a click")
    func slidTap() {
        var g = LoupeTouchGesture()
        _ = g.began(id: 1, at: Self.p(100, 50), now: 0)
        #expect(g.ended(id: 1, at: Self.p(130, 50), now: 0.1) == [])
    }
}

// MARK: - The loupe's own pan and zoom

@Suite struct LoupeLookTests {
    static let crop = LoupeRect(x: 0.4, y: 0.4, width: 0.2, height: 0.05)

    @Test("Panning moves the content with the finger and stays inside the display")
    func pan() {
        let r = LoupeLook.panned(Self.crop, dx: 36, dy: 0, loupeWidth: 360, loupeHeight: 90)
        #expect(abs(r.x - 0.38) < 1e-9) // finger right → crop left
        let far = LoupeLook.panned(Self.crop, dx: -100_000, dy: 100_000, loupeWidth: 360, loupeHeight: 90)
        #expect(abs(far.x - 0.8) < 1e-9)
        #expect(far.y == 0)
    }

    @Test("Zooming keeps the content under the anchor and the loupe's aspect")
    func zoomAnchor() {
        let anchor = LoupePoint(x: 90, y: 45)
        let r = LoupeLook.zoomed(Self.crop, scale: 2, anchor: anchor, loupeWidth: 360, loupeHeight: 90, displayWidth: 1512, displayHeight: 982)
        #expect(abs(r.width - 0.1) < 1e-9)
        #expect(abs(r.height / r.width - Self.crop.height / Self.crop.width) < 1e-9)
        // The display point under the anchor didn't move.
        let before = Self.crop.x + 0.25 * Self.crop.width
        let after = r.x + 0.25 * r.width
        #expect(abs(before - after) < 1e-9)
    }

    @Test("Zoom stops at the whole display and at the most magnification", arguments: [0.001, 1000.0])
    func zoomLimits(scale: Double) {
        let r = LoupeLook.zoomed(Self.crop, scale: scale, anchor: LoupePoint(x: 180, y: 45), loupeWidth: 360, loupeHeight: 90, displayWidth: 1512, displayHeight: 982)
        let zoom = LoupeLook.zoom(of: r, loupeWidth: 360, displayWidth: 1512)
        #expect(r.width <= 1 + 1e-9 && r.height <= 1 + 1e-9)
        #expect(zoom <= LoupeLook.maxZoom + 1e-9)
        #expect(r.x >= 0 && r.y >= 0 && r.x + r.width <= 1 + 1e-9 && r.y + r.height <= 1 + 1e-9)
    }

    @Test("A chosen crop gives way when the caret moves out of it or the field changes, not when the person panned away")
    func releases() {
        let inside = LoupeRect(x: 0.45, y: 0.41, width: 0.001, height: 0.01)
        let outside = LoupeRect(x: 0.7, y: 0.41, width: 0.001, height: 0.01)
        let earlier = LoupeRect(x: 0.5, y: 0.41, width: 0.001, height: 0.01)
        #expect(!LoupeLook.releases(Self.crop, caret: inside, caretWhenChosen: earlier, fieldChanged: false))
        // Typed on past the edge: back to following.
        #expect(LoupeLook.releases(Self.crop, caret: outside, caretWhenChosen: earlier, fieldChanged: false))
        // Panned away from a caret that hasn't moved: stay.
        #expect(!LoupeLook.releases(Self.crop, caret: outside, caretWhenChosen: outside, fieldChanged: false))
        #expect(LoupeLook.releases(Self.crop, caret: inside, caretWhenChosen: inside, fieldChanged: true))
        #expect(!LoupeLook.releases(Self.crop, caret: nil, caretWhenChosen: nil, fieldChanged: false))
    }

    @Test("Same field: same display, app and origin (a growing text area stays the same)")
    func sameField() {
        let a = LoupePointerMappingTests.snapshot(field: FocusRect(x: 100, y: 100, width: 300, height: 40))
        var b = LoupePointerMappingTests.snapshot(field: FocusRect(x: 101, y: 100, width: 300, height: 120))
        #expect(LoupeLook.sameField(a, b))
        b = LoupePointerMappingTests.snapshot(field: FocusRect(x: 100, y: 300, width: 300, height: 40))
        #expect(!LoupeLook.sameField(a, b))
        b = LoupePointerMappingTests.snapshot(field: FocusRect(x: 100, y: 100, width: 300, height: 40), displayID: 2)
        #expect(!LoupeLook.sameField(a, b))
    }
}

// MARK: - Feedback

@Suite struct LoupeFeedbackTests {
    @Test("Same line: one band between the points, whichever way the drag goes")
    func oneLine() {
        let a = LoupePoint(x: 200, y: 50), b = LoupePoint(x: 80, y: 52)
        let bands = LoupeSelectionHighlight.bands(from: a, to: b, width: 360, lineHeight: 20)
        #expect(bands == [LoupeBand(x: 80, y: 42, width: 120, height: 20)])
    }

    @Test("Several lines: first to the edge, whole lines between, last from the left")
    func severalLines() {
        let bands = LoupeSelectionHighlight.bands(from: LoupePoint(x: 200, y: 20), to: LoupePoint(x: 60, y: 80), width: 360, lineHeight: 20)
        #expect(bands == [
            LoupeBand(x: 200, y: 10, width: 160, height: 20),
            LoupeBand(x: 0, y: 30, width: 360, height: 40),
            LoupeBand(x: 0, y: 70, width: 60, height: 20),
        ])
        // Upwards gives the same shape.
        #expect(LoupeSelectionHighlight.bands(from: LoupePoint(x: 60, y: 80), to: LoupePoint(x: 200, y: 20), width: 360, lineHeight: 20) == bands)
        // Adjacent lines: no middle band.
        #expect(LoupeSelectionHighlight.bands(from: LoupePoint(x: 200, y: 20), to: LoupePoint(x: 60, y: 40), width: 360, lineHeight: 20).count == 2)
    }

    @Test("No caret height: a 16 pt line")
    func fallbackLine() {
        let bands = LoupeSelectionHighlight.bands(from: LoupePoint(x: 10, y: 50), to: LoupePoint(x: 40, y: 50), width: 360, lineHeight: .nan)
        #expect(bands.first?.height == LoupeSelectionHighlight.fallbackLineHeight)
    }

    @Test("The ripple grows and fades in three rings, then stops; Reduce Motion shows one ring briefly")
    func ripple() {
        #expect(LoupeRipple.rings(elapsed: 0, reduceMotion: false).count == 1)
        let mid = LoupeRipple.rings(elapsed: LoupeRipple.duration * 0.5, reduceMotion: false)
        #expect(mid.count == 3)
        #expect(mid[0].radius > mid[1].radius && mid[1].radius > mid[2].radius)
        #expect(mid.allSatisfy { $0.radius <= LoupeRipple.maxRadius && $0.opacity <= 1 })
        #expect(LoupeRipple.rings(elapsed: LoupeRipple.duration, reduceMotion: false).isEmpty)
        #expect(LoupeRipple.rings(elapsed: 0.1, reduceMotion: true).count == 1)
        #expect(LoupeRipple.rings(elapsed: 0.3, reduceMotion: true).isEmpty)
    }

    @Test("Ring dots sit on whole points about 4 pt apart")
    func dots() {
        let dots = LoupeRipple.dots(radius: 20)
        #expect(dots.count == Int((2 * Double.pi * 20 / 4).rounded()))
        #expect(dots.allSatisfy { $0.x == $0.x.rounded() && $0.y == $0.y.rounded() })
    }
}

// MARK: - Wire

@Suite struct PointAtWireTests {
    static func req(x: Double = 10, y: Double = 10, w: Double = 1512, h: Double = 982, phase: PointAtRequest.Phase = .click) -> PointAtRequest {
        PointAtRequest(phase: phase, gesture: 1, displayID: 1, displayWidth: w, displayHeight: h, x: x, y: y)
    }

    @Test("Validation keeps sane requests and drops nonsense")
    func validation() {
        let ok = ControlMessage.input(.pointAt(request: Self.req()))
        #expect(RemoteInputValidation.sanitize(ok) == ok)
        for bad in [Self.req(x: .nan), Self.req(y: .infinity), Self.req(w: 0), Self.req(h: 100_000), Self.req(x: -65), Self.req(x: 1512 + 65), Self.req(w: .nan)] {
            #expect(RemoteInputValidation.sanitize(.input(.pointAt(request: bad))) == nil)
        }
        // A drag may run a little past the edge (the Mac clamps it).
        #expect(RemoteInputValidation.sanitize(.input(.pointAt(request: Self.req(x: -20, phase: .move)))) != nil)
    }

    @Test("The lock gate refuses clicks, presses and drags, and always lets a release through", arguments: PointAtRequest.Phase.allCases)
    func lockGate(phase: PointAtRequest.Phase) {
        let message = ControlMessage.input(.pointAt(request: Self.req(phase: phase)))
        let locked = LockPolicy.decide(message, state: .screenLocked)
        switch phase {
        case .up, .cancel: #expect(locked == .allow)
        case .click, .down, .move: #expect(locked != .allow)
        }
        #expect(LockPolicy.decide(message, state: .unlocked) == .allow)
    }
}
