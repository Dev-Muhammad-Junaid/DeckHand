//
//  PaletteSearch.swift
//  PixelHandCore
//
//  The ⌘K palette (08-Deck-Rethink §6): the header "✦ Ask" button opens
//  Ask with a results list above the field. As you type it searches deck
//  keys, Actions, the front app's imported menu commands and Mac keys; a
//  tap runs one, Return runs the top result. An empty field shows what you
//  ran recently. When nothing matches well, the top result is "Ask", which
//  plans the text as a request, so Return still does the useful thing.
//
//  Pure: the app builds the items (`PaletteCatalog`) and runs the result.
//

import Foundation

/// One thing the palette can run.
public struct PaletteItem: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        /// A deck key (not an Action, not a Mac key).
        case key
        /// A multi-step Action: on the deck, or a library recipe.
        case action
        /// The front app's menu command (imported or curated).
        case menu
        /// A Mac key (Lock Screen, Mission Control, …).
        case mac

        /// The small caption on the row.
        public var caption: String {
            switch self {
            case .key: "Key"
            case .action: "Action"
            case .menu: "Menu"
            case .mac: "Mac"
            }
        }

        /// Breaks ties: deck keys, then Actions, menu commands, Mac keys.
        var weight: Double {
            switch self {
            case .key: 3
            case .action: 2
            case .menu: 1
            case .mac: 0
            }
        }
    }

    /// Stable across launches (for recents): `key.<id>`, `recipe.<id>`,
    /// `menu.<bundleID>.<id>` or `mac.<id>`.
    public var id: String
    public var title: String
    /// Where it lives or what it presses: "Chrome", "3 steps".
    public var subtitle: String
    public var kind: Kind
    public var action: Action
    /// Ask before running ("Ask before running" on the key).
    public var confirm: Bool
    /// The chord, for the row's chord label.
    public var chord: [String]?
    public var glyphName: String
    /// More words it answers to (app name, menu name).
    public var keywords: [String]
    /// Decayed press count (`ShortcutUsage`), for ties.
    public var usage: Double

    public init(id: String, title: String, subtitle: String = "", kind: Kind, action: Action, confirm: Bool = false,
                chord: [String]? = nil, glyphName: String = "keyboard", keywords: [String] = [], usage: Double = 0) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.action = action
        self.confirm = confirm
        self.chord = chord
        self.glyphName = glyphName
        self.keywords = keywords
        self.usage = usage
    }
}

/// One row of the palette.
public enum PaletteResult: Sendable, Equatable, Identifiable {
    case item(PaletteItem)
    /// Plan the text with Ask.
    case ask(String)

    public var id: String {
        switch self {
        case let .item(item): item.id
        case .ask: "ask"
        }
    }

    public var item: PaletteItem? {
        if case let .item(item) = self { return item }
        return nil
    }
}

public enum PaletteSearch {
    /// Most rows shown.
    public static let maxResults = 8
    /// A score at or above this is a strong match: it beats "Ask" for the
    /// top row (and so for Return).
    public static let strongMatch: Double = 50

    /// The rows for `query`: recent items for an empty field, else the
    /// matches best first, with "Ask" first when nothing matches strongly
    /// and last otherwise.
    public static func results(
        query: String,
        items: [PaletteItem],
        recents: [String] = [],
        limit: Int = maxResults
    ) -> [PaletteResult] {
        results(query: query, index: Index(items: items), recents: recents, limit: limit)
    }

    /// The items with their titles, subtitles and keywords normalised once
    /// (perf lane). Build it when the catalog changes, not per keystroke:
    /// normalising every row's text again for every letter typed was most
    /// of a query's cost.
    public struct Index: Sendable {
        struct Entry: Sendable {
            let item: PaletteItem
            let title: String
            let words: [String]
            /// The title's words and the keywords' and subtitle's words.
            let allWords: [String]
        }

        let entries: [Entry]
        let byID: [String: PaletteItem]

        public init(items: [PaletteItem]) {
            entries = items.map { item in
                let title = PaletteSearch.normalize(item.title)
                let words = title.split(whereSeparator: PaletteSearch.isSeparator).map(String.init)
                let extra = item.keywords.map(PaletteSearch.normalize) + [PaletteSearch.normalize(item.subtitle)]
                let extraWords = extra.flatMap { $0.split(whereSeparator: PaletteSearch.isSeparator).map(String.init) }
                return Entry(item: item, title: title, words: words, allWords: words + extraWords)
            }
            byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }

        public var count: Int { entries.count }
        public var items: [PaletteItem] { entries.map(\.item) }
    }

