//
//  ControlBadge.swift
//  DeckHandiOS – Design system
//
//  Badges on controls: the unseen dot, the Pro lock, the PRO label, counts
//  and live dots (owner testing, build 27, OT-14). One rule for all of
//  them: a badge is drawn in an overlay *above* the control's glass,
//  outside its clip shape, never clipped, at Core's frame on the 4 pt grid
//  (`ControlBadgePlacement`).
//
//  Each badge is its control's own overlay, drawn last with `zIndex` 1, so
//  it sits above the control's glass and above its neighbours.
//
//  Build 39 (VG-003, `test57`, `test47`, `test70`, `test37`, `test58`): until
//  now a glass group (`phGlassGroup`) drew its controls' badges in one
//  overlay above the whole group (a `GeometryReader` in
//  `overlayPreferenceValue`), because a `GlassEffectContainer` used to
//  render all the group's glass above a plain overlay. Build 38 dropped the
//  container, so the layer had no reason left, and it was the bar-sized
//  layer on top of the tab bar: the walks launch with `-qa.exposeBadges
//  YES`, which also took the layer's `accessibilityHidden` off, so the
//  layer became an unlabelled `Other` with the bar's frame (16, 778,
//  370 × 62 in portrait; 62 × 192 in the rail, the tabs and Ask without
//  the keyboard circle) above every tab and Ask. XCTest's hit test
//  answered that layer; a finger still reached the tab under it. Rule
//  (`07-Polish-Spec.md`, "Layering over controls"): nothing is drawn
//  above a group of controls; a badge belongs to its own control.
//

import PixelHandCore
import SwiftUI

/// Where a badge sits on its control.
struct ControlBadgeStyle: Equatable {
    var shape: ControlBadgePlacement.Shape
    var corner: ControlBadgePlacement.Corner = .topTrailing
    var anchor: ControlBadgePlacement.Anchor = .rim

    /// On a header or toolbar glass circle, straddling its rim.
    static func circle(_ corner: ControlBadgePlacement.Corner = .topTrailing) -> ControlBadgeStyle {
        .init(shape: .circle, corner: corner, anchor: .rim)
    }

    /// On a glass pill or chip, straddling its rounded end.
    static func capsule(_ corner: ControlBadgePlacement.Corner = .topTrailing) -> ControlBadgeStyle {
        .init(shape: .capsule, corner: corner, anchor: .rim)
    }

    /// Inside a tile's corner (a Mac tile in a card), so it never covers
    /// the name beside it.
    static func inset(_ distance: Double = 4, corner: ControlBadgePlacement.Corner = .topTrailing, radius: Double = Double(PixelHandTheme.Radius.chip)) -> ControlBadgeStyle {
        .init(shape: .roundedRect(radius: radius), corner: corner, anchor: .inset(distance))
    }
}

/// A badge's face, at its Core size.
struct ControlBadgeView: View {
    let kind: ControlBadgeKind

    /// The UI walks launch with `-qa.exposeBadges YES` to find badges
    /// (`ph.badge.<kind>`) and check them on screen (`test25`). Otherwise a
    /// badge is hidden from VoiceOver: its control says what it means.
    static let exposedForQA = UserDefaults.standard.bool(forKey: "qa.exposeBadges")

    var body: some View {
        let sized = face
            .frame(width: CGFloat(kind.size.width), height: CGFloat(kind.size.height))
            .allowsHitTesting(false)
        if Self.exposedForQA {
            sized
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Badge")
                .accessibilityIdentifier("ph.badge.\(kind.qaName)")
        } else {
            sized.accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var face: some View {
        switch kind {
        case .dot:
            // The app's one kind of dot: a rounded square
            // (`06-Pixel-Identity.md` §0), ringed in the canvas colour so
            // it reads on glass and on the picture.
            RoundedRectangle(cornerRadius: 2.4, style: .continuous)
                .fill(PixelHandTheme.accent)
                .overlay(
                    RoundedRectangle(cornerRadius: 2.4, style: .continuous)
                        .strokeBorder(PixelHandTheme.canvas, lineWidth: 1)
                )
        case .live:
            LivePixel(color: PixelHandTheme.Brand.mint, size: 8)
                .padding(2)
                .background(PixelHandTheme.canvas, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        case .needsYou:
            StatusPixel(state: .needsYou, size: 8)
                .padding(2)
                .background(PixelHandTheme.canvas, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        case .offLight:
            StatusPixel(state: .off, size: 8)
                .padding(2)
                .background(PixelHandTheme.canvas, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        case .proLock:
            ProLockBadge()
        case .proLockSmall:
            ProLockBadge(side: 16)
        case .proLabel:
            ProBadge()
        case let .count(value):
            DotMatrixText(ControlBadgeKind.countText(value), pitch: 1.4, label: "\(value)", glows: false)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PixelHandTheme.accent, in: Capsule())
        }
    }
}

private struct ControlBadgeModifier: ViewModifier {
    let kind: ControlBadgeKind?
    let style: ControlBadgeStyle
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        if let kind {
            content
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .overlay(alignment: .topLeading) {
                    let frame = ControlBadgeLayout.frame(kind, in: size, style: style)
                    ControlBadgeView(kind: kind)
                        .offset(x: frame.minX, y: frame.minY)
                }
                .zIndex(1)
        } else {
            content
        }
    }
}

extension ControlBadgeKind {
    /// The badge's name in `ph.badge.<name>`.
    var qaName: String {
        switch self {
        case .dot: "dot"
        case .live: "live"
        case .needsYou: "needsYou"
        case .offLight: "offLight"
        case .proLock: "proLock"
        case .proLockSmall: "proLockSmall"
        case .proLabel: "proLabel"
        case .count: "count"
        }
    }
}

enum ControlBadgeLayout {
    static func frame(_ kind: ControlBadgeKind, in size: CGSize, style: ControlBadgeStyle) -> CGRect {
        let f = ControlBadgePlacement.frame(
            kind,
            control: .init(width: Double(size.width), height: Double(size.height)),
            shape: style.shape,
            corner: style.corner,
            anchor: style.anchor
        )
        return CGRect(x: f.x, y: f.y, width: f.width, height: f.height)
    }
}

extension View {
    /// A badge on this control, above its glass and outside its clip
    /// shape, at Core's frame (OT-14). `nil` shows none. Put it on the
    /// control's own frame (the glass circle, the tile), after its glass.
    func controlBadge(_ kind: ControlBadgeKind?, style: ControlBadgeStyle) -> some View {
        modifier(ControlBadgeModifier(kind: kind, style: style))
    }
}
