//
//  LoupeTouchSurface.swift
//  DeckHandiOS – Keyboard
//
//  Live sync phase 3 (`LANE-live-sync-loupe.md`): the loupe's touch layer
//  and what it draws.
//
//  - `LoupeTouchSurface`: a plain UIView that reports every touch (id,
//    point in loupe points) to `LoupePointerModel`. Raw touches, not
//    gesture recognizers, so Core's one recognizer (`LoupeTouchGesture`)
//    decides tap vs pan vs hold-then-drag vs pinch with nothing racing it.
//    Pencil counts as a finger.
//  - `LoupePointerOverlay`: the pixel ripple at a tapped point (dot rings,
//    `LoupeRipple`; Reduce Motion: one ring), the lit anchor of an armed
//    hold, and the selection bands while a drag selects
//    (`LoupeSelectionHighlight`). The Mac's own selection follows in the
//    picture a frame later.
//

import SwiftUI
import UIKit

struct LoupeTouchSurface: UIViewRepresentable {
    let model: LoupePointerModel

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.model = model
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.model = model
    }

    static func dismantleUIView(_ view: TouchView, coordinator: ()) {
        view.model?.touchesCancelled()
    }

    final class TouchView: UIView {
        weak var model: LoupePointerModel?
        private var ids: [ObjectIdentifier: Int] = [:]
        private var nextID = 0

        private func id(for touch: UITouch) -> Int {
            let key = ObjectIdentifier(touch)
            if let id = ids[key] { return id }
            nextID += 1
            ids[key] = nextID
            return nextID
        }

        private func point(_ touch: UITouch) -> LoupePoint {
            let p = touch.location(in: self)
            return LoupePoint(x: Double(p.x), y: Double(p.y))
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches { model?.touchBegan(id: id(for: touch), at: point(touch)) }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches { model?.touchMoved(id: id(for: touch), to: point(touch)) }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                model?.touchEnded(id: id(for: touch), at: point(touch))
                ids[ObjectIdentifier(touch)] = nil
            }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches { ids[ObjectIdentifier(touch)] = nil }
            model?.touchesCancelled()
        }
    }
}

/// The ripple, the armed anchor and the selection bands, over the picture.
struct LoupePointerOverlay: View {
    let model: LoupePointerModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.highlightBands.enumerated()), id: \.offset) { _, band in
                Rectangle()
                    .fill(PixelHandTheme.accent.opacity(0.28))
                    .frame(width: CGFloat(band.width), height: CGFloat(band.height))
                    .offset(x: CGFloat(band.x), y: CGFloat(band.y))
            }
            if let anchor = model.anchor {
                anchorMark(at: anchor)
            }
            if let finger = model.dragPoint {
                Rectangle()
                    .fill(PixelHandTheme.accent)
                    .frame(width: 2, height: 18)
                    .position(x: CGFloat(finger.x), y: CGFloat(finger.y))
            }
            if let ripple = model.ripple {
                TimelineView(.animation) { timeline in
                    let elapsed = ProcessInfo.processInfo.systemUptime - ripple.start
                    let rings = LoupeRipple.rings(elapsed: elapsed, reduceMotion: reduceMotion)
                    Canvas { context, _ in
                        let size = LoupeRipple.dotSize
                        for ring in rings {
                            for dot in LoupeRipple.dots(radius: ring.radius) {
                                let rect = CGRect(x: ripple.point.x + dot.x - size / 2, y: ripple.point.y + dot.y - size / 2, width: size, height: size)
                                context.fill(Path(rect), with: .color(PixelHandTheme.Brand.glow.opacity(ring.opacity)))
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// A small square of four dots: the armed hold's anchor.
    private func anchorMark(at p: LoupePoint) -> some View {
        Canvas { context, _ in
            for (dx, dy) in [(-3.0, -3.0), (1.0, -3.0), (-3.0, 1.0), (1.0, 1.0)] {
                context.fill(Path(CGRect(x: p.x + dx, y: p.y + dy, width: 2, height: 2)), with: .color(PixelHandTheme.Brand.glow))
            }
        }
    }
}
