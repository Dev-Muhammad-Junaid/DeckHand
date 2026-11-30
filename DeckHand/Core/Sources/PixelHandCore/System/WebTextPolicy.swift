//
//  WebTextPolicy.swift
//  PixelHandCore
//
//  Live text sync, Phase 2 (protocol 18): web and Electron text, off by
//  default, allowed per app (`DECISIONS.md` 2026-11-27,
//  `RD-live-sync-and-caret.md` §1.1, §1.3, "Phase 2"). The Mac's rules,
//  kept pure so they're tested here:
//
//  - which apps may be allowed at all (`canAllow`): never a Chromium
//    browser (its text needs `AXEnhancedUserInterface`, never set), a
//    terminal, an auth prompt or System Settings;
//  - the allow list (`WebTextAllowList`): allowed and denied apps, both
//    remembered, persisted by the Mac app; Remove forgets either;
//  - the Mac's answer to `allowTextReading` (`decide`): ask, answer from
//    memory, or refuse;
//  - how a web field may be written (`writeAccess`): select then type, as
//    Phase 1, where the caret can be placed; else typing at the Mac's
//    caret while the text is mirrored read-only;
//  - `AXManualAccessibility` claims (`ManualAccessibilityClaims`): who
//    turned it on for which process, so it goes off when the last one is
//    done and never under someone else's feet.
//
//  Secure fields stay secure inside an allowed app: `TextSyncPolicy`
//  runs `SecureFieldPolicy` before any of this.
//

import Foundation

/// Whether an app's web text may be read.
public enum WebTextPermission: String, Codable, Sendable, Hashable, CaseIterable {
    /// Never decided: off (the default).
    case off
    case allowed
    /// Don't Allow, remembered.
    case denied
}

public enum WebTextPolicy {
    /// How long the Mac's confirmation waits for a click.
    public static let promptTimeout: Double = 60
    /// Longest bundle ID accepted from a remote.
    public static let maxBundleIDLength = 255

    /// Electron apps known by bundle ID. The Mac also recognises any app
    /// that bundles `Electron Framework.framework`; this list is the
    /// fallback when the bundle can't be looked at. App-side list; Loom
    /// knows nothing of it.
    public static let electronBundleIDs: Set<String> = [
        "com.anthropic.claudefordesktop",
        "com.tinyspeck.slackmacgap",
        "com.microsoft.VSCode",
        "com.microsoft.VSCodeInsiders",
        "com.vscodium",
        "com.todesktop.230313mzl4w4u92", // Cursor
        "com.hnc.Discord",
        "notion.id",
        "md.obsidian",
        "com.figma.Desktop",
        "com.linear",
        "com.github.GitHubClient",
        "com.spotify.client",
    ]

