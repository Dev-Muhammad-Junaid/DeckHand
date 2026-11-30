//
//  NowPagePlan.swift
//  PixelHandCore
//
//  The Now page (`08-Deck-Rethink.md` §7): the Deck column's first tab, two
//  rows of six keys that follow the Mac's front app and what the user does.
//
//    Top row     the front app's essentials (the strip's ranking, from
//                `DeckDocument.shortcutShelves`), Actions (sequence keys)
//                first.
//    Second row  habits learned on the device (`HabitLog`): the app usually
//                opened after this one, keys often used at this hour of the
//                day, then 2–3 Mac keys.
//
//  Every suggested key carries a short reason ("After Chrome", "Used 9×
//  this week") and a sentence for VoiceOver. A pinned key (`NowPins`) keeps
//  its slot whatever the front app or the habits do; the suggestions fill
//  the slots around it.
//

import Foundation

/// A slot on the Now page.
public struct NowSlot: Codable, Sendable, Hashable, Comparable {
    public enum Row: String, Codable, Sendable, Hashable, CaseIterable {
        /// The front app's essentials.
        case app
        /// Habits and Mac keys.
        case habits
    }

    public var row: Row
    public var index: Int

    public init(row: Row, index: Int) {
        self.row = row
        self.index = index
    }

    public var isValid: Bool { (0..<NowPagePlan.rowLength).contains(index) }

    public static func < (lhs: NowSlot, rhs: NowSlot) -> Bool {
        if lhs.row != rhs.row { return lhs.row == .app }
        return lhs.index < rhs.index
    }
}

/// Why a key is on the Now page.
public enum NowReason: Sendable, Equatable {
    /// One of the front app's essentials.
    case essential
    /// An Action (a sequence) for the front app.
    case action(steps: Int)
    /// The app usually opened after the front app.
    case nextApp(app: String, after: String)
    /// Pressed this many times in the last 7 days, mostly around now.
    case usedThisWeek(Int)
    /// Pressed around this hour, but not this week.
    case oftenAtThisHour
    /// A Mac key.
    case mac
    /// Pinned by the user.
    case pinned

    /// The short line under the key's name.
    public var caption: String {
        switch self {
        case .essential: ""
        case let .action(steps): steps == 1 ? "1 step" : "\(steps) steps"
        case let .nextApp(_, after): "After \(after)"
        case let .usedThisWeek(count): "Used \(count)× this week"
        case .oftenAtThisHour: "Often at this time"
        case .mac: "Mac"
        case .pinned: "Pinned"
        }
    }

    /// The full reason, for VoiceOver ("You open Slack after Chrome").
    public var sentence: String? {
        switch self {
        case .essential, .action: nil
        case let .nextApp(app, after): "You open \(app) after \(after)"
        case let .usedThisWeek(count): count == 1 ? "Used once this week" : "Used \(count) times this week"
        case .oftenAtThisHour: "You often use this at this time of day"
        case .mac: "A Mac key"
        case .pinned: "Pinned to Now"
        }
    }

    /// Learned from what the user does (the reasons "Learn from what I
    /// use" turns off).
    public var isLearned: Bool {
        switch self {
        case .nextApp, .usedThisWeek, .oftenAtThisHour: true
        default: false
        }
    }
}

/// One key on the Now page.
public struct NowKey: Sendable, Equatable, Identifiable {
    public var slot: NowSlot
    /// The key to draw and run (short title for an essential).
    public var key: DeckKey
    public var reason: NowReason
    public var isPinned: Bool

    public var id: String { "\(slot.row.rawValue).\(slot.index)" }

    public init(slot: NowSlot, key: DeckKey, reason: NowReason, isPinned: Bool) {
        self.slot = slot
        self.key = key
        self.reason = reason
        self.isPinned = isPinned
    }

    /// The short line under the key's name (`nil` when there's none).
    public var caption: String? {
        let text = reason.caption
        return text.isEmpty ? nil : text
    }
}

/// Keys the user pinned to Now: each keeps its slot.
public struct NowPins: Codable, Sendable, Equatable {
    public struct Pin: Codable, Sendable, Equatable {
        public var slot: NowSlot
        public var key: DeckKey

