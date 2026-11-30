//
//  DeckEssentials.swift
//  PixelHandCore
//
//  An app's shortcuts sorted onto shelves (`08-Deck-Rethink.md` §2–§3):
//  the strip's chips (at most 6), the app page's keys (at most 12), More
//  (the rest, in the Shortcuts sheet) and the Mac group's page. Ranked by
//  `DeckSuggestionRanker.essentialScore`: local usage first, then the
//  tables. Pinned keys always come first, and a pinned or hand-made key is
//  never hidden or moved.
//
//  Also the filtered import (§1, §2): menu shortcuts go through the
//  shelves, so Mac keys land on the Mac page once, and the import says how
//  many went to the app and how many to More.
//

import Foundation

/// One shortcut on an app's shelves.
public struct RankedShortcut: Sendable, Equatable, Identifiable {
    /// The key as stored (or a curated preset's key).
    public var key: DeckKey
    /// Its face: short title, caption when needed, category glyph.
    public var label: ShortcutLabel
    /// `.stored` or `.curated`.
    public var source: DeckShownKey.Source
    public var shelf: ShortcutShelf
    public var score: Double
    /// Pinned to the first row, or made by the user: never hidden.
    public var isProtected: Bool

    public var id: String { key.id }

    /// The key with its short title as the label, for drawing.
    public var displayKey: DeckKey {
        var copy = key
        copy.appearance.label = String(label.title.prefix(DeckValidation.maxLabelLength))
        return copy
    }

    /// The chip this shortcut shows as on `bundleID`'s strip (short title,
    /// menu kept as the category), or `nil` for a key a chip can't run.
    public func chipBinding(for bundleID: String) -> AppShortcutBinding? {
        guard let binding = key.chipBinding(for: bundleID) else { return nil }
        return AppShortcutBinding(
            id: binding.id,
            bundleID: bundleID,
            displayName: label.title,
            keys: binding.keys,
            sfSymbol: binding.sfSymbol,
            isCurated: source == .curated,
            category: binding.category ?? label.caption
        )
    }
}

/// An app's shortcuts split onto the shelves.
public struct ShortcutShelfLayout: Sendable, Equatable {
    /// Everything, best first (pinned first).
    public var ranked: [RankedShortcut]
    /// The app page's keys (≤ `ShortcutRanking.pageLimit`, plus any
    /// pinned or hand-made keys beyond it), best first.
    public var page: [RankedShortcut]
    /// The strip's chips, best first (≤ `ShortcutRanking.stripLimit`; no
    /// Mac keys).
    public var strip: [RankedShortcut]
    /// The rest: in the Shortcuts sheet, not on the page or the strip.
    public var more: [RankedShortcut]
    /// Used Actions that lead the strip, before `strip`'s chips (§6,
    /// `ActionRanking.stripLimit`); they take chip places.
    public var stripActions: [RankedShortcut] = []
}

public enum ShortcutRanking {
    /// The strip's chips (`ContextStripPlan.maxChips`).
    public static let stripLimit = 6
    /// The app page's keys.
    public static let pageLimit = 12

    /// A key the user made: not imported from the menus, not kept from
    /// Suggest, not a curated preset.
    public static func isHandMade(_ key: DeckKey) -> Bool {
        key.category == nil
            && !key.label.contains(" › ")
            && !key.id.hasPrefix("imported.")
            && !key.id.hasPrefix("curated.")
    }

    /// Pinned to the first row, or hand-made: never moved or hidden.
    public static func isProtected(_ key: DeckKey) -> Bool {
        key.pinnedToFirstRow || isHandMade(key)
    }

    /// The chord a key presses, if it is a keyboard shortcut.
    static func chord(of key: DeckKey) -> [String]? {
        DeckSuggestionRanker.chordKeys(of: key.action)
    }
}

extension DeckDocument {
    // MARK: Names

    /// The app's name as this deck knows it: its page's title.
    public func appName(for bundleID: String) -> String? {
        guard let title = appPage(for: bundleID)?.title, !title.isEmpty else { return nil }
        return title
    }

