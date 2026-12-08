//
//  LoupeLook.swift
//  PixelHandCore
//
//  The loupe's own pan and zoom, and what it draws for a tap and a drag
//  (live sync phase 3, `LANE-live-sync-loupe.md`).
//
//  - `LoupeLook`: a crop the person chose with a pan or a pinch. It
//    replaces `FocusLoupe`'s automatic crop until the person types
//    somewhere it doesn't show (the caret moves out of it), another field takes
//    the focus, or the loupe closes. Zoom is limited between the whole
//    display and `maxZoom` loupe points per display point; the crop keeps
//    the loupe's aspect and stays inside the display.
//  - `LoupeSelectionHighlight`: the bands drawn while a drag selects, from
//    the anchor to the finger, shaped like a text selection (first line to
//    the right edge, full lines between, last line from the left edge).
//    The Mac's own selection shows in the picture a frame later; this is
//    the immediate echo.
//  - `LoupeRipple`: the pixel ripple at a tapped point: three rings of
//    dots growing and fading over `duration`; with Reduce Motion one ring
//    that appears and goes.
//

import Foundation

// MARK: - Pan and zoom

public enum LoupeLook {
    /// The most the loupe magnifies (loupe points per display point).
    public static let maxZoom: Double = 8

    /// `crop` with its content moved by a finger travel of `dx`, `dy` loupe
    /// points (the picture follows the finger), kept inside the display.
    public static func panned(_ crop: LoupeRect, dx: Double, dy: Double, loupeWidth: Double, loupeHeight: Double) -> LoupeRect {
        guard loupeWidth > 0, loupeHeight > 0 else { return crop }
        var next = crop
        next.x -= dx / loupeWidth * crop.width
        next.y -= dy / loupeHeight * crop.height
        return inside(next)
    }

    /// `crop` zoomed by `scale` (> 1 magnifies) around `anchor` (loupe
    /// points), which keeps the same content under it, then panned by
    /// `dx`, `dy`. The zoom stays between fitting the display and
    /// `maxZoom`.
    public static func zoomed(_ crop: LoupeRect, scale: Double, anchor: LoupePoint, dx: Double = 0, dy: Double = 0,
                              loupeWidth: Double, loupeHeight: Double, displayWidth: Double, displayHeight: Double) -> LoupeRect {
        guard scale.isFinite, scale > 0, loupeWidth > 0, loupeHeight > 0, displayWidth > 0, displayHeight > 0,
              crop.width > 0, crop.height > 0 else { return crop }
        let aspect = crop.height / crop.width
        // Narrowest: maxZoom. Widest: the whole display on the limiting axis.
        let minWidth = loupeWidth / maxZoom / displayWidth
        let maxWidth = min(1, 1 / max(aspect, 1e-9))
        let width = min(max(crop.width / scale, min(minWidth, maxWidth)), maxWidth)
        let height = width * aspect
        let fx = anchor.x / loupeWidth, fy = anchor.y / loupeHeight
        let ax = crop.x + fx * crop.width, ay = crop.y + fy * crop.height
        var next = LoupeRect(x: ax - fx * width, y: ay - fy * height, width: width, height: height)
        next = inside(next)
        return panned(next, dx: dx, dy: dy, loupeWidth: loupeWidth, loupeHeight: loupeHeight)
    }

    /// The zoom (loupe points per display point) a crop gives.
    public static func zoom(of crop: LoupeRect, loupeWidth: Double, displayWidth: Double) -> Double {
        guard crop.width > 0, displayWidth > 0 else { return 0 }
        return loupeWidth / (crop.width * displayWidth)
    }

    /// Whether a chosen crop gives way to the automatic one: the field
    /// changed (another field, another display), or the caret (normalized)
    /// moved since the crop was chosen (`caretWhenChosen`) and is now
    /// outside it: the person typed or clicked somewhere the loupe doesn't
    /// show. A caret that merely sits outside (the person panned away to
    /// look) keeps the chosen crop.
    public static func releases(_ chosen: LoupeRect, caret: LoupeRect?, caretWhenChosen: LoupeRect?, fieldChanged: Bool, tolerance: Double = 1e-4) -> Bool {
        if fieldChanged { return true }
        guard let caret else { return false }
        if let before = caretWhenChosen,
           abs(before.x - caret.x) <= tolerance, abs(before.y - caret.y) <= tolerance { return false }
        let cx = caret.x + caret.width / 2, cy = caret.y + caret.height / 2
        return cx < chosen.x || cy < chosen.y || cx > chosen.x + chosen.width || cy > chosen.y + chosen.height
    }

