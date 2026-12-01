//
//  RightColumnChrome.swift
//  DeckHandiOS – Shell
//
//  The right column's own controls (OR-06): the Deck | Ask switch with the
//  collapse button beside it (portrait only since layout A), and the edge
//  handle shared by both sides of the landscape window (`EdgeHandle`,
//  `08-Deck-Rethink.md` §8). The rules (which arrangements have the column, which can
//  collapse it, the per-arrangement memory) are `RightColumnPlan` and
//  `RightColumnMemory` in Core; the shell lays these out.
//
//  The switch shows its selection by colour and fill only: no dot, no bar
//  under the selected half, nothing that slides. Panels fade (180 ms
//  ease-out); under Reduce Motion they change at once.
//

import PixelHandCore
import SwiftUI

/// Now · Pages · Ask (`08-Deck-Rethink.md` §7: Now and Pages both show
/// the column's Deck mode, Pages being the Deck as it was), then the
/// collapse button where the arrangement allows it (portrait). In
/// landscape (`swipeCloses`) the row has no button: swiping it toward the
/// trailing edge collapses the column, and VoiceOver gets "Hide the
/// column" on each segment (layout A). The segments' capsule keeps the old
/// `ph.column.deck` ID as a container, so tapping it lands on Pages.
struct RightColumnSwitch: View {
    @Binding var mode: RightColumnMode
    @Binding var deckTab: DeckTab
    let canCollapse: Bool
    var swipeCloses = false
    let onCollapse: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            HStack(spacing: 2) {
                ForEach(DeckColumnTab.allCases, id: \.self) { item in
                    segment(item)
                }
            }
            .padding(2)
            .background(PixelHandTheme.fill, in: Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ph.column.deck")
            .frame(maxWidth: .infinity, alignment: .leading)

            if canCollapse {
                GlassCircleButton(
                    glyph: PixelGlyphs.sidebar,
                    label: "Hide the column",
                    size: PixelHandTheme.ControlHeight.secondary,
                    action: onCollapse
                )
                .accessibilityIdentifier("ph.column.collapse")
            }
        }
        .frame(minHeight: PixelHandTheme.ControlHeight.secondary)
        .contentShape(Rectangle())
        .edgeSwipeOut(.trailing, isEnabled: swipeCloses, announces: false, onClose: onCollapse)
    }

    private var selected: DeckColumnTab {
        DeckColumnTab(mode: mode, deckTab: deckTab)
    }

    private func segment(_ item: DeckColumnTab) -> some View {
        let isSelected = selected == item
        return Button {
            guard selected != item else { return }
            GestureHaptic.selection.trigger()
            if let tab = item.deckTab { deckTab = tab }
            mode = item.mode
        } label: {
            HStack(spacing: PixelHandTheme.Space.xs) {
                PHGlyph(glyph: Self.glyph(item), pitch: PixelPitch.chip, stepsWithType: true)
                // VQ-087: glyphs only at AX3+; the Large Content Viewer
                // shows the word.
                if RightColumnMode.switchShowsTitles(band: typeSize.typeBand) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .foregroundStyle(isSelected ? PixelHandTheme.onAccent : PixelHandTheme.ink2)
            .padding(.horizontal, PixelHandTheme.Space.sm)
            .frame(maxWidth: .infinity, minHeight: PixelHandTheme.ControlHeight.segment)
            .background(
                Capsule().fill(isSelected ? PixelHandTheme.accent : Color.clear)
            )
            .phHitTarget(height: PixelHandTheme.ControlHeight.segment) // 44 pt target (DA-046)
        }
        .buttonStyle(.plain)
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.segment / 2)
        .accessibilityShowsLargeContentViewer {
            Text(item.title)
        }
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(item.identifier)
        .modifier(CloseColumnAction(isEnabled: swipeCloses, onClose: onCollapse))
    }

    static func glyph(_ item: DeckColumnTab) -> GlyphBitmap {
        switch item {
        case .now: PixelGlyphs.wake
        case .pages: PixelGlyphs.deck
        case .ask: PixelGlyphs.ask
        }
    }
}

