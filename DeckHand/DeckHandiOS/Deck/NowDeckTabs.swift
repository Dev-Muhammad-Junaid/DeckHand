//
//  NowDeckTabs.swift
//  DeckHandiOS – Deck
//
//  The Deck's two tabs (`08-Deck-Rethink.md` §7): Now, the adaptive first
//  page, and Pages, the Deck as it was. In the right column the column's
//  own switch reads Now · Pages · Ask (`RightColumnSwitch`); where the Deck
//  is a whole surface (iPhone, iPad portrait's Deck tab, iPhone landscape)
//  a small Now | Pages switch sits above it. Now is the default
//  everywhere. Selection shows by colour and fill only; the content
//  changes at once, with no motion.
//

import PixelHandCore
import SwiftUI

/// Now or Pages, by `tab`.
struct DeckTabContent: View {
    let session: ControlSessionModel
    let sender: TrackpadSender
    let tab: DeckTab
    /// Switches to Pages (Now's empty state, VG-014).
    var onOpenPages: (() -> Void)?

    var body: some View {
        switch tab {
        case .now:
            NowPageView(session: session, sender: sender, onOpenPages: onOpenPages)
        case .pages:
            DeckSurface(session: session, sender: sender)
        }
    }
}

/// The Deck surface with its own Now | Pages switch on top.
struct DeckTabbedSurface: View {
    let session: ControlSessionModel
    let sender: TrackpadSender
    @Binding var tab: DeckTab

    var body: some View {
        VStack(spacing: PixelHandTheme.Space.sm) {
            DeckTabSwitch(tab: $tab)
                // VG-031: the floating screen tile keeps clear of Now | Pages.
                .mirrorTileKeepOut(.deckTabs, owner: sender)
            DeckTabContent(session: session, sender: sender, tab: tab, onOpenPages: { tab = .pages })
        }
    }
}

/// Now | Pages: a compact capsule switch like the column's.
struct DeckTabSwitch: View {
    @Binding var tab: DeckTab

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DeckTab.allCases, id: \.self) { item in
                segment(item)
            }
        }
        .phSegmentTrack()
        .frame(maxWidth: 280)
        .frame(maxWidth: .infinity)
    }

    private func segment(_ item: DeckTab) -> some View {
        let isSelected = tab == item
        return Button {
            guard tab != item else { return }
            GestureHaptic.selection.trigger()
            tab = item
        } label: {
            HStack(spacing: PixelHandTheme.Space.xs) {
                PHGlyph(glyph: item == .now ? PixelGlyphs.wake : PixelGlyphs.deck, pitch: PixelPitch.chip, stepsWithType: true)
                if RightColumnMode.switchShowsTitles(band: typeSize.typeBand) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .phSegmentLabel(isOn: isSelected, horizontalPadding: PixelHandTheme.Space.md, fillsWidth: true)
        }
        .buttonStyle(.plain)
        .phSegmentFocus()
        .accessibilityShowsLargeContentViewer {
            Text(item.title)
        }
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(item.identifier)
    }
}
