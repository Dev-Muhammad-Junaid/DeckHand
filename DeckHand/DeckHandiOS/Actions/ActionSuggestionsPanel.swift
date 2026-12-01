//
//  ActionSuggestionsPanel.swift
//  DeckHandiOS – Actions
//
//  Ready-made Actions on an app's Deck page (08-Deck-Rethink §6): "Actions
//  for Chrome", each with its steps in one line ("⌘L → ⌘C → esc"). Add
//  puts it on the app's page as a key (one undo step); tapping the row
//  runs it once to try it (asking its questions first). Only Actions the
//  deck doesn't have yet are offered, at most three until "Show all".
//  Close hides the panel for that app on this device.
//

import PixelHandCore
import SwiftUI

struct ActionSuggestionsPanel: View {
    let bundleID: String
    let appName: String
    let sender: TrackpadSender
    let apps: [String: InstalledAppInfo]

    @ObservedObject private var store = DeckStore.shared
    @ObservedObject private var deck = DeckSurfaceModel.shared
    @AppStorage("pixelhand.actions.closedApps") private var closedApps = ""
    @State private var showsAll = false

    static let collapsedCount = 3

    private var suggestions: [ActionRecipe] { store.document.actionSuggestions(for: bundleID) }
    private var isClosed: Bool { closedApps.split(separator: ",").contains { $0 == bundleID } }

    var body: some View {
        let all = suggestions
        if !all.isEmpty, !isClosed {
            let shown = showsAll ? all : Array(all.prefix(Self.collapsedCount))
            VStack(alignment: .leading, spacing: PixelHandTheme.Space.sm) {
                header
                ForEach(shown) { recipe in
                    row(recipe)
                }
                if !showsAll && all.count > shown.count {
                    Button("Show all \(all.count)") { showsAll = true }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("ph.actions.showAll")
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PixelHandTheme.raised, in: RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: PixelHandTheme.Radius.card, style: .continuous).strokeBorder(PixelHandTheme.hairline))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Actions for \(appName)")
            .accessibilityIdentifier("ph.actions.suggestions")
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            PHGlyph(glyph: PixelGlyphs.build, pitch: PixelPitch.chip)
                .foregroundStyle(PixelHandTheme.accent)
                .accessibilityHidden(true)
            Text("Actions for \(appName)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PixelHandTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                var set = closedApps.split(separator: ",").map(String.init)
                set.append(bundleID)
                closedApps = set.joined(separator: ",")
            } label: {
                PHGlyph(glyph: PixelGlyphs.close, pitch: PixelPitch.badge, accent: PixelHandTheme.ink3)
                    .foregroundStyle(PixelHandTheme.ink3)
                    .frame(width: PixelHandTheme.ControlHeight.hit, height: PixelHandTheme.ControlHeight.hit)
                    .contentShape(Rectangle())
            }
                .accessibilityIdentifier("ph.actions.suggestions.close")
            .buttonStyle(.plain)
            .accessibilityLabel("Close Actions")
            .padding(.trailing, -8)
        }
    }

    private func row(_ recipe: ActionRecipe) -> some View {
        HStack(spacing: PixelHandTheme.Space.sm) {
            Button {
                tryOnce(recipe)
            } label: {
                HStack(spacing: PixelHandTheme.Space.sm) {
                    PHGlyph(glyph: PixelGlyphs.named(recipe.glyphName) ?? PixelGlyphs.build, pitch: PixelPitch.chip)
                        .foregroundStyle(PixelHandTheme.accent)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(recipe.title)
                            .font(.subheadline)
                            .foregroundStyle(PixelHandTheme.ink)
                            .phLineLimit(1)
                        Text(recipe.stepsLine { apps[$0]?.displayName })
                            .font(.caption.monospaced())
                            .foregroundStyle(PixelHandTheme.ink3)
                            .phLineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: PixelHandTheme.ControlHeight.standard)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(recipe.title)
            .accessibilityValue(recipe.detail)
            .accessibilityHint("Runs it once")
            .accessibilityIdentifier("ph.actions.suggestion")
            Button("Add") {
                GestureHaptic.light.trigger()
                deck.edit { _ = $0.addAction(recipe) }
            }
            .buttonStyle(.ph(.secondary, size: .small))
            .accessibilityLabel("Add \(recipe.title)")
            .accessibilityIdentifier("ph.actions.add")
        }
    }

    private func tryOnce(_ recipe: ActionRecipe) {
        GestureHaptic.light.trigger()
        let sender = sender
        let apps = apps
        Task { @MainActor in
            _ = await ActionRunner.run(
                recipe.action,
                title: recipe.title,
                confirm: false,
                asker: AskMePresenter.shared,
                sender: sender,
                appName: { apps[$0]?.displayName },
                frontApp: TypingTarget.shared.frontApp
            )
        }
    }
}
