//
//  HitTargetPlan.swift
//  PixelHandCore – Design
//
//  Every tap target is at least 44 × 44 pt (`07-Polish-Spec.md` §4), even
//  when what it draws is smaller (DA-046). The app grows the tap area
//  around the visual by `outset`, so the drawing and the layout keep their
//  size.
//

import Foundation

public enum HitTargetPlan {
    /// The minimum side of a tap target.
    public static let minimum: Double = 44

    /// How far to grow a tap area on each side of a visual `side` pt long so
    /// the target reaches `minimum`. Zero when it already does.
    public static func outset(forVisual side: Double) -> Double {
        max(0, (minimum - side) / 2)
    }

    /// The outset that keeps two neighbours `gap` pt apart from overlapping:
    /// the full outset when it fits in half the gap, otherwise half the gap.
    public static func outset(forVisual side: Double, gap: Double) -> Double {
        min(outset(forVisual: side), max(0, gap / 2))
    }

    /// The page a tap at `x` along a row of page dots means: each dot owns
    /// its slot (its width plus the gap after it), so the gaps count too
    /// and a finger can scrub along the row. Clamped to the pages.
    public static func pageIndex(atX x: Double, slotWidth: Double, count: Int) -> Int? {
        guard count > 0, slotWidth > 0 else { return nil }
        let index = Int((x / slotWidth).rounded(.down))
        return min(max(index, 0), count - 1)
    }
}

/// Lines a label may take (DA-041). One-line labels wrap to two at the
/// accessibility sizes (AX1–AX5) instead of truncating, as the Macs sidebar
/// and the Send sheet already do.
public enum AdaptiveLineLimit {
    public static func lines(_ regular: Int, isAccessibilitySize: Bool) -> Int {
        isAccessibilitySize ? max(regular * 2, 2) : regular
    }
}
