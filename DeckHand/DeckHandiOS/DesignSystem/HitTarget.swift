//
//  HitTarget.swift
//  DeckHandiOS
//
//  Grows a control's tap area to at least 44 × 44 pt around a smaller
//  visual, without changing what it draws or the space it takes (DA-046).
//  The sizes come from `HitTargetPlan` in Core.
//

import SwiftUI

extension View {
    /// Taps land within 44 × 44 pt around a `width` × `height` visual.
    /// `gap` is the space to the nearest neighbour; the tap area stops at
    /// half of it so neighbours never steal each other's taps.
    func phHitTarget(width: CGFloat? = nil, height: CGFloat? = nil, gap: CGFloat? = nil) -> some View {
        func outset(_ side: CGFloat?) -> CGFloat {
            guard let side else { return 0 }
            if let gap { return CGFloat(HitTargetPlan.outset(forVisual: Double(side), gap: Double(gap))) }
            return CGFloat(HitTargetPlan.outset(forVisual: Double(side)))
        }
        return contentShape(OutsetRectangle(dx: outset(width), dy: outset(height)))
    }
}

/// A rectangle grown by `dx` and `dy` on each side, for `contentShape`.
private struct OutsetRectangle: Shape {
    let dx: CGFloat
    let dy: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -dx, dy: -dy))
    }
}
