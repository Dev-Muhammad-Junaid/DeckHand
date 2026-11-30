//
//  DeckScrollKeys.swift
//  PixelHandCore – Deck
//
//  The Deck's Scroll up / Scroll down keys (DECISIONS 2026-11-30, build 33
//  fixes), wired to polish33's scroll step (`DeckScrollStep`) without a
//  protocol change:
//
//  - A scroll key is an ordinary `DeckKey` with `scroll` set. The device
//    holds it: touch-down sends one press (a third of the Mac's screen, in
//    the labelled direction, as a short `.mouseScroll` gesture), holding
//    repeats after 0.4 s and then every 0.12 s, lifting stops
//    (`DeckScrollRepeater`). Every message is an existing
//    `input.mouseScroll`, so protocol 17 is unchanged.
//  - `action` holds the fallback, Page Up / Page Down, for whatever can't
//    hold a key: the ⌘K palette, the strip, widgets, Siri, and an older
//    build that doesn't know `scroll`. A `deck.run` only ever carries it.
//  - VoiceOver's activate (no touch-down, no lift) runs one press.
//
//  Pure, tested on Linux; `DeckKeyButton` reads `press(for:)`.
//

import Foundation

/// How a key runs when it's pressed on the Deck.
public enum DeckKeyPress: Equatable, Sendable {
    /// A tap runs `action` (with the usual confirm and Ask me rules).
    case tap
    /// Touch-down starts scrolling, lift stops it.
    case hold(DeckScrollDirection)
}

public enum DeckScrollKeys {
    /// What the Deck does with `key` (edit mode always taps: it opens the
    /// inspector). A scroll key whose action was changed in the inspector
    /// is an ordinary key again: it runs what it now says.
    public static func press(for key: DeckKey, editing: Bool = false) -> DeckKeyPress {
        guard !editing, let direction = scrollDirection(of: key) else { return .tap }
        return .hold(direction)
    }

    /// The way `key` scrolls, or `nil` when it isn't (or is no longer) a
    /// scroll key.
    public static func scrollDirection(of key: DeckKey) -> DeckScrollDirection? {
        guard let direction = key.scroll, key.action == fallbackAction(direction) else { return nil }
        return direction
    }

    /// The key's name.
    public static func title(_ direction: DeckScrollDirection) -> String {
        switch direction {
        case .up: "Scroll up"
        case .down: "Scroll down"
        }
    }

    /// The Page Up / Page Down a scroll key runs where it can't be held.
    public static func fallbackAction(_ direction: DeckScrollDirection) -> Action {
        switch direction {
        case .up: .shortcut(keys: ["pageup"])
        case .down: .shortcut(keys: ["pagedown"])
        }
    }

    /// The library's one line under the title.
    public static let help = "A third of the screen per press. Hold to keep scrolling."

    /// What VoiceOver says the key does.
    public static func hint(_ direction: DeckScrollDirection) -> String {
        "Scrolls the Mac \(direction == .up ? "up" : "down") a third of the screen. Hold to keep scrolling."
    }

    /// A new scroll key. `id` defaults to a fresh key ID.
    public static func key(_ direction: DeckScrollDirection, id: String = DeckIDs.newKeyID()) -> DeckKey {
        DeckKey(
            id: id,
            appearance: KeyAppearance(label: title(direction), glyph: .pixel(id: glyph(direction).name)),
            action: fallbackAction(direction),
            scroll: direction
        )
    }

    /// The library's presets, Scroll up first.
    public static var presets: [ActionPreset] {
        DeckScrollDirection.allCases.map { direction in
            ActionPreset(
                id: presetID(direction),
                title: title(direction),
                glyphName: glyph(direction).name,
                action: fallbackAction(direction)
            )
        }
    }

    public static func presetID(_ direction: DeckScrollDirection) -> String {
        "scroll." + direction.rawValue
    }

    /// The direction a library preset scrolls, or `nil` for any other
    /// preset.
    public static func direction(presetID: String) -> DeckScrollDirection? {
        DeckScrollDirection.allCases.first { self.presetID($0) == presetID }
    }

    /// The height one press is a third of: the mirrored display's, else
    /// the main display's, else the first listed, in the Mac's points.
    /// `nil` before the Mac has listed its displays (the step then uses
    /// `DeckScrollStep.fallbackVisibleHeight`).
    public static func visibleHeight(displays: [DisplayInfo], selectedID: UInt32? = nil) -> Double? {
        let display = displays.first { $0.displayID == selectedID }
            ?? displays.first(where: \.isMain)
            ?? displays.first
        guard let display, display.height > 0 else { return nil }
        return Double(display.height)
    }

    /// The arrow a scroll key draws, to the 9 × 9 rule (`PixelGlyphs`):
    /// one-dot strokes, the accent dot on the arrow's tip.
    public static func glyph(_ direction: DeckScrollDirection) -> GlyphBitmap {
        direction == .up ? up : down
    }

    /// The arrow called `name` ("scroll.up", "scroll.down"), if it is one.
    public static func glyph(named name: String) -> GlyphBitmap? {
        DeckScrollDirection.allCases.map(glyph).first { $0.name == name }
    }

    static let up = GlyphBitmap(
        name: "scroll.up",
        label: "Scroll up",
        pattern: [
            ".........",
            "....*....",
            "...#.#...",
            "..#.#.#..",
            "....#....",
            "....#....",
            "....#....",
            "..#####..",
            ".........",
        ]
    )

    static let down = GlyphBitmap(
        name: "scroll.down",
        label: "Scroll down",
        pattern: [
            ".........",
            "..#####..",
            "....#....",
            "....#....",
            "....#....",
            "..#.#.#..",
            "...#.#...",
            "....*....",
            ".........",
        ]
    )
}
