//
//  ShortcutLabel.swift
//  PixelHandCore
//
//  What an imported shortcut reads as on a chip, a deck key and a row of
//  the Shortcuts sheet (`08-Deck-Rethink.md` §4): the menu path and the
//  app's name stripped ("WhatsApp › Quit WhatsApp" → "Quit"), the menu as
//  a caption only when two keys on the same page would read the same, and
//  a category glyph from the title and menu, so keys don't all draw the
//  same keyboard placeholder.
//

import Foundation

/// The kind of command a shortcut is, for its glyph.
public enum ShortcutCategory: String, Sendable, CaseIterable, Equatable {
    case tab
    case window
    case find
    case send
    case run
    case navigate
    case view
    case share
    case edit
    case new
    case close
    case settings
    case lock
    case other

    /// The board name of the 9 × 9 glyph this category draws.
    public var glyphName: String {
        switch self {
        case .tab: "pip"
        case .window: "screen"
        case .find: "search"
        case .send: "send"
        case .run: "run"
        case .navigate: "arrowR"
        case .view: "region"
        case .share: "share"
        case .edit: "type"
        case .new: "plus"
        case .close: "close"
        case .settings: "settings"
        case .lock: "lock"
        case .other: "keyboard"
        }
    }

    /// The glyph itself (the keyboard when the set lacks the name).
    public var glyph: GlyphBitmap {
        PixelGlyphs.named(glyphName) ?? PixelGlyphs.keyboard
    }
}

/// A shortcut's face: a short title, an optional menu caption, a category.
public struct ShortcutLabel: Sendable, Equatable {
    public var title: String
    /// The menu, shown under the title only when another key on the same
    /// page has the same title.
    public var caption: String?
    public var category: ShortcutCategory

    public init(title: String, caption: String? = nil, category: ShortcutCategory) {
        self.title = title
        self.caption = caption
        self.category = category
    }

    public var glyph: GlyphBitmap { category.glyph }

    // MARK: Title

    /// `displayName` without its menu path and without the app's name:
    /// "Apple › Force Quit Claude" → "Force Quit Claude" (no app name
    /// given), "WhatsApp › Quit WhatsApp" with `appName` "WhatsApp" →
    /// "Quit". Never returns an empty string: when stripping would leave
    /// nothing, the last path component stays.
    public static func title(_ displayName: String, appName: String?) -> String {
        let leaf = (MenuPath.path(fromDisplayName: displayName)?.last ?? displayName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let appName = appName?.trimmingCharacters(in: .whitespacesAndNewlines), !appName.isEmpty else {
            return leaf.isEmpty ? displayName : leaf
        }
        let stripped = strip(appName, from: leaf)
        return stripped.isEmpty ? leaf : stripped
    }

    /// `leaf` without `appName` as a whole word at its end or start
    /// ("Hide Safari", "Safari Help"), compared without case.
    static func strip(_ appName: String, from leaf: String) -> String {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var out = leaf
        if out.count > appName.count, let range = out.range(of: " " + appName, options: options.union(.anchored).union(.backwards)) {
            out.removeSubrange(range)
        } else if out.count > appName.count, let range = out.range(of: appName + " ", options: options.union(.anchored)) {
            out.removeSubrange(range)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Category

    /// The category for a title (already stripped) and its menu.
    public static func category(title: String, menu: String?) -> ShortcutCategory {
        let t = DeckSuggestionRanker.normalizedTitle(title)
        let m = DeckSuggestionRanker.normalizedTitle(menu ?? "")
        func has(_ words: [String]) -> Bool { words.contains { t.contains($0) } }
        func starts(_ words: [String]) -> Bool { words.contains { t == $0 || t.hasPrefix($0 + " ") } }

        if has(["lock screen", "log out"]) { return .lock }
        if has(["settings", "preferences"]) { return .settings }
        if starts(["close", "quit", "force quit"]) { return .close }
        if starts(["go back", "go forward", "back", "forward"]) && m != "message" && m != "conversation" { return .navigate }
        if has(["find", "search", "look up"]) { return .find }
        if has(["tab"]) { return .tab }
        if starts(["new"]) { return .new }
        if has(["send", "reply", "forward", "message", "post", "mark as read"]) { return .send }
        if has(["share", "export", "airdrop", "print", "copy link"]) { return .share }
        if starts(["run", "build", "test", "play", "pause", "stop", "start", "record", "analyze", "profile"]) { return .run }
        if has(["back", "next", "previous", "go to", "jump", "open quickly", "go back", "go forward", "home"]) { return .navigate }
        if has(["window", "full screen", "minimi", "tile", "move to"]) { return .window }
        if has(["show", "hide", "toggle", "sidebar", "zoom", "actual size", "reader", "view", "inspector", "panel"]) { return .view }
        if has(["copy", "paste", "cut", "undo", "redo", "select", "delete", "bold", "italic", "underline", "rename", "duplicate", "format"]) { return .edit }

        switch m {
        case "window": return .window
        case "view": return .view
        case "edit", "format": return .edit
        case "go", "history", "navigate": return .navigate
        case "tab", "tabs": return .tab
        case "product", "debug", "run": return .run
        default: return .other
        }
    }

    // MARK: Pages

    /// The labels for one page's keys, in order: each title stripped, and
    /// the menu added as a caption to every key whose title another key on
    /// the page shares.
    public static func labels(for items: [(displayName: String, menu: String?)], appName: String?) -> [ShortcutLabel] {
        let titles = items.map { title($0.displayName, appName: appName) }
        var counts: [String: Int] = [:]
        for t in titles { counts[DeckSuggestionRanker.normalizedTitle(t), default: 0] += 1 }
        return zip(items, titles).map { item, t in
            let menu = item.menu.flatMap { $0.isEmpty ? nil : $0 }
                ?? MenuPath.path(fromDisplayName: item.displayName)?.first
            let shared = (counts[DeckSuggestionRanker.normalizedTitle(t)] ?? 0) > 1
            return ShortcutLabel(title: t, caption: shared ? menu : nil, category: category(title: t, menu: menu))
        }
    }

    /// One key's label on its own (no caption).
    public static func make(displayName: String, menu: String?, appName: String?) -> ShortcutLabel {
        let t = title(displayName, appName: appName)
        let resolvedMenu = menu ?? MenuPath.path(fromDisplayName: displayName)?.first
        return ShortcutLabel(title: t, category: category(title: t, menu: resolvedMenu))
    }
}

extension DeckGlyphs {
    /// What `key` draws on the deck and the strip: as `resolve`, except a
    /// shortcut key that would draw the generic keyboard draws its
    /// category's glyph instead (§4: never the same placeholder on every
    /// key).
    public static func resolveForDisplay(_ key: DeckKey) -> ResolvedKeyGlyph {
        let resolved = resolve(key)
        // Build 38 (VG-011): an Action draws its own kind (an app's icon,
        // Ask, Type, a Mac action), not the Type or Build placeholder that
        // every Action key had.
        if ActionKeyGlyph.usesActionGlyph(key, resolved: resolved), case let .sequence(steps) = key.action {
            return ActionKeyGlyph.glyph(for: steps)
        }
        guard case let .pixel(bitmap) = resolved, bitmap == PixelGlyphs.keyboard else { return resolved }
        switch key.action {
        case .shortcut, .appShortcut, .menuCommand:
            let label = ShortcutLabel.make(displayName: key.label, menu: key.category, appName: nil)
            return .pixel(label.glyph)
        default:
            return resolved
        }
    }
}
