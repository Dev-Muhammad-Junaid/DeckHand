//
//  HabitLog.swift
//  PixelHandCore
//
//  What the Now page learns on the device (`08-Deck-Rethink.md` §7): which
//  app the user usually opens after the current one (front-app changes),
//  and which keys they press at each hour of the day. Every weight halves
//  every 14 days, like `ShortcutUsage`, so last month fades.
//
//  Privacy: the log stays on the device. The iOS store keeps it in its own
//  defaults (never the deck document, never synced to the Mac), and
//  `description` and the mirror show only sizes, so a log line or a
//  diagnostics dump never carries which apps or keys someone uses.
//

import Foundation

public struct HabitLog: Codable, Sendable, Equatable {
    /// A weight halves after this long (`ShortcutUsage.halfLife`).
    public static let halfLife: TimeInterval = ShortcutUsage.halfLife
    /// Weights below this are dropped when pruning.
    public static let floor = 0.02
    public static let maxApps = 200
    public static let maxNextApps = 40
    public static let maxKeys = 400
    /// Press times kept per key, for "used 9× this week".
    public static let maxRecent = 64
    public static let week: TimeInterval = 7 * 24 * 60 * 60
    static let maxIDBytes = 512

    /// A decayed count.
    public struct Weight: Codable, Sendable, Equatable {
        /// The decayed count at `updated`.
        public var weight: Double
        /// `Date.timeIntervalSinceReferenceDate` of the last change.
        public var updated: Double

        public init(weight: Double, updated: Double) {
            self.weight = weight
            self.updated = updated
        }

        public func value(at now: Double) -> Double {
            HabitLog.decayed(weight, from: updated, to: now)
        }
    }

    /// One key's presses.
    public struct KeyHabit: Codable, Sendable, Equatable {
        /// The app the key works in (`nil` for keys that work anywhere).
        public var bundleID: String?
        /// Decayed presses per local hour of day (24 buckets), at `updated`.
        public var hours: [Double]
        public var updated: Double
        /// Times of the latest presses (newest last, at most `maxRecent`).
        public var recent: [Double]

        public init(bundleID: String? = nil, hours: [Double] = Array(repeating: 0, count: 24), updated: Double = 0, recent: [Double] = []) {
            self.bundleID = bundleID
            self.hours = hours
            self.updated = updated
            self.recent = recent
        }

        /// All hours' presses, decayed to `now`.
        public func total(at now: Double) -> Double {
            HabitLog.decayed(hours.reduce(0, +), from: updated, to: now)
        }

        /// Presses at `hour`, with half the neighbouring hours', decayed
        /// to `now`: a key used at 13:55 still counts at 14:05.
        public func around(hour: Int, at now: Double) -> Double {
            guard hours.count == 24 else { return 0 }
            let h = ((hour % 24) + 24) % 24
            let raw = hours[h] + 0.5 * (hours[(h + 23) % 24] + hours[(h + 1) % 24])
            return HabitLog.decayed(raw, from: updated, to: now)
        }

        /// Presses in the 7 days up to `now`.
        public func uses(inWeekBefore now: Double) -> Int {
            recent.filter { $0 <= now && now - $0 < HabitLog.week }.count
        }
    }

    /// Front app → the app opened next → weight.
    public private(set) var switches: [String: [String: Weight]]
    /// Key ID → its presses.
    public private(set) var keys: [String: KeyHabit]

    public init(switches: [String: [String: Weight]] = [:], keys: [String: KeyHabit] = [:]) {
        self.switches = switches
        self.keys = keys
    }

    /// `weight` decayed from `from` to `to` (no growth when time runs
    /// backwards).
    public static func decayed(_ weight: Double, from: Double, to: Double) -> Double {
        ShortcutUsage.decayed(weight, from: from, to: to)
    }

    // MARK: Record

