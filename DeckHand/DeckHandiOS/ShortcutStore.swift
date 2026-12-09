//
//  ShortcutStore.swift
//  DeckHandiOS
//

import Combine
import Foundation

/// The chips' view of the deck: per-app shortcut bindings (curated presets
/// plus custom and imported ones, minus hidden presets) for the Quick
/// Actions bar and the app shortcuts sheet.
///
/// Since build 32 (`08-Deck-Rethink.md` §2–§3) the strip shows each app's
/// ranked essentials (`stripBindings`), never Mac keys; presses are counted
/// on the device (`ShortcutUsageStore`) and rank what comes first.
///
/// Since Deck 2 (D1) it stores nothing itself. It reads and edits the app
/// pages of `DeckStore`'s document (Core's `DeckDocument+Chips`), and the
/// data it used to keep in `UserDefaults` was migrated there on first
/// launch. Its API is unchanged, so the chip views work as before until the
/// Deck 2 UI replaces them.
@MainActor
final class ShortcutStore: ObservableObject {
    static let shared = ShortcutStore()

    /// Custom and imported bindings per app.
    @Published private(set) var customBindings: [String: [AppShortcutBinding]] = [:]
    /// Hidden curated preset IDs per app.
    @Published private(set) var hiddenCuratedIDs: [String: Set<String>] = [:]

    private let deck: DeckStore
    private let usage: ShortcutUsageStore
    private var observation: AnyCancellable?

    init(deck: DeckStore = .shared, usage: ShortcutUsageStore = .shared) {
        self.deck = deck
        self.usage = usage
        refresh(from: deck.document)
        observation = deck.$document
            .dropFirst()
            .sink { [weak self] document in
                MainActor.assumeIsolated { self?.refresh(from: document) }
            }
    }

    private func refresh(from document: DeckDocument) {
        let custom = document.customChipBindings
        let hidden = document.hiddenCuratedIDsByApp
        if custom != customBindings { customBindings = custom }
        if hidden != hiddenCuratedIDs { hiddenCuratedIDs = hidden }
    }

    // MARK: - Reads

    /// All bindings (curated + custom minus hidden) to show for `bundleID`.
    /// Curated come first, then user-added in insertion order.
    func bindings(for bundleID: String) -> [AppShortcutBinding] {
        deck.document.chipBindings(for: bundleID)
    }

    /// The strip's chips for `bundleID` (`08-Deck-Rethink.md` §2): the
    /// app's ranked essentials, pinned first, at most `limit`, never Mac
    /// or More keys. Short titles.
    func stripBindings(for bundleID: String, appName: String? = nil, limit: Int = ShortcutRanking.stripLimit) -> [AppShortcutBinding] {
        deck.document.stripBindings(for: bundleID, appName: appName, usage: usage.weights(bundleID: bundleID), limit: limit)
    }

    /// The used Actions that lead the strip (08-Deck-Rethink §6).
    func stripActions(for bundleID: String, appName: String? = nil, limit: Int = ShortcutRanking.stripLimit) -> [PixelHandCore.DeckKey] {
        deck.document.stripActions(for: bundleID, appName: appName, usage: usage.weights(bundleID: bundleID), limit: limit)
    }

    /// `bundleID`'s shortcuts on their shelves (page, strip, More).
    func shelves(for bundleID: String, appName: String? = nil) -> ShortcutShelfLayout {
        deck.document.shortcutShelves(for: bundleID, appName: appName, usage: usage.weights(bundleID: bundleID))
    }

    /// Does this app have any visible shortcuts (curated or custom)?
    func hasShortcuts(for bundleID: String) -> Bool {
        !bindings(for: bundleID).isEmpty
    }

    // MARK: - Writes

    func addCustom(_ binding: AppShortcutBinding) {
        deck.update { $0.addChip(binding) }
    }

    func updateCustom(_ binding: AppShortcutBinding) {
        deck.update { $0.updateChip(binding) }
    }

    /// Deletes a custom binding; hides a curated one (curated are immutable so
    /// the user can always get them back by calling `restoreCurated`).
    func delete(_ binding: AppShortcutBinding) {
        deck.update { $0.deleteChip(binding) }
    }

    /// Re-reveals all curated bindings for `bundleID`.
    func restoreCurated(for bundleID: String) {
        deck.update { $0.restoreCurated(for: bundleID) }
    }

    /// Merges AX-discovered bindings into the deck through the shelves
    /// (Core's `importShortcuts`): Mac keys go to the Mac page, once across
    /// apps; the rest land on `bundleID`'s page ranked, and what doesn't
    /// make its 12 is in More. Dedupe is by deterministic `id` (so
    /// re-importing is idempotent) *and* by short title + key combo (so an
    /// imported "File › New Tab ⌘T" doesn't stack on a curated "New Tab ⌘T").
    @discardableResult
    func importBindings(_ incoming: [AppShortcutBinding], for bundleID: String, appName: String? = nil) -> ShortcutImportResult {
        var result = ShortcutImportResult()
        let weights = usage.weights(bundleID: bundleID)
        deck.update { result = $0.importShortcuts(incoming, for: bundleID, appName: appName, usage: weights) }
        return result
    }

    // MARK: - Usage

    /// Counts one press of a chip or deck key, for the ranking. Local only.
    /// Publishes nothing: the strip re-ranks the next time it draws (an app
    /// switch), never under the finger that just pressed.
    func recordPress(bundleID: String, keyID: String) {
        // "Learn from what I use" off (Settings › Deck): nothing is counted.
        guard NowHabitStore.shared.learns else { return }
        usage.record(bundleID: bundleID, keyID: keyID)
        NowHabitStore.shared.recordPress(keyID: keyID, bundleID: bundleID)
    }

    /// `bundleID`'s decayed press counts by key ID (the ⌘K palette's ties).
    func usageWeights(for bundleID: String) -> [String: Double] {
        usage.weights(bundleID: bundleID)
    }
}

/// Local press counts per app per key (`ShortcutUsage`, 14-day half-life),
/// in this device's own defaults: never in the deck document, never synced
/// to the Mac, never logged or put in diagnostics.
@MainActor
final class ShortcutUsageStore {
    static let shared: ShortcutUsageStore = {
        #if DEBUG
        // The store screenshot demo keeps its own counts (StoreDemoLaunch).
        if StoreDemoLaunch.isActive { return ShortcutUsageStore(defaults: StoreDemoLaunch.defaults) }
        #endif
        return ShortcutUsageStore()
    }()

    static let defaultsKey = "shortcutUsage.v1"
    private let defaults: UserDefaults
    private var usage: ShortcutUsage
    private var saveTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loaded = ShortcutUsage.decode(defaults.data(forKey: Self.defaultsKey))
        loaded.prune(at: Date())
        usage = loaded
    }

    func record(bundleID: String, keyID: String, at date: Date = Date()) {
        usage.record(bundleID: bundleID, keyID: keyID, at: date)
        scheduleSave()
    }

    func weights(bundleID: String, at date: Date = Date()) -> [String: Double] {
        usage.weights(bundleID: bundleID, at: date)
    }

    /// Forgets every count (Settings › Reset, tests).
    func removeAll() {
        usage.removeAll()
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    /// Presses come in bursts: write once they settle.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.defaults.set(self.usage.encoded(), forKey: Self.defaultsKey)
        }
    }
}
