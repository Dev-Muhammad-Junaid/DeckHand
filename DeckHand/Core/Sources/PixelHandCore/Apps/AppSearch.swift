//
//  AppSearch.swift
//  PixelHandCore
//
//  The dock's app search (owner suggestion, build 31): find one of the
//  Mac's installed apps (`apps.appListResponse`, about 500 on a busy Mac)
//  as the person types, and open it on the Mac.
//
//  Ranking, best first (`AppSearchIndex.Match.Kind`):
//  1. **exact**: the whole name ("notes" → Notes);
//  2. **prefix**: the name starts with the query ("sa" → Safari);
//  3. **word start**: a word in the name starts with it ("code" → Visual
//     Studio Code, "pro" → Logic Pro), words split at spaces, punctuation
//     and lower→upper case changes ("Pixelmator Pro", "FaceTime" → "time");
//  4. **initials**: the words' first letters start with it ("vsc" →
//     Visual Studio Code, "ss" → System Settings);
//  5. **contains**: anywhere in the name ("note" → "OneNote");
//  6. **fuzzy**: the query's letters in order, with gaps ("sfri" →
//     Safari), scored so that letters at word starts and in runs count
//     more and gaps count against.
//  Ties go to apps used recently (opened from search, or running on the
//  Mac), then to shorter names, then alphabetically.
//
//  Names are folded once when the index is built: lowercased, accents and
//  width removed ("Café" matches "cafe"), so a query costs one pass over
//  short strings. Bundle IDs are searched too, at the fuzzy level's worst,
//  so "com.apple.dt" still finds Xcode but never outranks a name match.
//
//  With no query the sheet shows sections instead (`AppSearchPlan`).
//

import Foundation

/// The installed apps, folded for searching. Build it when the Mac's app
/// list arrives, not per keystroke.
public struct AppSearchIndex: Sendable {
    struct Entry: Sendable {
        let app: InstalledAppInfo
        /// The display name, folded.
        let name: String
        /// Each word's folded text.
        let words: [String]
        /// The words' first letters, folded.
        let initials: String
        /// Offsets in `name` where each word starts.
        let starts: Set<Int>
        /// The bundle ID, lowercased.
        let bundleID: String
        /// `name` as characters, split once here rather than for every
        /// entry on every keystroke (perf lane: the fuzzy pass split all
        /// ~500 names again per query).
        let characters: [Character]
        /// The display name's length, for the tie-break.
        let displayLength: Int
    }

    let entries: [Entry]

    /// One match: the app and why it matched.
    public struct Match: Sendable, Hashable {
        public enum Kind: Int, Sendable, Comparable, CaseIterable {
            case exact = 6
            case prefix = 5
            case wordStart = 4
            case initials = 3
            case contains = 2
            case fuzzy = 1
            case bundleID = 0

            public static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
        }

        public let app: InstalledAppInfo
        public let kind: Kind
        /// Within a kind, higher is better (fuzzy closeness; earlier word).
        public let score: Int
    }

    /// Apps with an empty name or bundle ID are left out; a bundle ID
    /// listed twice keeps its first entry (`InstalledAppInfo.byBundleID`).
    public init(apps: [InstalledAppInfo]) {
        var seen = Set<String>()
        var entries: [Entry] = []
        entries.reserveCapacity(apps.count)
        for app in apps {
            let name = app.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !app.bundleID.isEmpty, seen.insert(app.bundleID).inserted else { continue }
            let words = Self.words(in: name)
            let folded = Self.fold(name)
            entries.append(Entry(
                app: app,
                name: folded,
                words: words,
                initials: String(words.compactMap(\.first)),
                starts: Self.wordStartOffsets(name: folded, words: words),
                bundleID: app.bundleID.lowercased(),
                characters: Array(folded),
                displayLength: app.displayName.count
            ))
        }
        self.entries = entries
    }

    public var count: Int { entries.count }