/// One edge handle (layout A, `08-Deck-Rethink.md` §8), the same on both
/// sides of the iPad landscape window: a thin accent bar centred on the
/// edge with a 44 pt touch target. Tap it, or swipe in from it, to open the
/// panel on its side (the Macs sidebar on the leading edge, the right
/// column on the trailing edge). The open panel closes by swiping it back
/// out (`EdgeSwipeOut`). The rules are `EdgeHandlePlan` in Core.
///
/// Contrast (OT-4): the bar is `accent` on the canvas, 3:1 or better in
/// light, dark and high contrast (`ContrastAudit.rightColumnHandle`).
struct EdgeHandle: View {
    let side: EdgeSide
    let onOpen: () -> Void

    var body: some View {
        Button(action: open) {
            Capsule()
                .fill(PixelHandTheme.accent)
                .frame(width: CGFloat(EdgeHandlePlan.barWidth), height: CGFloat(EdgeHandlePlan.barHeight))
                .frame(width: CGFloat(EdgeHandlePlan.hitWidth), height: CGFloat(EdgeHandlePlan.hitHeight))
                .contentShape(Rectangle())
        }
        .buttonStyle(ChipPressStyle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onEnded { value in
                    if EdgeHandlePlan.action(
                        side: side,
                        translationX: Double(value.translation.width),
                        translationY: Double(value.translation.height),
                        isOpen: false
                    ) == .open {
                        open()
                    }
                }
        )
        .phosphorFocusable(cornerRadius: CGFloat(EdgeHandlePlan.barWidth) / 2)
        .accessibilityLabel(EdgeHandlePlan.label(side))
        .accessibilityIdentifier(EdgeHandlePlan.identifier(side))
    }

    private func open() {
        GestureHaptic.light.trigger()
        onOpen()
    }
}

/// The open panel's way back out: a sideways swipe toward its edge closes
/// it (`EdgeHandlePlan.action`), and VoiceOver gets a named action that
/// does the same.
struct EdgeSwipeOut: ViewModifier {
    let side: EdgeSide
    let isEnabled: Bool
    /// Adds the VoiceOver action here (off where the caller puts it on
    /// its own elements).
    var announces = true
    let onClose: () -> Void

    func body(content: Content) -> some View {
        if isEnabled && announces {
            swipe(content)
                .accessibilityAction(named: Text(EdgeHandlePlan.closeActionName(side))) {
                    onClose()
                }
        } else if isEnabled {
            swipe(content)
        } else {
            content
        }
    }

    private func swipe(_ content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 16)
                    .onEnded { value in
                        if EdgeHandlePlan.action(
                            side: side,
                            translationX: Double(value.translation.width),
                            translationY: Double(value.translation.height),
                            isOpen: true
                        ) == .close {
                            GestureHaptic.light.trigger()
                            onClose()
                        }
                    }
            )
    }
}

/// VoiceOver's "Hide the column" on the column's own controls.
private struct CloseColumnAction: ViewModifier {
    let isEnabled: Bool
    let onClose: () -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content.accessibilityAction(named: Text(EdgeHandlePlan.closeActionName(.trailing)), onClose)
        } else {
            content
        }
    }
}

extension View {
    /// Swiping this open panel toward `side`'s edge closes it.
    func edgeSwipeOut(_ side: EdgeSide, isEnabled: Bool = true, announces: Bool = true, onClose: @escaping () -> Void) -> some View {
        modifier(EdgeSwipeOut(side: side, isEnabled: isEnabled, announces: announces, onClose: onClose))
    }
}

/// Portrait's bottom-right button while the column beside the pad is
/// collapsed: it brings the column back (portrait has no edge handles).
/// The same glass circle and spot as the Ask circle it stands in for.
struct ShowColumnCircleButton: View {
    let mode: RightColumnMode
    var size: CGFloat = PixelHandTheme.ControlHeight.dock
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PHGlyph(glyph: PixelGlyphs.sidebar, pitch: PixelPitch.tabBar)
                .foregroundStyle(PixelHandTheme.ink)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .phGlass(in: Circle(), interactive: true)
        .phosphorFocusable(cornerRadius: size / 2)
        .accessibilityLabel(mode == .ask ? "Show Ask" : "Show the deck")
        .accessibilityHint("Opens the column beside the pad")
        .accessibilityIdentifier("ph.column.expand")
    }
}

extension Animation {
    /// Panels and status rows: a 180 ms ease-out fade, or no animation
    /// under Reduce Motion (the owner's motion rule).
    static func phPanelFade(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.18)
    }
}
