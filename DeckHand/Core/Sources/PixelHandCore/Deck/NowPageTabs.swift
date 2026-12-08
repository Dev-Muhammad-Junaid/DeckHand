//
//  NowPageTabs.swift
//  PixelHandCore
//
//  The Deck's tabs since the Now page (`08-Deck-Rethink.md` §7): the right
//  column reads Now · Pages · Ask, and the Deck surface (iPhone, portrait
//  Deck) reads Now · Pages. Now is the default everywhere; Pages is the
//  Deck as it was, unchanged. Also the Settings › Deck copy for what Now
//  learns.
//

import Foundation

/// What the Deck shows: the adaptive Now page or the user's pages.
public enum DeckTab: String, Sendable, Hashable, CaseIterable, Codable {
    case now
    case pages

    /// Now, on every device and in every arrangement.
    public static let `default`: DeckTab = .now

    public var title: String {
        switch self {
        case .now: "Now"
        case .pages: "Pages"
        }
    }

    public var identifier: String {
        switch self {
        case .now: "ph.deck.tab.now"
        case .pages: "ph.deck.tab.pages"
        }
    }

    /// A stored value, or the default for a missing or unknown one.
    public init(stored: String?) {
        self = stored.flatMap(DeckTab.init(rawValue:)) ?? .default
    }
}

/// The right column's three tabs: Now · Pages · Ask.
public enum DeckColumnTab: String, Sendable, Hashable, CaseIterable {
    case now
    case pages
    case ask

    public init(mode: RightColumnMode, deckTab: DeckTab) {
        switch mode {
        case .ask: self = .ask
        case .deck: self = deckTab == .now ? .now : .pages
        }
    }

    /// The column's mode for this tab.
    public var mode: RightColumnMode {
        self == .ask ? .ask : .deck
    }

    /// The Deck tab this tab shows; `nil` for Ask.
    public var deckTab: DeckTab? {
        switch self {
        case .now: .now
        case .pages: .pages
        case .ask: nil
        }
    }

    public var title: String {
        switch self {
        case .now: DeckTab.now.title
        case .pages: DeckTab.pages.title
        case .ask: RightColumnMode.ask.title
        }
    }

    /// Ask keeps the column's ID (`ph.column.ask`).
    public var identifier: String {
        switch self {
        case .now: DeckTab.now.identifier
        case .pages: DeckTab.pages.identifier
        case .ask: "ph.column.ask"
        }
    }
}

/// Settings › Deck and the Now page's own copy.
public enum NowPageCopy {
    public static let learnTitle = "Learn from what I use"
    public static let learnSubtitle = "The Now tab suggests apps and keys from what you do."
    public static let clearTitle = "Clear what Pixel Hand learned"
    public static let clearConfirmTitle = "Clear what Pixel Hand learned?"
    public static let clearConfirmMessage = "Now forgets which apps you open next and which keys you use when, and the Deck's ranking starts over. Your pages and pinned keys stay."
    public static let clearButton = "Clear"
    public static let footer = "What Pixel Hand learns stays on this device. It never goes to your Mac or into diagnostics."

    public static let pin = "Pin"
    public static let unpin = "Unpin"
    public static let noFrontApp = "Open an app on your Mac to see its keys here"
    public static let noShortcuts = "No keys for this app yet. Add some under Pages."
}