    /// `results(query:items:recents:limit:)` over a prepared `Index`.
    public static func results(
        query: String,
        index: Index,
        recents: [String] = [],
        limit: Int = maxResults
    ) -> [PaletteResult] {
        let q = normalize(query)
        let limit = max(1, limit)
        if q.isEmpty {
            return Array(recents.compactMap { index.byID[$0] }.prefix(limit)).map(PaletteResult.item)
        }
        let recentSet = Set(recents)
        let prepared = PreparedQuery(q)
        var scored: [(score: Double, index: Int, item: PaletteItem)] = []
        for (index, entry) in index.entries.enumerated() {
            let item = entry.item
            let match = matchScore(prepared, entry: entry)
            guard match > 0 else { continue }
            var total = match + item.kind.weight + min(5, 2 * log2(1 + max(0, item.usage)))
            if recentSet.contains(item.id) { total += 4 }
            scored.append((total, index, item))
        }
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }

        // One row per thing it does.
        var seen: [Action] = []
        var rows: [(score: Double, item: PaletteItem)] = []
        for entry in scored where !seen.contains(entry.item.action) {
            seen.append(entry.item.action)
            rows.append((entry.score, entry.item))
            if rows.count >= limit - 1 { break }
        }
        let ask = PaletteResult.ask(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let strong = (rows.first?.score ?? 0) >= strongMatch
        let matches = rows.map { PaletteResult.item($0.item) }
        return strong ? matches + [ask] : [ask] + matches
    }

    /// What Return runs: the top row.
    public static func top(_ results: [PaletteResult]) -> PaletteResult? { results.first }

    // MARK: Matching

    /// How well `query` (already normalised) matches `item`; 0 for no match.
    public static func matchScore(query q: String, item: PaletteItem) -> Double {
        guard let entry = Index(items: [item]).entries.first else { return 0 }
        return matchScore(PreparedQuery(q), entry: entry)
    }

    /// A normalised query split once, not once per row.
    struct PreparedQuery {
        let text: String
        let tokens: [String]
        let compact: String
        let isLongEnough: Bool

        init(_ q: String) {
            text = q
            tokens = q.split(whereSeparator: PaletteSearch.isSeparator).map(String.init)
            compact = q.filter { !$0.isWhitespace }
            isLongEnough = q.count >= 2
        }
    }

    static func matchScore(_ query: PreparedQuery, entry: Index.Entry) -> Double {
        let q = query.text
        let title = entry.title
        guard !q.isEmpty, !title.isEmpty else { return 0 }
        let words = entry.words
        let tokens = query.tokens
        if title == q { return 100 }
        if title.hasPrefix(q) { return 80 }
        if words.contains(where: { $0.hasPrefix(q) }) { return 65 }
        if !tokens.isEmpty, tokens.allSatisfy({ t in words.contains { $0.hasPrefix(t) } }) { return 55 }
        if title.contains(q) { return 40 }
        if !tokens.isEmpty, tokens.allSatisfy({ t in entry.allWords.contains { $0.hasPrefix(t) } }) { return 30 }
        if query.isLongEnough, isSubsequence(query.compact, of: title) { return 12 }
        return 0
    }

    /// Lower-cased, accents folded, "…" and "⌘"-style marks kept, runs
    /// of spaces collapsed.
    public static func normalize(_ s: String) -> String {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "’", with: "'")
        return folded.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func isSeparator(_ c: Character) -> Bool {
        c.isWhitespace || c == "›" || c == "-" || c == "/" || c == "," || c == "·"
    }

    static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var it = haystack.makeIterator()
        for c in needle {
            var found = false
            while let h = it.next() { if h == c { found = true; break } }
            if !found { return false }
        }
        return true
    }
}

/// The palette's recent runs: newest first, at most `limit`, on this
/// device only.
public struct PaletteRecents: Codable, Sendable, Equatable {
    public static let limit = 8
    public private(set) var ids: [String]

    public init(ids: [String] = []) {
        self.ids = Array(ids.prefix(Self.limit))
    }

    public mutating func record(_ id: String) {
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
        if ids.count > Self.limit { ids.removeLast(ids.count - Self.limit) }
    }
}