        public init(slot: NowSlot, key: DeckKey) {
            self.slot = slot
            self.key = key
        }
    }

    public private(set) var pins: [Pin]

    public init(pins: [Pin] = []) {
        self.pins = []
        for pin in pins { _ = self.pin(pin.key, at: pin.slot) }
    }

    public func pin(at slot: NowSlot) -> Pin? {
        pins.first { $0.slot == slot }
    }

    public func isPinned(keyID: String) -> Bool {
        pins.contains { $0.key.id == keyID }
    }

    /// Pins `key` in `slot`, replacing what was pinned there; a key pinned
    /// elsewhere moves here. `false` for an invalid slot or key.
    @discardableResult
    public mutating func pin(_ key: DeckKey, at slot: NowSlot) -> Bool {
        guard slot.isValid, DeckValidation.keyIssues(key).isEmpty else { return false }
        var stored = key
        stored.pinnedToFirstRow = false
        pins.removeAll { $0.slot == slot || $0.key.id == key.id }
        pins.append(Pin(slot: slot, key: stored))
        pins.sort { $0.slot < $1.slot }
        return true
    }

    public mutating func unpin(at slot: NowSlot) {
        pins.removeAll { $0.slot == slot }
    }

    public mutating func unpin(keyID: String) {
        pins.removeAll { $0.key.id == keyID }
    }

    public var isEmpty: Bool { pins.isEmpty }

    /// Reads stored pins; damaged data reads as none, and invalid or
    /// duplicate pins are dropped.
    public static func decode(_ data: Data?) -> NowPins {
        guard let data, data.count <= 262_144,
              let raw = try? JSONDecoder().decode(NowPins.self, from: data) else { return NowPins() }
        return NowPins(pins: Array(raw.pins.prefix(NowPagePlan.rowLength * NowSlot.Row.allCases.count)))
    }

    public func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(self)
    }

    private enum CodingKeys: String, CodingKey { case pins }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode([Pin].self, forKey: .pins)
        self.init(pins: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pins, forKey: .pins)
    }
}

/// The Now page for one moment: two rows of up to six keys.
public struct NowPagePlan: Sendable, Equatable {
    public static let rowLength = 6
    /// Mac keys on the second row: at least 2 (when the Mac page has
    /// them), at most 3.
    public static let minMacKeys = 2
    public static let maxMacKeys = 3
    /// A next app or an hour key needs this many decayed uses.
    public static let minimumHabit = 2.0
    /// Mac keys shown when nothing says otherwise, in this order.
    public static let defaultMacOrder: [String] = [
        ShortcutShelves.MacCommand.lockScreen.keyID,
        ShortcutShelves.MacCommand.missionControl.keyID,
        ShortcutShelves.MacCommand.spotlight.keyID,
    ]

    /// The front app's name, for the row's title ("For Chrome").
    public var appName: String?
    /// Six slots each; `nil` is an empty slot.
    public var appRow: [NowKey?]
    public var habitRow: [NowKey?]

    public var keys: [NowKey] { (appRow + habitRow).compactMap { $0 } }

    public var isAppRowEmpty: Bool { appRow.allSatisfy { $0 == nil } }

    /// The app row's title: "For Chrome".
    public var appRowTitle: String {
        appName.map { "For \($0)" } ?? "Front app"
    }

    public static let habitRowTitle = "Your usual next step"

    public func key(at slot: NowSlot) -> NowKey? {
        guard slot.isValid else { return nil }
        return slot.row == .app ? appRow[slot.index] : habitRow[slot.index]
    }

