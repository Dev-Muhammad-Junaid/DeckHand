//
//  Build38ShellPlans.swift
//  PixelHandCore – Design
//
//  Build 37's visual guide and walks, shell and Deck side (`LANE-b38-shell.md`):
//
//  - `ShellGlyphs.more`: ⋯ means More; the sliders glyph means Settings
//    only (VG-021).
//  - `ShellMoreMenuPlan`: the header's More menu leads with Settings, and at
//    the Huge band its folded circles go into one submenu, so Settings and
//    Disconnect are on screen at every text size (VG-032).
//  - `ContextStripPlan.editingActionIDs`: the strip's editing chips are the
//    few the keyboard doesn't already cover (VG-057).
//  - `ActionKeyGlyph`: an Action key draws what kind of Action it is, not
//    the same placeholder on every key (VG-011).
//  - `DeckKeyFacePlan`: the navy face only for keys tinted navy, and the
//    "Asks first" mark in words (VG-012); labels before chords (VG-010).
//  - `NowEmptyStateCopy`: Now's empty state is a button (VG-014).
//  - `ActionStepText.rowTitle`: an Action's steps in words and sentence
//    case in the editor (VG-016).
//

import Foundation

// MARK: - Glyphs

/// Glyphs the shell draws that aren't in the board's 40 (`PixelGlyphs.all`).
public enum ShellGlyphs {
    /// More: three dots in a row (VG-021).
    public static let more = GlyphBitmap(
        name: "shell.more",
        label: "More",
        pattern: [
            ".........",
            ".........",
            ".........",
            ".#..*..#.",
            ".#..#..#.",
            ".........",
            ".........",
            ".........",
            ".........",
        ]
    )

    public static let all: [GlyphBitmap] = [more]
}

// MARK: - Header More menu (VG-032)

public enum ShellMoreMenuPlan {
    /// At the Huge band (AX3–AX5) the circles folded into More go into one
    /// submenu, so the menu is three rows: Settings, that submenu and
    /// Disconnect. Smaller sizes list them inline after Settings.
    public static func groupsFoldedItems(band: TypeBand) -> Bool {
        band == .huge
    }

    /// The submenu's title at the Huge band.
    public static let foldedSubmenuTitle = "Screen, capture and more"

    /// The order of the menu's groups: Settings always first (the only way
    /// to Settings without a hardware keyboard's ⌘,), Disconnect always last.
    public enum Group: String, Sendable, CaseIterable {
        case settings
        case folded
        case disconnect
    }

    public static func groups(hasFoldedItems: Bool) -> [Group] {
        hasFoldedItems ? [.settings, .folded, .disconnect] : [.settings, .disconnect]
    }
}

// MARK: - Strip editing chips (VG-057)

extension ContextStripPlan {
    /// The editing chips the strip adds while a Mac text field has focus,
    /// by `TextFieldAction` ID. Typing, Delete, Return and the arrows are
    /// on the keyboard and the Type panel, so the strip keeps only what
    /// they don't cover. With `maxChipsWithEditing` app chips, the strip
    /// never holds more than `maxChips` (08-Deck-Rethink §2).
    public static func editingActionIDs(for kind: TextFieldContext.Kind) -> [String] {
        switch kind {
        case .text: ["copy", "paste", "undo"]
        case .numeric: ["dec", "inc", "undo"]
        case .secure: ["paste"]
        }
    }
}

// MARK: - Action keys (VG-011)

public enum ActionKeyGlyph {
    /// Glyphs a stored Action key may carry only because nobody chose one
    /// (the Action kind's or a typing default). They're replaced by the
    /// Action's own glyph on the face.
    public static let placeholderNames: Set<String> = ["type", "build", "keyboard"]

    /// What an Action draws: from its first step that does something.
    /// Opening (or working in) an app draws that app's icon, a question
    /// draws Ask, typing draws Type, a Mac action its own glyph, keys the
    /// keyboard. An Action with no such step draws Build.
    public static func glyph(for steps: [SequenceStep]) -> ResolvedKeyGlyph {
        for step in steps {
            switch step {
            case .delay:
                continue
            case .ask:
                return .pixel(PixelGlyphs.ask)
            case let .run(action):
                switch action {
                case let .launchApp(bundleID), let .appShortcut(bundleID, _), let .menuCommand(bundleID, _):
                    return .appIcon(bundleID: bundleID)
                case .sequence:
                    continue
                default:
                    return .pixel(DeckGlyphs.glyph(for: action))
                }
            }
        }
        return .pixel(PixelGlyphs.build)
    }

