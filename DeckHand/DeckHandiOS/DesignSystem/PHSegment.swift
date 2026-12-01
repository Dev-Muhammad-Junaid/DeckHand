//
//  PHSegment.swift
//  DeckHandiOS
//
//  The one look of a segmented switch (DA-022), shared by Now | Pages, the
//  right column's Now · Pages · Ask, Send | Inbox and the Type panel's
//  Live | Compose: a `fill` track 36 pt tall, 32 pt segments inside it, the
//  selected one `accent` with `onAccent` text (selection by colour and fill
//  only), a 44 pt tap target and a focus ring that matches the capsule.
//  Each switch keeps its own content and accessibility.
//

import SwiftUI

extension View {
    /// The switch's track: the segments sit 2 pt inside a `fill` capsule,
    /// so the track is `ControlHeight.secondary` (36) tall.
    func phSegmentTrack() -> some View {
        padding((PixelHandTheme.ControlHeight.secondary - PixelHandTheme.ControlHeight.segment) / 2)
            .background(PixelHandTheme.fill, in: Capsule())
    }

    /// One segment's label: 32 pt tall, `accent` with `onAccent` when on,
    /// `ink2` on clear when off, and a 44 pt target.
    func phSegmentLabel(isOn: Bool, horizontalPadding: CGFloat = PixelHandTheme.Space.md, fillsWidth: Bool = false) -> some View {
        foregroundStyle(isOn ? PixelHandTheme.onAccent : PixelHandTheme.ink2)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: PixelHandTheme.ControlHeight.segment)
            .background(Capsule().fill(isOn ? PixelHandTheme.accent : Color.clear))
            .phHitTarget(height: PixelHandTheme.ControlHeight.segment)
    }

    /// The segment button's focus ring, half the segment's height.
    func phSegmentFocus() -> some View {
        phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.segment / 2)
    }
}