    /// Whether two snapshots are the same field (same display, same app,
    /// the field's frame within `tolerance` points; a growing text area
    /// keeps its origin).
    public static func sameField(_ a: FocusedFieldSnapshot?, _ b: FocusedFieldSnapshot?, tolerance: Double = 2) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        guard a.displayID == b.displayID, a.app == b.app, a.source == b.source else { return false }
        switch (a.field, b.field) {
        case (nil, nil): return true
        case let (fa?, fb?): return abs(fa.x - fb.x) <= tolerance && abs(fa.y - fb.y) <= tolerance
        default: return false
        }
    }

    /// `rect` kept inside 0…1 (shrunk to fit first).
    static func inside(_ rect: LoupeRect) -> LoupeRect {
        var r = rect
        // VG-049 (build 37): a crop wider or taller than the display
        // shrinks on both axes, keeping the loupe's aspect, so the picture
        // still fills the loupe; trimming one axis alone left an empty
        // dark band past the picture's edge after a pan.
        let over = max(r.width, r.height)
        if over > 1, over.isFinite {
            r.width /= over
            r.height /= over
        }
        r.width = min(r.width, 1)
        r.height = min(r.height, 1)
        r.x = min(max(0, r.x), 1 - r.width)
        r.y = min(max(0, r.y), 1 - r.height)
        return r
    }
}

// MARK: - Selection highlight

/// A rect in loupe points.
public struct LoupeBand: Sendable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum LoupeSelectionHighlight {
    /// The line height used when the Mac gave no caret: a 13 pt line.
    public static let fallbackLineHeight: Double = 16

    /// The bands from `anchor` to `point` in a loupe `width` wide, for
    /// lines `lineHeight` loupe points tall (the caret's height × zoom).
    /// One band when both are on the same line; otherwise the first line
    /// from the anchor to the right edge, whole lines between, and the
    /// last line from the left edge to the finger. Direction doesn't
    /// matter (a drag up or left gives the same shape).
    public static func bands(from anchor: LoupePoint, to point: LoupePoint, width: Double, lineHeight: Double) -> [LoupeBand] {
        let line = lineHeight.isFinite && lineHeight > 1 ? lineHeight : fallbackLineHeight
        guard width > 0 else { return [] }
        // Order so `a` is the earlier point in reading order.
        let sameLine = abs(point.y - anchor.y) < line / 2
        let (a, b): (LoupePoint, LoupePoint)
        if sameLine {
            (a, b) = anchor.x <= point.x ? (anchor, point) : (point, anchor)
        } else {
            (a, b) = anchor.y < point.y ? (anchor, point) : (point, anchor)
        }
        let top = a.y - line / 2
        if sameLine {
            return [LoupeBand(x: a.x, y: top, width: max(1, b.x - a.x), height: line)]
        }
        let lastTop = b.y - line / 2
        var bands = [LoupeBand(x: a.x, y: top, width: max(1, width - a.x), height: line)]
        let middle = lastTop - (top + line)
        if middle > 0.5 {
            bands.append(LoupeBand(x: 0, y: top + line, width: width, height: middle))
        }
        bands.append(LoupeBand(x: 0, y: lastTop, width: max(1, b.x), height: line))
        return bands
    }
}

// MARK: - Ripple

public enum LoupeRipple {
    /// How long a ripple lasts.
    public static let duration: TimeInterval = 0.45
    /// With Reduce Motion: one ring, shown this long.
    public static let reducedDuration: TimeInterval = 0.2
    /// The rings' largest radius (loupe points).
    public static let maxRadius: Double = 22
    /// Dots on a ring's circumference: one per `dotPitch` points.
    public static let dotPitch: Double = 4
    /// Dot size (points), the pixel identity's 2 pt dot.
    public static let dotSize: Double = 2

    public struct Ring: Sendable, Hashable {
        public var radius: Double
        public var opacity: Double
    }

    /// The rings at `elapsed` seconds; empty once it's over.
    public static func rings(elapsed: TimeInterval, reduceMotion: Bool) -> [Ring] {
        if reduceMotion {
            guard elapsed >= 0, elapsed < reducedDuration else { return [] }
            return [Ring(radius: maxRadius * 0.6, opacity: 0.9)]
        }
        guard elapsed >= 0, elapsed < duration else { return [] }
        let t = elapsed / duration
        return (0..<3).compactMap { i in
            // Each ring starts a sixth later and grows over the rest.
            let start = Double(i) / 6
            guard t >= start else { return nil }
            let p = (t - start) / (1 - start)
            let radius = 4 + (maxRadius - 4) * p
            let opacity = max(0, 1 - p) * (1 - Double(i) * 0.25)
            return opacity > 0.01 ? Ring(radius: radius, opacity: opacity) : nil
        }
    }

    /// The dot centres of a ring of `radius` around (0, 0).
    public static func dots(radius: Double) -> [LoupePoint] {
        guard radius > 0 else { return [LoupePoint(x: 0, y: 0)] }
        let count = max(6, Int((2 * Double.pi * radius / dotPitch).rounded()))
        return (0..<count).map { i in
            let a = Double(i) / Double(count) * 2 * Double.pi
            // Snapped to the 1 pt grid, so the dots read as pixels.
            return LoupePoint(x: (cos(a) * radius).rounded(), y: (sin(a) * radius).rounded())
        }
    }
}
