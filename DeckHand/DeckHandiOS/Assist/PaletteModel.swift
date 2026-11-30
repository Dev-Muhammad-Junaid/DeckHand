//
//  PaletteModel.swift
//  DeckHandiOS – Assist
//
//  The ⌘K palette's state (08-Deck-Rethink §6): the results list above
//  Ask's field searches deck keys, Actions, the front app's menu commands
//  and Mac keys as you type (Core's `PaletteCatalog` and `PaletteSearch`).
//  A tap runs a row, Return runs the top row, and an empty field shows
//  recent runs. Recents stay on this device (`UserDefaults`), never in
//  the deck document, never synced or logged.
//
//  No SwiftUI here: Linux type-checks it.
//

import Combine
import Foundation
import PixelHandCore

@MainActor
final class PaletteModel: ObservableObject {
    static let shared = PaletteModel()

    static let recentsKey = "pixelhand.palette.recent.v1"

    @Published private(set) var recents: PaletteRecents
    /// The row that is running, while the Mac confirms it.
    @Published private(set) var runningID: String?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.recentsKey).flatMap { try? JSONDecoder().decode(PaletteRecents.self, from: $0) }
        recents = saved ?? PaletteRecents()
    }

    /// Everything the palette can run right now.
    func items(document: DeckDocument, frontBundleID: String?, frontAppName: String?, apps: [InstalledAppInfo]) -> [PaletteItem] {
        let byID = InstalledAppInfo.byBundleID(apps)
        let menu = frontBundleID.map { ShortcutStore.shared.bindings(for: $0) } ?? []
        let usage = frontBundleID.map { ShortcutStore.shared.usageWeights(for: $0) } ?? [:]
        return PaletteCatalog.items(
            document: document,
            frontBundleID: frontBundleID,
            frontAppName: frontAppName,
            menuCommands: menu,
            usage: usage,
            appName: { byID[$0]?.displayName }
        )
    }

    func results(query: String, items: [PaletteItem]) -> [PaletteResult] {
        PaletteSearch.results(query: query, items: items, recents: recents.ids)
    }

    /// Runs `item` (asking or confirming first where it must) and keeps
    /// it in Recent. A press counts for the ranking like a key press.
    func run(_ item: PaletteItem, asker: ActionQuestionAsking, sender: TrackpadSender, apps: [InstalledAppInfo], frontApp: String?) async -> ActionRunner.Outcome {
        runningID = item.id
        defer { runningID = nil }
        let byID = InstalledAppInfo.byBundleID(apps)
        let outcome = await ActionRunner.run(
            item.action,
            title: item.title,
            confirm: item.confirm,
            asker: asker,
            sender: sender,
            appName: { byID[$0]?.displayName },
            frontApp: frontApp
        )
        if case .sent = outcome {
            record(item)
        }
        return outcome
    }

    private func record(_ item: PaletteItem) {
        recents.record(item.id)
        if let data = try? JSONEncoder().encode(recents) { defaults.set(data, forKey: Self.recentsKey) }
        if let bundleID = ActionRunner.usageBundleID(for: item.action) {
            // The key's own ID, as the Deck and the strip count it.
            let prefixes = ["key.", "mac.", "recipe.", "menu.\(bundleID)."]
            let keyID = prefixes.first { item.id.hasPrefix($0) }.map { String(item.id.dropFirst($0.count)) } ?? item.id
            ShortcutStore.shared.recordPress(bundleID: bundleID, keyID: item.id.hasPrefix("recipe.") ? ActionRecipes.keyPrefix + keyID : keyID)
        }
    }

    /// Forget recent runs (Settings could offer it; tests use it).
    func clearRecents() {
        recents = PaletteRecents()
        defaults.removeObject(forKey: Self.recentsKey)
    }
}