    /// A plausible bundle ID: reverse-DNS letters, digits, `.`, `-`, `_`,
    /// at least one dot, at most `maxBundleIDLength`.
    public static func isValidBundleID(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= maxBundleIDLength, value.contains("."),
              !value.hasPrefix("."), !value.hasSuffix("."), !value.contains("..") else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", ".", "-", "_": true
            default: false
            }
        }
    }

    /// Whether the app may be put on the allow list at all.
    public static func canAllow(bundleID: String?) -> Bool {
        guard let bundleID, isValidBundleID(bundleID) else { return false }
        if TextSyncPolicy.chromiumBundleIDs.contains(bundleID) { return false }
        if TextSyncPolicy.terminalBundleIDs.contains(bundleID) { return false }
        if SecureFieldPolicy.isAuthProcess(bundleID: bundleID, name: nil) { return false }
        if SecureFieldPolicy.settingsBundleIDs.contains(bundleID) { return false }
        return true
    }

    /// Whether the app is Electron: its bundle has the framework (the Mac
    /// looks), or it's a known one.
    public static func isElectron(bundleID: String?, bundlesElectronFramework: Bool) -> Bool {
        if bundlesElectronFramework { return true }
        guard let bundleID else { return false }
        return electronBundleIDs.contains(bundleID)
    }

    /// The engine a web field's text comes from.
    public static func engine(isElectron: Bool) -> TextEngine {
        isElectron ? .electron : .webKit
    }

    // MARK: Writing

    /// How the Mac read a web field.
    public enum ReadPath: String, Sendable, Hashable {
        /// `<input>` / `<textarea>`: `AXValue` and `AXSelectedTextRange`.
        case control
        /// `contenteditable`: text markers (`AXSelectedTextMarkerRange`,
        /// `AXStringForTextMarkerRange`, …).
        case markers
    }

    /// `canSetSelection` and `canEdit` for a field the Mac read.
    ///
    /// - Native fields: as Phase 1.
    /// - Web controls: Accessibility sets the selection where it says it
    ///   can; else arrow keys from the caret it read (WebKit) — but an
    ///   Electron control whose selection can't be set types at the caret.
    /// - `contenteditable` in WebKit: arrow keys from the caret the markers
    ///   report, confirmed by a fresh read (`TextSelectionPlacement`).
    /// - `contenteditable` in Electron: typing goes in at the Mac's caret
    ///   and the text is mirrored read-only (`canEdit == false`). Arrow keys
    ///   aren't trusted there: rich editors give them meanings of their own
    ///   (Slack's ↑ in an empty box edits the last message, Notion's moves
    ///   between blocks).
    /// - The caret not known: read-only mirror, typing at the caret.
    /// - Not editable at all: nothing goes as an edit.
    public static func writeAccess(
        engine: TextEngine,
        path: ReadPath,
        axSelectionSettable: Bool,
        caretKnown: Bool,
        editable: Bool
    ) -> (canSetSelection: Bool, canEdit: Bool) {
        guard editable else { return (false, false) }
        switch engine {
        case .native:
            return (axSelectionSettable, true)
        case .webKit:
            guard caretKnown else { return (false, false) }
            switch path {
            case .control: return (axSelectionSettable, true)
            case .markers: return (false, true)
            }
        case .electron:
            guard caretKnown else { return (false, false) }
            switch path {
            case .control: return axSelectionSettable ? (true, true) : (false, false)
            case .markers: return (false, false)
            }
        }
    }

    // MARK: Requests

    /// What the Mac does with an `allowTextReading(app:)`.
    public enum Decision: Equatable, Sendable {
        /// Show the confirmation (and answer `asking`).
        case prompt
        /// The same app is being asked about already: answer `asking`, and
        /// this remote hears the decision too.
        case join
        /// Answer now; nothing is shown.
        case answer(TextReadingOutcome)
    }

    /// The Mac's decision for a request from a remote.
    ///
    /// - Parameters:
    ///   - bundleID: what the remote named.
    ///   - current: what the Mac last reported about its focused field (the
    ///     request must name the app whose web text is off now).
    ///   - list: the allow list.
    ///   - lock: the Mac's lock state.
    ///   - asking: the app the Mac's confirmation is showing for, if any.
    public static func decide(
        bundleID: String,
        current: TextReadability?,
        list: WebTextAllowList,
        lock: MacLockState,
        asking: String?
    ) -> Decision {
        if lock.isLocked { return .answer(.refused(reason: .locked)) }
        guard canAllow(bundleID: bundleID) else { return .answer(.refused(reason: .unsupported)) }
        switch list.permission(for: bundleID) {
        case .allowed: return .answer(.allowed)
        case .denied: return .answer(.denied)
        case .off: break
        }
        guard case let .webOff(_, currentID?, _) = current, currentID == bundleID else {
            return .answer(.refused(reason: .notInFront))
        }
        if let asking {
            return asking == bundleID ? .join : .answer(.refused(reason: .busy))
        }
        return .prompt
    }
}

// MARK: - The allow list

/// The Mac's list of apps whose web text may be read (Mac › Settings ›
/// Privacy, "Show text from web apps"), and those it was told not to read.
/// Persisted by the Mac app as JSON; nothing here is text from a field.
public struct WebTextAllowList: Codable, Sendable, Hashable {
    public struct Entry: Codable, Sendable, Hashable, Identifiable {
        public var bundleID: String
        /// The app's name when it was decided, for the list.
        public var name: String
        public var allowed: Bool
        public var decidedAt: Date

        public var id: String { bundleID }

        public init(bundleID: String, name: String, allowed: Bool, decidedAt: Date) {
            self.bundleID = bundleID
            self.name = name
            self.allowed = allowed
            self.decidedAt = decidedAt
        }
    }

    /// Most apps kept (oldest decisions go first).
    public static let maxEntries = 200

    public private(set) var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = []
        for entry in entries { record(entry) }
    }

    public func permission(for bundleID: String?) -> WebTextPermission {
        guard let bundleID, let entry = entries.first(where: { $0.bundleID == bundleID }) else { return .off }
        guard WebTextPolicy.canAllow(bundleID: bundleID) else { return .off }
        return entry.allowed ? .allowed : .denied
    }

    /// Allowed apps, by name.
    public var allowed: [Entry] {
        entries.filter(\.allowed).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Apps someone said no to, by name.
    public var denied: [Entry] {
        entries.filter { !$0.allowed }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Remembers a decision (replacing an earlier one for the app). Apps
    /// that can't be allowed are ignored.
    public mutating func record(bundleID: String, name: String, allowed: Bool, at date: Date) {
        record(Entry(bundleID: bundleID, name: name, allowed: allowed, decidedAt: date))
    }

    private mutating func record(_ entry: Entry) {
        guard WebTextPolicy.canAllow(bundleID: entry.bundleID) else { return }
        entries.removeAll { $0.bundleID == entry.bundleID }
        var clean = entry
        let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.name = name.isEmpty ? entry.bundleID : String(name.prefix(80))
        entries.append(clean)
        if entries.count > Self.maxEntries {
            entries.sort { $0.decidedAt < $1.decidedAt }
            entries.removeFirst(entries.count - Self.maxEntries)
        }
    }

    /// Forgets the app (Remove): its web text is off again, and the next
    /// request asks again.
    @discardableResult
    public mutating func remove(_ bundleID: String) -> Bool {
        let before = entries.count
        entries.removeAll { $0.bundleID == bundleID }
        return entries.count != before
    }

    // MARK: Storage

    /// The Mac's `UserDefaults` key.
    public static let storageKey = "privacy.webTextAllowList"

    public func encoded() -> Data? {
        try? JSONEncoder().encode(entries)
    }

    /// Reads stored entries; anything unreadable or not allowable is
    /// dropped, never trusted.
    public static func decode(_ data: Data?) -> WebTextAllowList {
        guard let data, let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            return WebTextAllowList()
        }
        return WebTextAllowList(entries: entries)
    }
}

