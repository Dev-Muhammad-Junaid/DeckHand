//
//  SettingsDeckSection.swift
//  DeckHandiOS
//
//  Settings › Deck: what the Now page learns (`08-Deck-Rethink.md` §7).
//  "Learn from what I use" (on by default) and "Clear what Pixel Hand
//  learned". Both act on this device only (`NowHabitStore`).
//

import PixelHandCore
import SwiftUI

struct SettingsDeckSection: View {
    @ObservedObject private var habits = NowHabitStore.shared
    @State private var isConfirmingClear = false

    var body: some View {
        Section {
            SettingsToggle(
                NowPageCopy.learnTitle,
                glyph: PixelGlyphs.deck,
                subtitle: NowPageCopy.learnSubtitle,
                isOn: $habits.learns
            )
            .accessibilityIdentifier("ph.settings.deck.learn")
            Button(NowPageCopy.clearTitle, role: .destructive) {
                isConfirmingClear = true
            }
            .accessibilityIdentifier("ph.settings.deck.clear")
            .confirmationDialog(NowPageCopy.clearConfirmTitle, isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button(NowPageCopy.clearButton, role: .destructive) {
                    habits.clearLearned()
                    GestureHaptic.light.trigger()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(NowPageCopy.clearConfirmMessage)
            }
        } header: {
            SettingsSectionHeader("Deck", glyph: PixelGlyphs.deck)
        } footer: {
            Text(NowPageCopy.footer)
        }
    }
}