    /// Titles and chords that 3+ apps' pages share (`ShortcutShelves`),
    /// counting `extra` as `extraBundleID`'s shortcuts too.
    public func genericShortcutFingerprints(adding extra: [AppShortcutBinding] = [], for extraBundleID: String? = nil) -> Set<String> {
        var apps: [String: (name: String?, bindings: [AppShortcutBinding])] = [:]
        for page in pages {
            guard let bundleID = page.appBundleID else { continue }
            let bindings = page.keys.compactMap { $0.chipBinding(for: bundleID) }
            apps[bundleID] = (appName(for: bundleID), bindings)
        }
        if let extraBundleID, !extra.isEmpty {
            let existing = apps[extraBundleID] ?? (appName(for: extraBundleID), [])
            apps[extraBundleID] = (existing.name, existing.bindings + extra.filter { $0.bundleID == extraBundleID })
        }
        return ShortcutShelves.genericFingerprints(apps)
    }

    // MARK: Shelves

    /// `bundleID`'s shortcuts on their shelves. `usage` is each key's
    /// decayed press count (`ShortcutUsage.weights`); `appName` strips the
    /// app's name from titles (the page title when `nil`).
    public func shortcutShelves(
        for bundleID: String,
        appName: String? = nil,
        usage: [String: Double] = [:],
        generic: Set<String>? = nil,
        stripLimit: Int = ShortcutRanking.stripLimit,
        pageLimit: Int = ShortcutRanking.pageLimit
    ) -> ShortcutShelfLayout {
        let name = appName ?? self.appName(for: bundleID)
        let generic = generic ?? genericShortcutFingerprints()
        let page = appPage(for: bundleID)
        let hidden = Set(page?.hiddenCuratedIDs ?? [])
        let stored = page?.keys ?? []
        let storedIDs = Set(stored.map(\.id))
        let curated = CuratedShortcuts.bindings(for: bundleID)
            .filter { !hidden.contains($0.id) && !storedIDs.contains($0.id) }
            .map { (DeckKey(binding: $0), DeckShownKey.Source.curated) }
        let candidates = curated + stored.map { ($0, DeckShownKey.Source.stored) }

        let labels = ShortcutLabel.labels(
            for: candidates.map { (displayName: $0.0.label, menu: $0.0.category) },
            appName: name
        )
        var ranked: [(index: Int, item: RankedShortcut)] = []
        for (index, (key, source)) in candidates.enumerated() {
            let label = labels[index]
            let isProtected = ShortcutRanking.isProtected(key)
            let handMade = source == .stored && ShortcutRanking.isHandMade(key)
            let shelf: ShortcutShelf
            let score: Double
            if let keys = ShortcutRanking.chord(of: key) {
                shelf = ShortcutShelves.shelf(title: key.label, menu: key.category, keys: keys, appName: name, generic: generic)
                let probe = AppShortcutBinding(id: key.id, bundleID: bundleID, displayName: label.title, keys: keys, category: key.category)
                score = DeckSuggestionRanker.essentialScore(
                    probe,
                    usage: usage[key.id] ?? 0,
                    isGeneric: generic.contains(ShortcutShelves.fingerprint(title: label.title, keys: keys)),
                    isHandMade: handMade,
                    isCurated: source == .curated
                )
            } else {
                // Launchers, sequences, typing: the user put them here.
                shelf = .essential
                // Used Actions come first (§6, `ActionRanking`).
                let used = usage[key.id] ?? 0
                score = 1 + DeckSuggestionRanker.usageWeight * log2(1 + used) + (handMade ? 1.5 : 0)
                    + ActionRanking.boost(for: key, usage: used)
            }
            ranked.append((index, RankedShortcut(
                key: key, label: label, source: source, shelf: shelf, score: score,
                isProtected: source == .stored && isProtected
            )))
        }
        ranked.sort { lhs, rhs in
            let lp = lhs.item.key.pinnedToFirstRow, rp = rhs.item.key.pinnedToFirstRow
            if lp != rp { return lp }
            if lp { return lhs.index < rhs.index }
            if lhs.item.score != rhs.item.score { return lhs.item.score > rhs.item.score }
            return lhs.index < rhs.index
        }
        let all = ranked.map(\.item)

        let protectedCount = all.filter(\.isProtected).count
        var slots = max(0, pageLimit - protectedCount)
        var onPage: [RankedShortcut] = []
        var more: [RankedShortcut] = []
        for item in all {
            if item.isProtected {
                onPage.append(item)
            } else if item.shelf == .essential, slots > 0 {
                onPage.append(item)
                slots -= 1
            } else {
                more.append(item)
            }
        }
        // §6: used Actions lead the strip and take chip places.
        let actions = Array(onPage
            .filter { ActionRanking.isAction($0.key) && $0.score >= ActionRanking.usedBoost && $0.shelf != .mac }
            .prefix(min(ActionRanking.stripLimit, max(0, stripLimit))))
        let strip = Array(onPage
            .filter { $0.shelf != .mac && $0.chipBinding(for: bundleID) != nil }
            .prefix(max(0, stripLimit - actions.count)))
        return ShortcutShelfLayout(ranked: all, page: onPage, strip: strip, more: more, stripActions: actions)
    }

