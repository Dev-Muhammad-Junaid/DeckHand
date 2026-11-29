//
//  ShortcutUsage.swift
//  PixelHandCore
//
//  Local press counts per app per key, the biggest signal in the
//  essentials ranking (`08-Deck-Rethink.md` §3). Each press adds 1 to the
//  key's weight; the weight halves every 14 days, so what the user does
//  now outranks what they did last month.
//
//  Privacy: the counts stay on the device. The iOS store keeps them in its
//  own defaults (never the deck document, which the share extension and
//  widgets read; never synced to the Mac). `description` and the mirror
//  show only sizes, so a log line or a diagnostics dump never carries which
//  keys someone presses.
//

import Foundation

public struct ShortcutUsage: Codable, Sendable, Equatable {
    /// A press's weight halves after this long.
    public static let halfLife: TimeInterval = 14 * 24 * 60 * 60
    /// Weights below this are dropped when pruning (about 80 days after a
    /// single press).
    public static let floor = 0.02
    public static let maxApps = 200
    public static let maxKeysPerApp = 300
    static let maxIDBytes = 512

    public struct Entry: Codable, Sendable, Equatable {
        /// The decayed press count at `updated`.
        public var weight: Double
        /// `Date.timeIntervalSinceReferenceDate` of the last change.
        public var updated: Double

        public init(weight: Double, updated: Double) {
            self.weight = weight
            self.updated = updated
        }
    }

    /// Bundle ID → key ID → entry.
    public private(set) var apps: [String: [String: Entry]]

    public init(apps: [String: [String: Entry]] = [:]) {
        self.apps = apps
    }

    /// `weight` decayed from `from` to `to` (no growth when time runs
    /// backwards, as after a clock change).
    public static func decayed(_ weight: Double, from: Double, to: Double) -> Double {
        let elapsed = max(0, to - from)
        return weight * pow(0.5, elapsed / halfLife)
    }

    /// Records one press of `keyID` on `bundleID` at `date`.
    public mutating func record(bundleID: String, keyID: String, at date: Date) {
        guard Self.isID(bundleID), Self.isID(keyID) else { return }
        let now = date.timeIntervalSinceReferenceDate
        var keys = apps[bundleID] ?? [:]
        let previous = keys[keyID].map { Self.decayed($0.weight, from: $0.updated, to: now) } ?? 0
        keys[keyID] = Entry(weight: previous + 1, updated: now)
        if keys.count > Self.maxKeysPerApp {
            keys = Self.strongest(keys, at: now, limit: Self.maxKeysPerApp)
        }
        apps[bundleID] = keys
        if apps.count > Self.maxApps {
            prune(at: date)
            if apps.count > Self.maxApps {
                // Drop the apps used least recently.
                let keep = apps.sorted { lhs, rhs in
                    let l = lhs.value.values.map(\.updated).max() ?? 0
                    let r = rhs.value.values.map(\.updated).max() ?? 0
                    return l != r ? l > r : lhs.key < rhs.key
                }.prefix(Self.maxApps)
                apps = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
            }
        }
    }

    /// The decayed weight of `keyID` on `bundleID` at `date` (0 if never
    /// pressed).
    public func weight(bundleID: String, keyID: String, at date: Date) -> Double {
        guard let entry = apps[bundleID]?[keyID] else { return 0 }
        return Self.decayed(entry.weight, from: entry.updated, to: date.timeIntervalSinceReferenceDate)
    }

    /// Every key's decayed weight on `bundleID` at `date`.
    public func weights(bundleID: String, at date: Date) -> [String: Double] {
        let now = date.timeIntervalSinceReferenceDate
        return (apps[bundleID] ?? [:]).mapValues { Self.decayed($0.weight, from: $0.updated, to: now) }
    }

    /// Drops weights that decayed below `floor`, and apps left empty.
    public mutating func prune(at date: Date) {
        let now = date.timeIntervalSinceReferenceDate
        var out: [String: [String: Entry]] = [:]
        for (bundleID, keys) in apps {
            let kept = keys.filter { Self.decayed($0.value.weight, from: $0.value.updated, to: now) >= Self.floor }
            if !kept.isEmpty { out[bundleID] = kept }
        }
        apps = out
    }

    /// Forgets every count.
    public mutating func removeAll() {
        apps = [:]
    }

    public var isEmpty: Bool { apps.isEmpty }

    // MARK: Storage

    /// Reads stored counts; damaged or oversized data reads as empty, and
    /// what comes back is bounded and has only valid IDs and finite,
    /// non-negative weights.
    public static func decode(_ data: Data?) -> ShortcutUsage {
        guard let data, data.count <= 1_048_576,
              let raw = try? JSONDecoder().decode(ShortcutUsage.self, from: data) else { return ShortcutUsage() }
        var apps: [String: [String: Entry]] = [:]
        for (bundleID, keys) in raw.apps where isID(bundleID) {
            guard apps.count < maxApps else { break }
            var kept: [String: Entry] = [:]
            for (keyID, entry) in keys where isID(keyID) && entry.weight.isFinite && entry.weight >= 0 && entry.updated.isFinite {
                guard kept.count < maxKeysPerApp else { break }
                kept[keyID] = entry
            }
            if !kept.isEmpty { apps[bundleID] = kept }
        }
        return ShortcutUsage(apps: apps)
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

    static func strongest(_ keys: [String: Entry], at now: Double, limit: Int) -> [String: Entry] {
        let sorted = keys.sorted { lhs, rhs in
            let l = decayed(lhs.value.weight, from: lhs.value.updated, to: now)
            let r = decayed(rhs.value.weight, from: rhs.value.updated, to: now)
            return l != r ? l > r : lhs.key < rhs.key
        }
        return Dictionary(uniqueKeysWithValues: sorted.prefix(limit).map { ($0.key, $0.value) })
    }
}

// Never print which keys were pressed: logs and diagnostics see sizes only.
extension ShortcutUsage: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        "ShortcutUsage(\(apps.count) apps, \(apps.values.reduce(0) { $0 + $1.count }) keys)"
    }

    public var debugDescription: String { description }

    public var customMirror: Mirror {
        Mirror(self, children: ["apps": apps.count], displayStyle: .struct)
    }
}