    /// Plans the page.
    /// - Parameters:
    ///   - document: the deck (the front app's page, the Mac page).
    ///   - frontBundleID: the Mac's front app, if known.
    ///   - appNames: bundle ID → the app's name (the Mac's installed apps).
    ///   - usage: the front app's key weights (`ShortcutUsage.weights`).
    ///   - habits: what was learned, or `nil` when learning is off.
    ///   - pins: the user's pinned keys.
    public init(
        document: DeckDocument,
        frontBundleID: String?,
        appNames: [String: String] = [:],
        usage: [String: Double] = [:],
        habits: HabitLog?,
        pins: NowPins = NowPins(),
        at date: Date,
        calendar: Calendar = .current
    ) {
        func name(_ bundleID: String) -> String? {
            if let name = appNames[bundleID], !name.isEmpty { return name }
            return document.appName(for: bundleID)
        }
        let front = frontBundleID.flatMap { $0.isEmpty ? nil : $0 }
        appName = front.flatMap(name)

        var used = Set(pins.pins.map(\.key.id))
        var appRow: [NowKey?] = Array(repeating: nil, count: Self.rowLength)
        var habitRow: [NowKey?] = Array(repeating: nil, count: Self.rowLength)
        for pin in pins.pins {
            let item = NowKey(slot: pin.slot, key: pin.key, reason: .pinned, isPinned: true)
            if pin.slot.row == .app { appRow[pin.slot.index] = item } else { habitRow[pin.slot.index] = item }
        }

        // Top row: the front app's essentials, Actions first.
        var appCandidates: [(DeckKey, NowReason)] = []
        if let front {
            let shelves = document.shortcutShelves(for: front, appName: appName, usage: usage)
            let shown = shelves.page.filter { $0.shelf != .mac }
            let actions = shown.filter { if case .sequence = $0.key.action { return true } else { return false } }
            let others = shown.filter { if case .sequence = $0.key.action { return false } else { return true } }
            for item in actions {
                guard case let .sequence(steps) = item.key.action else { continue }
                appCandidates.append((item.displayKey, .action(steps: steps.filter { $0.action != nil }.count)))
            }
            for item in others {
                appCandidates.append((item.displayKey, .essential))
            }
        }
        Self.fill(&appRow, row: .app, with: appCandidates, used: &used)

        // Second row: habits, then Mac keys.
        let now = date.timeIntervalSinceReferenceDate
        let freeSlots = habitRow.filter { $0 == nil }.count
        let macPinned = habitRow.compactMap { $0 }.filter { Self.isMacKey($0.key, in: document) }.count
        let macReserve = max(0, min(Self.minMacKeys - macPinned, freeSlots))
        var learned: [(DeckKey, NowReason)] = []
        if let habits, let front, let after = appName {
            if let next = habits.nextApps(after: front, at: date).first(where: { $0.weight >= Self.minimumHabit }),
               let nextName = name(next.bundleID) {
                learned.append((Self.launchKey(bundleID: next.bundleID, name: nextName), .nextApp(app: nextName, after: after)))
            }
        }
        if let habits {
            let hour = calendar.component(.hour, from: date)
            var ranked: [HourCandidate] = []
            for (id, habit) in habits.keys {
                let score = habit.around(hour: hour, at: now)
                if score >= Self.minimumHabit { ranked.append(HourCandidate(id: id, habit: habit, score: score)) }
            }
            ranked.sort { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.id < rhs.id
            }
            for entry in ranked {
                guard let key = Self.resolve(keyID: entry.id, bundleID: entry.habit.bundleID, in: document, appName: name),
                      Self.runs(key, front: front),
                      !Self.isMacKey(key, in: document) else { continue }
                let uses = entry.habit.uses(inWeekBefore: now)
                learned.append((key, uses >= 2 ? .usedThisWeek(uses) : .oftenAtThisHour))
            }
        }
        let learnedSlots = max(0, freeSlots - macReserve)
        var seen = used
        let picked = learned.filter { seen.insert($0.0.id).inserted }.prefix(learnedSlots)
        Self.fill(&habitRow, row: .habits, with: Array(picked), used: &used)

        let macRoom = max(0, Self.maxMacKeys - macPinned)
        let macKeys = Self.macKeys(document: document, habits: habits, at: now)
            .filter { !used.contains($0.id) }
            .prefix(macRoom)
            .map { ($0, NowReason.mac) }
        Self.fill(&habitRow, row: .habits, with: Array(macKeys), used: &used)

        self.appRow = appRow
        self.habitRow = habitRow
    }

    // MARK: Helpers

