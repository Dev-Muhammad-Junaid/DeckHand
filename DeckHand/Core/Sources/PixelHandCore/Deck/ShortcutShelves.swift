//
//  ShortcutShelves.swift
//  PixelHandCore
//
//  Which shelf a shortcut belongs on (`08-Deck-Rethink.md` §2):
//
//  - Mac: what acts on the Mac, not the app (Lock Screen, Log Out, Force
//    Quit, Settings…, Spotlight, Mission Control, Show Desktop, anything
//    from the Apple menu). One Mac page, the last; never an app page or
//    the strip.
//  - More: what the keyboard or the window already covers, or what every
//    app has (Quit, Hide, Copy, Paste, a title and chord shared by 3+
//    apps). In the Shortcuts sheet, never on the page or the strip.
//  - Essential: everything else, ranked (`ShortcutRanking`) for the strip
//    (6) and the app's page (12); what doesn't fit is in More too.
//
//  The tables reuse `DeckSuggestionRanker`'s (`excluded`,
//  `genericEditing`), so Suggest and the shelves agree.
//

import Foundation

public enum ShortcutShelf: String, Sendable, Codable, Equatable, CaseIterable {
    case mac
    case essential
    case more
}

public enum ShortcutShelves {
    /// A title and chord imported for this many apps or more is generic.
    public static let genericAppThreshold = 3

    // MARK: Mac set

    /// The Mac keys this build knows, each with one canonical key.
    public enum MacCommand: String, Sendable, CaseIterable, Equatable {
        case lockScreen
        case logOut
        case forceQuit
        case forceQuitApp
        case settings
        case spotlight
        case missionControl
        case showDesktop

        /// The key the Mac page keeps for this command.
        public var key: DeckKey {
            switch self {
            case .lockScreen:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Lock Screen", glyph: .pixel(id: "lock")),
                               action: .shortcut(keys: ["ctrl", "cmd", "q"]), confirm: true)
            case .logOut:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Log Out", glyph: .pixel(id: "power")),
                               action: .shortcut(keys: ["shift", "cmd", "q"]), confirm: true)
            case .forceQuit:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Force Quit…", glyph: .pixel(id: "close")),
                               action: .shortcut(keys: ["option", "cmd", "escape"]))
            case .forceQuitApp:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Force Quit Front App", glyph: .pixel(id: "close")),
                               action: .shortcut(keys: ["option", "shift", "cmd", "escape"]), confirm: true)
            case .settings:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Settings…", glyph: .pixel(id: "settings")),
                               action: .shortcut(keys: ["cmd", ","]))
            case .spotlight:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: "Spotlight", glyph: .pixel(id: "search")),
                               action: .shortcut(keys: ["cmd", "space"]))
            case .missionControl:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: SystemMacro.missionControl.title), action: .system(action: .missionControl))
            case .showDesktop:
                return DeckKey(id: keyID, appearance: KeyAppearance(label: SystemMacro.showDesktop.title), action: .system(action: .showDesktop))
            }
        }

        /// Stable across devices and re-imports, so the Mac page dedupes.
        public var keyID: String { "mac.\(rawValue)" }
    }

    /// The Mac command a title (menu path allowed) and its menu stand for.
    public static func macCommand(title: String, menu: String?) -> MacCommand? {
        let t = DeckSuggestionRanker.normalizedTitle(ShortcutLabel.title(title, appName: nil))
        switch t {
        case "lock screen": return .lockScreen
        case "log out": return .logOut
        case "force quit": return .forceQuit
        case "settings", "preferences", "system settings", "system preferences": return .settings
        case "spotlight", "show spotlight search", "spotlight search": return .spotlight
        case "mission control": return .missionControl
        case "show desktop": return .showDesktop
        default: break
        }
        if t.hasPrefix("log out ") { return .logOut }
        if t.hasPrefix("force quit ") { return .forceQuitApp }
        return nil
    }

    /// Whether a shortcut belongs to the Mac group: a known Mac command, or
    /// anything from the Apple menu.
    public static func isMac(title: String, menu: String?) -> Bool {
        if macCommand(title: title, menu: menu) != nil { return true }
        let m = DeckSuggestionRanker.normalizedTitle(menu ?? MenuPath.path(fromDisplayName: title)?.first ?? "")
        return m == "apple"
    }

    /// The Mac page's key for an imported Apple-menu item this build has
    /// no canonical key for: the same chord, posted to whatever is in
    /// front (the Apple menu is in every app).
    public static func macKey(forUnknown binding: AppShortcutBinding) -> DeckKey {
        let title = ShortcutLabel.title(binding.displayName, appName: nil)
        let chord = DeckSuggestionRanker.chordFingerprint(binding.keys)
        return DeckKey(
            id: "mac.imported.\(chord)",
            appearance: KeyAppearance(label: String(title.prefix(DeckValidation.maxLabelLength))),
            action: .shortcut(keys: binding.keys),
            confirm: true,
            category: "Apple"
        )
    }

    /// The Mac page a deck gets: every known Mac command, in order.
    public static var defaultMacKeys: [DeckKey] {
        MacCommand.allCases.map(\.key)
    }

    // MARK: Generic

    /// A title (stripped of its app's name) and chord, compared without
    /// case and modifier order.
    public static func fingerprint(title: String, keys: [String]) -> String {
        DeckSuggestionRanker.normalizedTitle(title) + "|" + DeckSuggestionRanker.chordFingerprint(keys)
    }

    /// The fingerprints shared by `genericAppThreshold` apps or more.
    /// `apps` maps a bundle ID to its app's name and its shortcuts.
    public static func genericFingerprints(_ apps: [String: (name: String?, bindings: [AppShortcutBinding])]) -> Set<String> {
        var counts: [String: Int] = [:]
        for (_, app) in apps {
            let prints = Set(app.bindings.map { fingerprint(title: ShortcutLabel.title($0.displayName, appName: app.name), keys: $0.keys) })
            for print in prints { counts[print, default: 0] += 1 }
        }
        return Set(counts.filter { $0.value >= genericAppThreshold }.keys)
    }

    // MARK: Classify

    /// The shelf for one shortcut. `generic` comes from
    /// `genericFingerprints`; `appName` strips the app's name from titles
    /// ("Quit Safari").
    public static func shelf(
        title: String,
        menu: String?,
        keys: [String],
        appName: String?,
        generic: Set<String> = []
    ) -> ShortcutShelf {
        // The Apple menu's title is "Apple"; an app's own menu with no
        // category is not the Apple menu.
        let resolvedMenu = menu ?? MenuPath.path(fromDisplayName: title)?.first
        if macCommand(title: title, menu: resolvedMenu) != nil { return .mac }
        if DeckSuggestionRanker.normalizedTitle(resolvedMenu ?? "") == "apple" { return .mac }
        let short = ShortcutLabel.title(title, appName: appName)
        let normalized = DeckSuggestionRanker.normalizedTitle(short)
        let probe = AppShortcutBinding(id: "probe", bundleID: "probe", displayName: short, keys: keys, category: resolvedMenu)
        if DeckSuggestionRanker.isExcluded(probe) { return .more }
        if DeckSuggestionRanker.genericEditing.contains(normalized) { return .more }
        if generic.contains(fingerprint(title: short, keys: keys)) { return .more }
        return .essential
    }

    public static func shelf(_ binding: AppShortcutBinding, appName: String?, generic: Set<String> = []) -> ShortcutShelf {
        shelf(title: binding.displayName, menu: binding.category, keys: binding.keys, appName: appName, generic: generic)
    }
}