    /// Whether `key` draws its Action's glyph instead of what it stores.
    public static func usesActionGlyph(_ key: DeckKey, resolved: ResolvedKeyGlyph) -> Bool {
        guard case .sequence = key.action, case let .pixel(bitmap) = resolved else { return false }
        return placeholderNames.contains(bitmap.name)
    }
}

// MARK: - Key face (VG-010, VG-012)

public enum DeckKeyFacePlan {
    /// The navy "system" face is the person's choice (the Navy colour),
    /// never something a key gets for being a Mac action: Mission Control
    /// went navy while Lock Screen and Spotlight stayed white (VG-012).
    public static func usesSystemFace(tint: String?) -> Bool {
        tint == "navy"
    }

    /// The mark on a key that asks before it runs, in words.
    public static let asksFirstLabel = "Asks first"

    /// Keys this wide or wider show the words next to the mark; smaller
    /// keys show the mark alone (VoiceOver still hears "asks first").
    public static let asksFirstWordsMinimumKeySize = 96.0

    public static func showsAsksFirstWords(keySize: Double) -> Bool {
        keySize >= asksFirstWordsMinimumKeySize
    }

    /// Said once, under the Now page's rows, when a shown key asks first.
    public static let asksFirstExplanation = "Keys marked “Asks first” check with you before they run."

    /// The label takes two lines before the chord gets any room; the chord
    /// shrinks to this scale, then truncates, before the label does (VG-010).
    public static let labelLines = 2
    public static let chordMinimumScale = 0.6
}

// MARK: - Now's empty state (VG-014)

public enum NowEmptyStateCopy {
    /// The button under "No keys for this app yet": opens (or makes) the
    /// front app's page in Pages, in edit mode.
    public static func addKeysTitle(appName: String?) -> String {
        guard let appName, !appName.isEmpty else { return "Add keys" }
        return "Add keys for \(appName)"
    }
}

// MARK: - Action editor rows (VG-016)

extension ActionStepText {
    /// One step as the Action editor's row names it: in words and sentence
    /// case ("Open Safari", "Type “youtube”", "Press Return", "Press ⌘L",
    /// "Wait 2 s", "Ask: Which chat?"). A lone named key is spelled out, so
    /// Return never shows as an emoji arrow.
    public static func rowTitle(_ step: SequenceStep, appName: (String) -> String? = { _ in nil }) -> String {
        switch step {
        case let .delay(ms):
            return "Wait " + seconds(ms)
        case let .ask(prompt):
            return "Ask: " + prompt
        case let .run(action):
            switch action {
            case let .shortcut(keys), let .appShortcut(_, keys):
                return "Press " + keyWords(keys)
            case let .typeText(text):
                if text.contains(AskMeStep.answerToken) {
                    return text.hasSuffix("\n") ? "Type the answer, then Return" : "Type the answer"
                }
                return TypedTextSummary.line(text)
            case let .launchApp(bundleID):
                return "Open " + (appName(bundleID) ?? bundleID.split(separator: ".").last.map(String.init) ?? "app")
            default:
                return sentenceCase(action.summary(appName: appName))
            }
        }
    }

    /// A lone named key in words ("Return", "Tab", "Escape"); a chord as
    /// its glyphs ("⌘L").
    public static func keyWords(_ keys: [String]) -> String {
        if keys.count == 1, let word = namedKeys[keys[0].lowercased()] { return word }
        return ChordText.glyphs(keys)
    }

    private static let namedKeys: [String: String] = [
        "return": "Return", "enter": "Return", "tab": "Tab", "esc": "Escape", "escape": "Escape",
        "delete": "Delete", "backspace": "Delete", "space": "Space",
        "left": "Left Arrow", "right": "Right Arrow", "up": "Up Arrow", "down": "Down Arrow",
    ]

    private static func sentenceCase(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