// MARK: - AXManualAccessibility claims

/// Who wants `AXManualAccessibility` on for which process. Electron builds
/// its Accessibility tree only for assistive tools; the Mac turns the
/// attribute on for the loupe's geometry (OT-12) and for reading an
/// allowed app's text while Live is open (Phase 2). Each holder claims
/// and releases; the attribute is turned off only when the last holder
/// is done, and only where Pixel Hand turned it on (not where another
/// assistive tool had it on already). `AXEnhancedUserInterface` is never
/// set.
public struct ManualAccessibilityClaims: Sendable, Hashable {
    public enum Holder: String, Sendable, Hashable, CaseIterable {
        /// The focus tracker (the loupe's geometry).
        case focusGeometry
        /// Live text sync for an allowed app.
        case liveText
    }

    /// What the Mac must do to the app element.
    public enum Action: Equatable, Sendable {
        case none
        case turnOn
        case turnOff
    }

    private var holders: [Int32: Set<Holder>] = [:]
    /// Processes where Pixel Hand turned the attribute on.
    public private(set) var turnedOn: Set<Int32> = []

    public init() {}

    /// `holder` wants the attribute on for `pid`. `alreadyOn`: the
    /// attribute reads on before Pixel Hand set it (another tool, or an
    /// earlier holder).
    public mutating func claim(_ holder: Holder, pid: Int32, alreadyOn: Bool) -> Action {
        let first = holders[pid, default: []].isEmpty
        holders[pid, default: []].insert(holder)
        guard first, !turnedOn.contains(pid), !alreadyOn else { return .none }
        return .turnOn
    }

    /// The Mac set it: remember it's ours to turn off.
    public mutating func didTurnOn(pid: Int32) {
        turnedOn.insert(pid)
    }

    /// `holder` is done with `pid`.
    public mutating func release(_ holder: Holder, pid: Int32) -> Action {
        guard var set = holders[pid], set.remove(holder) != nil else { return .none }
        holders[pid] = set.isEmpty ? nil : set
        guard set.isEmpty, turnedOn.remove(pid) != nil else { return .none }
        return .turnOff
    }

    /// `holder` is done with every process (Live closed, the loupe
    /// stopped): the processes to turn off.
    public mutating func releaseAll(_ holder: Holder) -> [Int32] {
        holders.keys.sorted().filter { release(holder, pid: $0) == .turnOff }
    }

    /// A process ended: forget it.
    public mutating func forget(pid: Int32) {
        holders[pid] = nil
        turnedOn.remove(pid)
    }

    public func holders(of pid: Int32) -> Set<Holder> { holders[pid] ?? [] }
}

// MARK: - The Mac's words

/// What the Mac's confirmation and its Settings say (protocol 18).
public enum WebTextPromptCopy {
    /// "Show Claude's text on your iPad?"
    public static func title(app: String, device: String? = nil) -> String {
        "Show \(app)'s text on \(device.map { "“\($0)”" } ?? "your iPad")?"
    }

    /// The confirmation's body: who asks, what it means, and where to
    /// change it.
    public static func body(app: String, devices: [String]) -> String {
        let who: String = switch devices.count {
        case 0: "A device"
        case 1: devices[0]
        default: devices.dropLast().joined(separator: ", ") + " and " + devices[devices.count - 1]
        }
        let verb = devices.count > 1 ? "ask" : "asks"
        return "\(who) \(verb) to show the text of \(app)'s fields while its Type panel's Live field is open. Password fields stay hidden. You can change this in Pixel Hand's Settings › Privacy."
    }

    public static let allow = "Allow"
    public static let deny = "Don't Allow"

    /// Settings › Privacy.
    public static let settingsTitle = "Show text from web apps"
    public static let settingsDetail = "Web pages and apps built on web technology (Safari, Claude, Slack, VS Code) share their text with Pixel Hand only when you allow them here or from the iPad. Chrome and other Chromium browsers can't share theirs. Password fields are never read."
    public static let settingsEmpty = "No apps yet. Tap Allow on the iPad's Type panel when it says web text is off, then confirm here on the Mac."
    public static let deniedTitle = "Not allowed"
}