    /// The apps matching `query`, best first. `recency` ranks recently used
    /// bundle IDs (0 = most recent) for ties. An empty query matches
    /// nothing (the sheet shows sections then).
    public func search(_ query: String, recency: [String: Int] = [:], limit: Int? = nil) -> [Match] {
        let q = Self.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return [] }
        // Spaces in the query match word breaks: compare without them for
        // initials and fuzzy, keep them for prefix and contains.
        let compact = q.filter { !$0.isWhitespace }
        let queryCharacters = Array(compact)
        var found: [(match: Match, length: Int)] = []
        for entry in entries {
            if let match = Self.match(entry, query: q, compact: compact, compactCharacters: queryCharacters) {
                found.append((match, entry.displayLength))
            }
        }
        found.sort { lhs, rhs in
            let a = lhs.match, b = rhs.match
            if a.kind != b.kind { return a.kind > b.kind }
            if a.score != b.score { return a.score > b.score }
            let ra = recency[a.app.bundleID] ?? Int.max
            let rb = recency[b.app.bundleID] ?? Int.max
            if ra != rb { return ra < rb }
            if lhs.length != rhs.length { return lhs.length < rhs.length }
            return a.app.displayName.localizedStandardCompare(b.app.displayName) == .orderedAscending
        }
        if let limit, found.count > limit {
            return found.prefix(limit).map(\.match)
        }
        return found.map(\.match)
    }

    // MARK: Matching

    static func match(_ entry: Entry, query q: String, compact: String) -> Match? {
        match(entry, query: q, compact: compact, compactCharacters: Array(compact))
    }

    static func match(_ entry: Entry, query q: String, compact: String, compactCharacters: [Character]) -> Match? {
        let app = entry.app
        if entry.name == q { return Match(app: app, kind: .exact, score: 0) }
        if entry.name.hasPrefix(q) { return Match(app: app, kind: .prefix, score: 0) }
        if let index = entry.words.indices.dropFirst().first(where: { entry.words[$0].hasPrefix(q) }) {
            // An earlier word ranks higher.
            return Match(app: app, kind: .wordStart, score: -index)
        }
        if compactCharacters.count >= 2, entry.initials.hasPrefix(compact) {
            return Match(app: app, kind: .initials, score: 0)
        }
        if entry.name.contains(q) {
            return Match(app: app, kind: .contains, score: 0)
        }
        if compactCharacters.count >= 2, let score = fuzzyScore(compactCharacters, in: entry) {
            return Match(app: app, kind: .fuzzy, score: score)
        }
        if compactCharacters.count >= 3, entry.bundleID.contains(compact) {
            return Match(app: app, kind: .bundleID, score: 0)
        }
        return nil
    }

    /// The query's characters in order in the name (spaces ignored), or
    /// `nil`. Higher is better: +3 for a letter at a word start, +2 for one
    /// right after the previous match, −1 per skipped character, +4 when
    /// the first letter is the name's first.
    static func fuzzyScore(_ query: String, in entry: Entry) -> Int? {
        fuzzyScore(Array(query), in: entry)
    }

    static func fuzzyScore(_ query: [Character], in entry: Entry) -> Int? {
        let name = entry.characters
        let starts = entry.starts
        var score = 0
        var position = 0
        var previous = -2
        for character in query {
            var found: Int?
            while position < name.count {
                if name[position] == character {
                    found = position
                    break
                }
                position += 1
            }
            guard let index = found else { return nil }
            if starts.contains(index) { score += 3 }
            if index == previous + 1 { score += 2 } else if previous >= 0 { score -= min(index - previous - 1, 6) }
            if index == 0 { score += 4 }
            previous = index
            position = index + 1
        }
        return score
    }

    /// Offsets in the folded name where each word starts.
    static func wordStartOffsets(name: String, words: [String]) -> Set<Int> {
        var offsets: Set<Int> = []
        var cursor = name.startIndex
        for word in words {
            guard let range = name.range(of: word, range: cursor..<name.endIndex) else { continue }
            offsets.insert(name.distance(from: name.startIndex, to: range.lowerBound))
            cursor = range.upperBound
        }
        return offsets
    }

    // MARK: Folding

    /// Lowercased, without accents or width: "Café" → "cafe".
    public static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }

    /// The name's words, folded: split at spaces and punctuation, and
    /// where a lowercase letter or digit meets an uppercase one
    /// ("FaceTime" → face, time; "iMovie" → i, movie; "1Password" →
    /// 1, password).
    public static func words(in name: String) -> [String] {
        var words: [String] = []
        var current = ""
        var previous: Character?
        for character in name {
            if !(character.isLetter || character.isNumber) {
                if !current.isEmpty { words.append(current) }
                current = ""
                previous = nil
                continue
            }
            if let previous, character.isUppercase,
               previous.isLowercase || (previous.isNumber && !character.isNumber) {
                words.append(current)
                current = ""
            } else if let previous, previous.isNumber, character.isLetter, !current.isEmpty, current.allSatisfy(\.isNumber) {
                words.append(current)
                current = ""
            }
            current.append(character)
            previous = character
        }
        if !current.isEmpty { words.append(current) }
        return words.map(fold)
    }
}