/// Builds the palette's items from the deck, the Action library and the
/// front app's menu commands.
public enum PaletteCatalog {
    public static func items(
        document: DeckDocument,
        frontBundleID: String?,
        frontAppName: String?,
        menuCommands: [AppShortcutBinding] = [],
        usage: [String: Double] = [:],
        appName: (String) -> String? = { _ in nil }
    ) -> [PaletteItem] {
        var items: [PaletteItem] = []
        var keyIDs = Set<String>()
        var chords = Set<String>()
        let name: (String) -> String? = { id in appName(id) ?? document.appName(for: id) }

        // Deck keys and Mac keys, the front app's page first.
        let pages = document.orderedPages.sorted { lhs, rhs in
            (lhs.appBundleID == frontBundleID && frontBundleID != nil) && !(rhs.appBundleID == frontBundleID)
        }
        for page in pages {
            let pageTitle = page.displayTitle(appName: name)
            for key in page.keys where !keyIDs.contains(key.id) {
                keyIDs.insert(key.id)
                let chord = DeckSuggestionRanker.chordKeys(of: key.action)
                if let chord, let bundle = key.action.bundleID ?? page.appBundleID {
                    chords.insert(bundle + "|" + DeckSuggestionRanker.chordFingerprint(chord))
                }
                let kind: PaletteItem.Kind = page.isMacPage ? .mac : (ActionRanking.isAction(key) ? .action : .key)
                let label = ShortcutLabel.make(displayName: key.label, menu: key.category, appName: page.appBundleID.flatMap(name))
                items.append(PaletteItem(
                    id: (kind == .mac ? "mac." : "key.") + key.id,
                    title: label.title,
                    subtitle: subtitle(for: key.action, place: pageTitle),
                    kind: kind,
                    action: key.action,
                    confirm: key.confirm,
                    chord: chord,
                    glyphName: glyphName(for: key),
                    keywords: [pageTitle, key.category ?? ""].filter { !$0.isEmpty },
                    usage: usage[key.id] ?? 0
                ))
            }
        }
        // Mac keys when the deck has no Mac page yet.
        if !document.pages.contains(where: \.isMacPage) {
            for key in ShortcutShelves.defaultMacKeys where !keyIDs.contains(key.id) {
                keyIDs.insert(key.id)
                items.append(PaletteItem(
                    id: "mac." + key.id, title: key.label, subtitle: subtitle(for: key.action, place: "Mac"),
                    kind: .mac, action: key.action, confirm: key.confirm,
                    chord: DeckSuggestionRanker.chordKeys(of: key.action), glyphName: glyphName(for: key), keywords: ["Mac"]
                ))
            }
        }

        // Library Actions not on the deck: the front app's, then the Mac's.
        let recipes = (frontBundleID.map(ActionRecipes.recipes(for:)) ?? []) + ActionRecipes.mac
        for recipe in recipes where !keyIDs.contains(recipe.keyID) {
            items.append(PaletteItem(
                id: "recipe." + recipe.id, title: recipe.title,
                subtitle: recipe.appName + " · " + stepCount(recipe.steps.count),
                kind: .action, action: recipe.action, glyphName: recipe.glyphName,
                keywords: [recipe.appName, recipe.detail]
            ))
        }

        // The front app's menu commands, not already on the deck.
        if let frontBundleID {
            for binding in menuCommands where binding.bundleID == frontBundleID && !keyIDs.contains(binding.id) {
                let fingerprint = frontBundleID + "|" + DeckSuggestionRanker.chordFingerprint(binding.keys)
                guard !binding.keys.isEmpty, !chords.contains(fingerprint) else { continue }
                if ShortcutShelves.isMac(title: binding.displayName, menu: binding.category) { continue }
                chords.insert(fingerprint)
                let label = ShortcutLabel.make(displayName: binding.displayName, menu: binding.category, appName: frontAppName)
                items.append(PaletteItem(
                    id: "menu.\(frontBundleID).\(binding.id)", title: label.title,
                    subtitle: [frontAppName, binding.category].compactMap { $0 }.joined(separator: " · "),
                    kind: .menu, action: .appShortcut(bundleID: frontBundleID, keys: binding.keys),
                    chord: binding.keys, glyphName: label.glyph.name,
                    keywords: [frontAppName ?? "", binding.category ?? ""].filter { !$0.isEmpty },
                    usage: usage[binding.id] ?? 0
                ))
            }
        }
        return items
    }

    static func stepCount(_ n: Int) -> String { n == 1 ? "1 step" : "\(n) steps" }

    static func subtitle(for action: Action, place: String) -> String {
        if case let .sequence(steps) = action { return place + " · " + stepCount(steps.count) }
        return place
    }

    /// The pixel glyph a key shows: its own, else its action's.
    public static func glyphName(for key: DeckKey) -> String {
        if case let .pixel(id)? = key.appearance.glyph { return id }
        return DeckGlyphs.glyph(for: key.action).name
    }
}
