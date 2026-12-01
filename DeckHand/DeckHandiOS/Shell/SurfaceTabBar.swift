//
//  SurfaceTabBar.swift
//  DeckHandiOS – Shell
//
//  The glass tab bar: Pointer / Screen / Deck with pixel glyphs at pitch 2.6,
//  plus the Ask circle in the search slot. The selected tab shows by colour
//  and fill only (accent tint on a `fill2` capsule); no dot under it (OR-01). Horizontal at the bottom, or a vertical rail on short, wide
//  windows (iPhone landscape). At AX1+ labels drop and long-press shows the
//  Large Content Viewer.
//
//  Drawn by hand rather than with `TabView` so the tabs carry the pixel
//  glyphs and the layout works the same on iOS 17.4 and 26 (Liquid Glass
//  via `phGlass`). Board: `.sdock`, `.tabs`, `.ask`.
//

import SwiftUI

struct SurfaceTabBar: View {
    @Binding var selection: ControlSurface
    var tabs: [ControlSurface] = ControlSurface.allCases
    var axis: Axis = .horizontal
    /// The keyboard button under Ask: iPhone landscape's rail, where
    /// there's no dock to carry it (`CanvasPlan.railCarriesKeyboard`,
    /// VQ-105). `nil` elsewhere.
    var keyboard: RailKeyboardButton.Config?
    /// Between the tabs, Ask and the keyboard circle (the rail tightens it
    /// on the shortest windows, `CanvasPlan.railSpacing`).
    var spacing: CGFloat = PixelHandTheme.Space.md
    let onAsk: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsLabels: Bool { typeSize.typeBand == .standard && axis == .horizontal }

    var body: some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: spacing))
            : AnyLayout(VStackLayout(spacing: spacing))
        layout {
            layout {
                tabGroup
                askButton
            }
            .phGlassGroup(spacing: spacing)
            // Build 28 bug 2 (VQ-105): the keyboard circle is its own glass,
            // outside the tabs' and Ask's glass container, at its full size
            // and above its neighbours, so nothing covers its hit point.
            if let keyboard {
                RailKeyboardButton(state: keyboard)
                    .fixedSize()
                    .zIndex(1)
            }
        }
    }

    private var tabGroup: some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: 2))
            : AnyLayout(VStackLayout(spacing: 2))
        return layout {
            ForEach(tabs) { surface in
                tabButton(surface)
            }
        }
        .padding(PixelHandTheme.Space.xs)
        .frame(height: axis == .horizontal ? PixelHandTheme.ControlHeight.rail : nil)
        .frame(width: axis == .vertical ? PixelHandTheme.ControlHeight.rail : nil)
        // Build 33 (`test05`, `test16`, `test38`…): plain glass here, not
        // interactive. Interactive glass on the capsule around the tabs
        // took the hit point for itself, so UI tests read every tab as
        // "not hittable" while a finger still worked; the Ask circle,
        // whose glass is its own button's, was always hittable. Each tab
        // still lights its own selected capsule on a press.
        .phGlass(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Surfaces")
    }

    private func tabButton(_ surface: ControlSurface) -> some View {
        let isOn = selection == surface
        return Button {
            // Colour and fill only: the selected capsule fades in place
            // (instant under Reduce Motion); no dot, no sliding marker.
            withAnimation(PixelHandMotion.panelFade(reduceMotion: reduceMotion)) {
                selection = surface
            }
        } label: {
            VStack(spacing: PixelHandTheme.Space.xs) {
                PHGlyph(glyph: surface.glyph, pitch: PixelPitch.tabBar)
                if showsLabels {
                    Text(surface.title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isOn ? PixelHandTheme.accent : PixelHandTheme.ink)
            .frame(maxWidth: axis == .horizontal ? .infinity : nil)
            .frame(width: axis == .vertical ? 54 : nil, height: 54)
            .background {
                if isOn {
                    Capsule()
                        .fill(PixelHandTheme.fill2)
                        .transition(.opacity)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.railTab / 2)
        .accessibilityLabel(surface.title)
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("ph.tab.\(surface.rawValue)")
        .accessibilityShowsLargeContentViewer {
            Label { Text(surface.title) } icon: { PHGlyph(glyph: surface.glyph, pitch: PixelPitch.tabBar) }
        }
    }

    private var askButton: some View {
        Button(action: onAsk) {
            PHGlyph(glyph: PixelGlyphs.ask, pitch: PixelPitch.tabBar)
                .foregroundStyle(PixelHandTheme.ink)
                .frame(width: PixelHandTheme.ControlHeight.rail, height: PixelHandTheme.ControlHeight.rail)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .phGlass(in: Circle(), interactive: true)
        .keyboardShortcut(KeyEquivalent(HeaderAskButton.key), modifiers: .command)
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.rail / 2)
        .accessibilityLabel("Ask")
        .accessibilityIdentifier("ph.tab.ask")
        .accessibilityHint("Type what you want your Mac to do")
        .accessibilityShowsLargeContentViewer {
            Label { Text("Ask") } icon: { PHGlyph(glyph: PixelGlyphs.ask, pitch: PixelPitch.tabBar) }
        }
    }
}

/// The rail's keyboard button (VQ-105): opens and closes the Type panel,
/// like the dock's. A 62 pt glass circle, as Ask above it.
struct RailKeyboardButton: View {
    struct Config {
        var isShown: Bool
        var toggle: () -> Void
    }

    let state: Config

    var body: some View {
        Button {
            state.toggle() // the model plays the tap's haptic
        } label: {
            PHGlyph(glyph: PixelGlyphs.keyboard, pitch: PixelPitch.tabBar)
                .foregroundStyle(state.isShown ? PixelHandTheme.accent : PixelHandTheme.ink)
                .frame(width: PixelHandTheme.ControlHeight.rail, height: PixelHandTheme.ControlHeight.rail)
                .background {
                    if state.isShown { Circle().fill(PixelHandTheme.accentTint) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .phGlass(in: Circle(), interactive: true)
        .frame(width: PixelHandTheme.ControlHeight.rail, height: PixelHandTheme.ControlHeight.rail)
        .contentShape(Circle())
        .phosphorFocusable(cornerRadius: PixelHandTheme.ControlHeight.rail / 2)
        .accessibilityLabel(state.isShown ? "Hide keyboard" : "Show keyboard")
        .accessibilityAddTraits(state.isShown ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("ph.rail.keyboard")
        .accessibilityShowsLargeContentViewer {
            Label { Text("Keyboard") } icon: { PHGlyph(glyph: PixelGlyphs.keyboard, pitch: PixelPitch.tabBar) }
        }
    }
}

private struct TabBarPreview: View {
    @State private var selection = ControlSurface.pointer

    var body: some View {
        VStack(spacing: PixelHandTheme.Space.xl) {
            SurfaceTabBar(selection: $selection) {}
            SurfaceTabBar(selection: $selection, axis: .vertical) {}
        }
        .padding(PixelHandTheme.Space.lg)
        .background(.phCanvas)
    }
}

#Preview("Tab bar") {
    TabBarPreview()
}
