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
        // Build 36 (`test57`, `test47`, `test16`, iPhone): every tab was
        // "there but not hittable" for XCTest (and so for any accessibility
        // hit test: Full Keyboard Access, Voice Control), while Ask beside
        // them always was. Build 33 took `.interactive()` off this glass;
        // that wasn't enough. What only the tabs had: inside the glass
        // group (`phGlassGroup`) they were several buttons forming one
        // glass's *content*, so a hit test at a tab could resolve to that
        // glass (the group, an ancestor, which XCTest doesn't count). Ask
        // is a single button that is its own glass's content, so whatever
        // the hit lands on is Ask. The capsule's "Surfaces" label is gone
        // too, so the group can't stand in for a tab either.
        // Now the glass is a shape behind the tabs, and the tabs are plain
        // buttons above it. The capsule still groups them for VoiceOver
        // (`.contain`; each tab says its name and whether it is selected).
        // Build 38 (VG-003): that wasn't enough either. The glass group
        // was a `GlassEffectContainer`, which draws all its glass in one
        // layer above everything else in it: the capsule covered the tabs
        // (their labels washed out, almost invisible in dark), and the
        // tabs' glass merged with Ask's interactive glass beside it, so
        // the hit test at a tab answered Ask's glass. `phGlassGroup` no
        // longer makes a container (see `PHGlass.swift`): the capsule is
        // drawn behind the tabs, and each tab is the top of its own hit
        // test. The capsule and Ask's circle no longer morph together.
        .background {
            Capsule()
                .fill(Color.clear)
                .phGlass(in: Capsule())
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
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