/// What the app search sheet shows: sections with no query, ranked
/// results with one.
public enum AppSearchPlan {
    /// The most recent apps kept and shown.
    public static let recentLimit = 8
    /// The most suggested apps shown.
    public static let suggestedLimit = 8

    public struct Section: Sendable, Hashable, Identifiable {
        public enum Kind: String, Sendable, Hashable {
            case recent, suggested, all, results
        }

        public var id: Kind { kind }
        public let kind: Kind
        public let apps: [InstalledAppInfo]

        public var title: String {
            switch kind {
            case .recent: "Recent"
            case .suggested: "Suggested"
            case .all: "All apps"
            case .results: "Results"
            }
        }
    }

    /// The sections for `query`.
    /// - With a query: one `results` section (empty when nothing matched).
    /// - Without: `recent` (opened from search, newest first, still
    ///   installed), `suggested` (running on the Mac, not the front app,
    ///   not already recent; in the Mac's order), then `all`, by name.
    ///   Empty sections are left out.
    public static func sections(
        index: AppSearchIndex,
        query: String,
        recent: [String],
        running: [String],
        front: String?
    ) -> [Section] {
        let recency = recencyRanks(recent: recent, running: running)
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [Section(kind: .results, apps: index.search(query, recency: recency).map(\.app))]
        }
        let byID = Dictionary(index.entries.map { ($0.app.bundleID, $0.app) }, uniquingKeysWith: { first, _ in first })
        var sections: [Section] = []
        let recentApps = Array(unique(recent).compactMap { byID[$0] }.prefix(recentLimit))
        if !recentApps.isEmpty { sections.append(Section(kind: .recent, apps: recentApps)) }
        let shown = Set(recentApps.map(\.bundleID))
        let suggested = Array(unique(running)
            .filter { $0 != front && !shown.contains($0) }
            .compactMap { byID[$0] }
            .prefix(suggestedLimit))
        if !suggested.isEmpty { sections.append(Section(kind: .suggested, apps: suggested)) }
        let all = index.entries.map(\.app).sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        if !all.isEmpty { sections.append(Section(kind: .all, apps: all)) }
        return sections
    }

    /// Recently opened first, then running apps, for breaking ties.
    public static func recencyRanks(recent: [String], running: [String]) -> [String: Int] {
        var ranks: [String: Int] = [:]
        for (offset, id) in (unique(recent) + unique(running)).enumerated() where ranks[id] == nil {
            ranks[id] = offset
        }
        return ranks
    }

    /// `recent` with `bundleID` opened just now: first, once, at most
    /// `recentLimit` kept. An empty ID changes nothing.
    public static func recording(_ bundleID: String, in recent: [String]) -> [String] {
        guard !bundleID.isEmpty else { return recent }
        return Array(([bundleID] + recent.filter { $0 != bundleID && !$0.isEmpty }).prefix(recentLimit))
    }

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