    private struct HourCandidate {
        let id: String
        let habit: HabitLog.KeyHabit
        let score: Double
    }

    /// Puts `candidates` into `row`'s empty slots in order, skipping keys
    /// already on the page.
    static func fill(_ slots: inout [NowKey?], row: NowSlot.Row, with candidates: [(DeckKey, NowReason)], used: inout Set<String>) {
        var queue = candidates[...]
        for index in slots.indices where slots[index] == nil {
            while let next = queue.first, used.contains(next.0.id) { queue = queue.dropFirst() }
            guard let (key, reason) = queue.first else { return }
            queue = queue.dropFirst()
            used.insert(key.id)
            slots[index] = NowKey(slot: NowSlot(row: row, index: index), key: key, reason: reason, isPinned: false)
        }
    }

    /// The key that brings an app to the front.
    public static func launchKey(bundleID: String, name: String) -> DeckKey {
        DeckKey(
            id: "now.app.\(bundleID)",
            appearance: KeyAppearance(label: String(name.prefix(DeckValidation.maxLabelLength)), glyph: .appIcon(bundleID: bundleID)),
            action: .launchApp(bundleID: bundleID)
        )
    }

    /// A key from the deck (or the app's curated shortcuts) by ID.
    static func resolve(keyID: String, bundleID: String?, in document: DeckDocument, appName: (String) -> String?) -> DeckKey? {
        if let bundleID, let page = document.appPage(for: bundleID), let key = page.keys.first(where: { $0.id == keyID }) {
            return display(key, appName: appName(bundleID))
        }
        for page in document.pages {
            if let key = page.keys.first(where: { $0.id == keyID }) {
                return display(key, appName: page.appBundleID.flatMap(appName))
            }
        }
        if let bundleID, let binding = CuratedShortcuts.bindings(for: bundleID).first(where: { $0.id == keyID }) {
            return display(DeckKey(binding: binding), appName: appName(bundleID))
        }
        return nil
    }

    /// An imported key's short title; a hand-made key keeps its name.
    static func display(_ key: DeckKey, appName: String?) -> DeckKey {
        guard !ShortcutRanking.isHandMade(key) else { return key }
        var copy = key
        copy.appearance.label = String(ShortcutLabel.title(key.label, appName: appName).prefix(DeckValidation.maxLabelLength))
        return copy
    }

    /// Whether `key` does the right thing with `front` in front: an app's
    /// own shortcut or menu command only works while that app is in front.
    public static func runs(_ key: DeckKey, front: String?) -> Bool {
        switch key.action {
        case let .appShortcut(bundleID, _), let .menuCommand(bundleID, _):
            return bundleID == front
        default:
            return true
        }
    }

    static func isMacKey(_ key: DeckKey, in document: DeckDocument) -> Bool {
        key.id.hasPrefix("mac.") || (document.macPage?.keys.contains { $0.id == key.id } ?? false)
    }

    /// The Mac page's keys (the Mac set when there's no page), the ones
    /// used most first, then Lock Screen, Mission Control, Spotlight, then
    /// the page's order. Keys that ask before running stay on the Mac page
    /// unless used: Log Out never shows up on its own.
    static func macKeys(document: DeckDocument, habits: HabitLog?, at now: Double) -> [DeckKey] {
        let keys = document.macPage?.keys ?? ShortcutShelves.defaultMacKeys
        let order = Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1.id, $0) })
        func preference(_ key: DeckKey) -> Int {
            defaultMacOrder.firstIndex(of: key.id) ?? (defaultMacOrder.count + (order[key.id] ?? 0))
        }
        func used(_ key: DeckKey) -> Double {
            habits?.keys[key.id]?.total(at: now) ?? 0
        }
        return keys
            .filter { !($0.confirm && used($0) < minimumHabit && $0.id != ShortcutShelves.MacCommand.lockScreen.keyID) }
            .sorted { lhs, rhs in
                let l = used(lhs) >= minimumHabit ? used(lhs) : 0
                let r = used(rhs) >= minimumHabit ? used(rhs) : 0
                if l != r { return l > r }
                return preference(lhs) < preference(rhs)
            }
    }
}