    /// The strip's chips for `bundleID`, best first, at most `limit`.
    public func stripBindings(for bundleID: String, appName: String? = nil, usage: [String: Double] = [:], limit: Int = ShortcutRanking.stripLimit) -> [AppShortcutBinding] {
        shortcutShelves(for: bundleID, appName: appName, usage: usage, stripLimit: limit)
            .strip.compactMap { $0.chipBinding(for: bundleID) }
    }

    /// The used Actions that lead `bundleID`'s strip (§6), best first.
    public func stripActions(for bundleID: String, appName: String? = nil, usage: [String: Double] = [:], limit: Int = ShortcutRanking.stripLimit) -> [DeckKey] {
        shortcutShelves(for: bundleID, appName: appName, usage: usage, stripLimit: limit)
            .stripActions.map(\.key)
    }

    // MARK: Mac page

    /// The index of the Mac page, made (with the Mac set) at the end when
    /// the deck has none and has room. `nil` when it can't be made.
    @discardableResult
    public mutating func ensureMacPage() -> Int? {
        if let index = pages.firstIndex(where: \.isMacPage) { return index }
        guard pages.count < DeckValidation.maxPages, page(id: DeckPage.macID) == nil else { return nil }
        let used = Set(pages.flatMap { $0.keys.map(\.id) })
        pages.append(DeckPage(
            id: DeckPage.macID,
            title: "Mac",
            kind: .custom,
            keys: ShortcutShelves.defaultMacKeys.filter { !used.contains($0.id) }
        ))
        return pages.count - 1
    }

    public enum MacKeyPlacement: Sendable, Equatable {
        /// A new key on the Mac page.
        case added
        /// The Mac page already has it (same command or chord).
        case alreadyThere
        /// No Mac page and no room for one, or the page is full.
        case noRoom
    }

    /// Puts the Mac key `binding` stands for on the Mac page, once.
    @discardableResult
    public mutating func placeMacKey(for binding: AppShortcutBinding) -> MacKeyPlacement {
        let key = ShortcutShelves.macCommand(title: binding.displayName, menu: binding.category)?.key
            ?? ShortcutShelves.macKey(forUnknown: binding)
        return placeMacKey(key)
    }

    @discardableResult
    public mutating func placeMacKey(_ key: DeckKey) -> MacKeyPlacement {
        guard let index = ensureMacPage() else { return .noRoom }
        let chord = ShortcutRanking.chord(of: key).map(DeckSuggestionRanker.chordFingerprint)
        let there = pages[index].keys.contains { existing in
            if existing.id == key.id || existing.action == key.action { return true }
            if let chord, let other = ShortcutRanking.chord(of: existing).map(DeckSuggestionRanker.chordFingerprint) { return chord == other }
            return false
        }
        if there { return .alreadyThere }
        guard pages[index].keys.count < DeckValidation.maxKeysPerPage, !containsKey(id: key.id),
              DeckValidation.keyIssues(key).isEmpty else { return .noRoom }
        pages[index].keys.append(key)
        return .added
    }