    /// The front app changed from `from` to `to`.
    public mutating func recordSwitch(from: String?, to: String?, at date: Date) {
        guard let from, let to, from != to, Self.isID(from), Self.isID(to) else { return }
        let now = date.timeIntervalSinceReferenceDate
        var next = switches[from] ?? [:]
        let previous = next[to]?.value(at: now) ?? 0
        next[to] = Weight(weight: previous + 1, updated: now)
        if next.count > Self.maxNextApps {
            let kept = next.sorted { lhs, rhs in
                let l = lhs.value.value(at: now), r = rhs.value.value(at: now)
                return l != r ? l > r : lhs.key < rhs.key
            }.prefix(Self.maxNextApps)
            next = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        switches[from] = next
        if switches.count > Self.maxApps {
            prune(at: date)
            if switches.count > Self.maxApps {
                let kept = switches.sorted { lhs, rhs in
                    let l = lhs.value.values.map(\.updated).max() ?? 0
                    let r = rhs.value.values.map(\.updated).max() ?? 0
                    return l != r ? l > r : lhs.key < rhs.key
                }.prefix(Self.maxApps)
                switches = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
            }
        }
    }

    /// One press of `keyID` (working in `bundleID`, or anywhere) at `date`,
    /// in `calendar`'s local hour.
    public mutating func recordPress(keyID: String, bundleID: String?, at date: Date, calendar: Calendar = .current) {
        guard Self.isID(keyID) else { return }
        if let bundleID, !Self.isID(bundleID) { return }
        let now = date.timeIntervalSinceReferenceDate
        let hour = calendar.component(.hour, from: date)
        var habit = keys[keyID] ?? KeyHabit(bundleID: bundleID, updated: now)
        if habit.hours.count != 24 { habit.hours = Array(repeating: 0, count: 24) }
        let factor = Self.decayed(1, from: habit.updated, to: now)
        habit.hours = habit.hours.map { $0 * factor }
        habit.hours[((hour % 24) + 24) % 24] += 1
        habit.updated = max(habit.updated, now)
        habit.bundleID = bundleID
        habit.recent = Array((habit.recent.filter { now - $0 < Self.week } + [now]).suffix(Self.maxRecent))
        keys[keyID] = habit
        if keys.count > Self.maxKeys {
            let kept = keys.sorted { lhs, rhs in
                let l = lhs.value.total(at: now), r = rhs.value.total(at: now)
                return l != r ? l > r : lhs.key < rhs.key
            }.prefix(Self.maxKeys)
            keys = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
    }

    // MARK: Read

    /// The apps opened after `bundleID`, strongest first, with their
    /// decayed counts.
    public func nextApps(after bundleID: String, at date: Date) -> [(bundleID: String, weight: Double)] {
        let now = date.timeIntervalSinceReferenceDate
        return (switches[bundleID] ?? [:])
            .map { (bundleID: $0.key, weight: $0.value.value(at: now)) }
            .filter { $0.bundleID != bundleID }
            .sorted { $0.weight != $1.weight ? $0.weight > $1.weight : $0.bundleID < $1.bundleID }
    }

    // MARK: Maintenance

    /// Drops weights that decayed below `floor`, old press times, and
    /// what is left empty.
    public mutating func prune(at date: Date) {
        let now = date.timeIntervalSinceReferenceDate
        var kept: [String: [String: Weight]] = [:]
        for (from, next) in switches {
            let alive = next.filter { $0.value.value(at: now) >= Self.floor }
            if !alive.isEmpty { kept[from] = alive }
        }
        switches = kept
        var keptKeys: [String: KeyHabit] = [:]
        for (id, var habit) in keys where habit.total(at: now) >= Self.floor {
            habit.recent = habit.recent.filter { now - $0 < Self.week }
            keptKeys[id] = habit
        }
        keys = keptKeys
    }

    /// Forgets everything ("Clear what Pixel Hand learned").
    public mutating func removeAll() {
        switches = [:]
        keys = [:]
    }

    public var isEmpty: Bool { switches.isEmpty && keys.isEmpty }

    // MARK: Storage

    /// Reads a stored log; damaged or oversized data reads as empty, and
    /// what comes back is bounded, with valid IDs and finite, non-negative
    /// weights.
    public static func decode(_ data: Data?) -> HabitLog {
        guard let data, data.count <= 2_097_152,
              let raw = try? JSONDecoder().decode(HabitLog.self, from: data) else { return HabitLog() }
        var switches: [String: [String: Weight]] = [:]
        for (from, next) in raw.switches where isID(from) {
            guard switches.count < maxApps else { break }
            var kept: [String: Weight] = [:]
            for (to, weight) in next where isID(to) && to != from && isValid(weight.weight) && weight.updated.isFinite {
                guard kept.count < maxNextApps else { break }
                kept[to] = weight
            }
            if !kept.isEmpty { switches[from] = kept }
        }
        var keys: [String: KeyHabit] = [:]
        for (id, habit) in raw.keys where isID(id) {
            guard keys.count < maxKeys else { break }
            guard habit.hours.count == 24, habit.hours.allSatisfy(isValid), habit.updated.isFinite,
                  habit.bundleID.map(isID) ?? true else { continue }
            var clean = habit
            clean.recent = Array(habit.recent.filter(\.isFinite).suffix(maxRecent))
            keys[id] = clean
        }
        return HabitLog(switches: switches, keys: keys)
    }

    public func encoded() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(self)
    }

    // MARK: Helpers

    static func isID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= maxIDBytes
    }

    static func isValid(_ weight: Double) -> Bool {
        weight.isFinite && weight >= 0
    }
}

// Never print which apps or keys were used: logs and diagnostics see sizes
// only.
extension HabitLog: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        "HabitLog(\(switches.count) apps, \(keys.count) keys)"
    }

    public var debugDescription: String { description }

    public var customMirror: Mirror {
        Mirror(self, children: ["apps": switches.count, "keys": keys.count], displayStyle: .struct)
    }
}

extension HabitLog.KeyHabit: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "KeyHabit(\(recent.count) recent)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["recent": recent.count], displayStyle: .struct)
    }
}