    // MARK: Import

    /// Imports menu shortcuts through the shelves (§1): Mac keys go to the
    /// Mac page (once across apps), the rest onto `bundleID`'s page with
    /// short labels, ranked; those that don't make the page's 12 are in
    /// More. Skips what is already there (same ID, or same title and
    /// chord). Stops when the page is full.
    @discardableResult
    public mutating func importShortcuts(
        _ incoming: [AppShortcutBinding],
        for bundleID: String,
        appName: String? = nil,
        usage: [String: Double] = [:]
    ) -> ShortcutImportResult {
        let mine = incoming.filter { $0.bundleID == bundleID }
        guard !mine.isEmpty else { return ShortcutImportResult() }
        let name = appName ?? self.appName(for: bundleID)
        let generic = genericShortcutFingerprints(adding: mine, for: bundleID)
        func fingerprint(_ title: String, _ keys: [String]) -> String {
            ShortcutShelves.fingerprint(title: ShortcutLabel.title(title, appName: name), keys: keys)
        }
        var seen = Set(chipBindings(for: bundleID).map { fingerprint($0.displayName, $0.keys) })
        var result = ShortcutImportResult()
        var added: [String] = []
        var pageIndex: Int?
        for binding in mine {
            let fp = fingerprint(binding.displayName, binding.keys)
            guard !seen.contains(fp), !binding.keys.isEmpty else { continue }
            if ShortcutShelves.shelf(binding, appName: name, generic: generic) == .mac {
                seen.insert(fp)
                if placeMacKey(for: binding) == .added { result.toMac += 1 }
                continue
            }
            var key = DeckKey(binding: binding)
            key.appearance.label = String(ShortcutLabel.title(binding.displayName, appName: name).prefix(DeckValidation.maxLabelLength))
            key.category = binding.effectiveCategory
            guard !containsKey(id: key.id), DeckValidation.keyIssues(key).isEmpty else { continue }
            if pageIndex == nil { pageIndex = ensureAppPage(for: bundleID, title: name) }
            guard let p = pageIndex, pages[p].keys.count < DeckValidation.maxKeysPerPage else { break }
            seen.insert(fp)
            pages[p].keys.append(key)
            added.append(key.id)
        }
        guard !added.isEmpty else { return result }
        let onPage = Set(shortcutShelves(for: bundleID, appName: name, usage: usage).page.map(\.id))
        result.toApp = added.filter(onPage.contains).count
        result.toMore = added.count - result.toApp
        return result
    }
}

/// What an import did.
public struct ShortcutImportResult: Sendable, Equatable {
    /// New keys on the app's page.
    public var toApp: Int
    /// New keys in More (stored on the app page, not shown there).
    public var toMore: Int
    /// New keys on the Mac page.
    public var toMac: Int

    public init(toApp: Int = 0, toMore: Int = 0, toMac: Int = 0) {
        self.toApp = toApp
        self.toMore = toMore
        self.toMac = toMac
    }

    public var total: Int { toApp + toMore + toMac }
}

public enum ShortcutImportCopy {
    /// The Shortcuts sheet's banner after an import.
    public static func banner(_ result: ShortcutImportResult, found: Int, appName: String) -> String {
        if found == 0 {
            return "No shortcuts found. Make sure \(appName) is open and try again."
        }
        if result.total == 0 {
            return "Already up to date: \(found) \(found == 1 ? "shortcut" : "shortcuts") matched."
        }
        var parts: [String] = []
        if result.toApp > 0 { parts.append("\(result.toApp) to \(appName)") }
        if result.toMore > 0 { parts.append("\(result.toMore) to More") }
        if result.toMac > 0 { parts.append("\(result.toMac) to Mac") }
        return "Added " + parts.joined(separator: ", ") + "."
    }
}
