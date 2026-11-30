//
//  ActionLibraryRecipes.swift
//  PixelHandCore
//
//  Ready-made Actions (08-Deck-Rethink §6): short `sequence`s for common
//  apps and a few for the Mac, offered as suggestions on each app's Deck
//  page ("Add an Action"), in the ⌘K palette, and ranked first on the page
//  once used. Every chord is the app's own default shortcut on a US
//  keyboard (checked against each app's menus and its published shortcut
//  list); none needs the user to set anything up. Questions ("Ask me")
//  are answered on the device before the Action runs (`AskMeStep`).
//
//  Steps after the first use `.shortcut` (the app in front): the first
//  step brings the app forward with `.appShortcut` or `.launchApp`.
//

import Foundation

/// One ready-made Action.
public struct ActionRecipe: Sendable, Equatable, Identifiable {
    /// Stable: `"<app>.<name>"`. The key made from it is `key.id`.
    public let id: String
    /// The app it works in, or `nil` for a Mac Action (Mac page).
    public let bundleID: String?
    /// The app's name, for search ("Chrome"), or "Mac".
    public let appName: String
    /// The key's label: short, no app name, no trailing "…".
    public let title: String
    /// One line: what it does, in plain words.
    public let detail: String
    /// A pixel glyph name (`PixelGlyphs`).
    public let glyphName: String
    public let steps: [SequenceStep]

    public init(id: String, bundleID: String?, appName: String, title: String, detail: String, glyphName: String, steps: [SequenceStep]) {
        self.id = id
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.detail = detail
        self.glyphName = glyphName
        self.steps = steps
    }

    public var action: Action { .sequence(steps: steps) }

    /// The ID of the deck key made from this recipe.
    public var keyID: String { ActionRecipes.keyPrefix + id }

    /// The deck key this recipe adds.
    public var key: DeckKey {
        DeckKey(
            id: keyID,
            appearance: KeyAppearance(label: String(title.prefix(DeckValidation.maxLabelLength)), glyph: .pixel(id: glyphName)),
            action: action
        )
    }

    /// "⌘L → ⌘C → esc", for the suggestion row.
    public func stepsLine(appName: (String) -> String? = { _ in nil }) -> String {
        ActionStepText.line(steps, appName: appName)
    }
}

public enum ActionRecipes {
    /// Prefix of a recipe key's ID.
    public static let keyPrefix = "action."
    /// Mac Actions' `appName`.
    public static let macName = "Mac"

    public static let chrome = "com.google.Chrome"
    public static let safari = "com.apple.Safari"
    public static let finder = "com.apple.finder"
    public static let whatsApp = "net.whatsapp.WhatsApp"
    public static let slack = "com.tinyspeck.slackmacgap"
    public static let claude = "com.anthropic.claudefordesktop"
    public static let mail = "com.apple.mail"
    public static let notes = "com.apple.Notes"
    public static let xcode = "com.apple.dt.Xcode"
    public static let vsCode = "com.microsoft.VSCode"
    public static let zoom = "us.zoom.xos"
    public static let spotify = "com.spotify.client"
    public static let music = "com.apple.Music"
    public static let messages = "com.apple.MobileSMS"
    public static let terminal = "com.apple.Terminal"

    /// Every recipe, apps in the order of `08-Deck-Rethink` §6, then Mac.
    public static let all: [ActionRecipe] = browserRecipes + workRecipes + devRecipes + mediaRecipes + macRecipes

    /// The recipes for `bundleID`'s page, in library order.
    public static func recipes(for bundleID: String) -> [ActionRecipe] {
        all.filter { $0.bundleID == bundleID }
    }

    /// The Mac's own recipes (Mac page).
    public static var mac: [ActionRecipe] { all.filter { $0.bundleID == nil } }

    public static func recipe(id: String) -> ActionRecipe? {
        all.first { $0.id == id }
    }

    /// The recipe a deck key was made from, if it was.
    public static func recipe(forKeyID keyID: String) -> ActionRecipe? {
        guard keyID.hasPrefix(keyPrefix) else { return nil }
        return recipe(id: String(keyID.dropFirst(keyPrefix.count)))
    }

    /// The apps the library covers.
    public static var bundleIDs: [String] {
        var seen: [String] = []
        for recipe in all { if let id = recipe.bundleID, !seen.contains(id) { seen.append(id) } }
        return seen
    }

    // MARK: Building blocks

    private static func app(_ bundleID: String, _ keys: String...) -> SequenceStep {
        .run(action: .appShortcut(bundleID: bundleID, keys: keys))
    }

    private static func key(_ keys: String...) -> SequenceStep {
        .run(action: .shortcut(keys: keys))
    }

    private static func wait(_ ms: Int) -> SequenceStep { .delay(milliseconds: ms) }

    private static func ask(_ prompt: String) -> SequenceStep { .ask(prompt: prompt) }

    /// Types the answer (`AskMeStep.answerToken`), then Return when `enter`.
    private static func typeAnswer(enter: Bool = false) -> SequenceStep {
        .run(action: .typeText(text: AskMeStep.answerToken + (enter ? "\n" : "")))
    }

    private static func type(_ text: String) -> SequenceStep { .run(action: .typeText(text: text)) }

    // MARK: Browsers

    private static let browserRecipes: [ActionRecipe] = [
        ActionRecipe(id: "chrome.copyLink", bundleID: chrome, appName: "Chrome", title: "Copy page link",
                     detail: "Copies the address of the page you're on.", glyphName: "paste",
                     steps: [app(chrome, "cmd", "l"), key("cmd", "c"), key("escape")]),
        ActionRecipe(id: "chrome.incognito", bundleID: chrome, appName: "Chrome", title: "Reopen in Incognito",
                     detail: "Copies the page link and opens it in a new Incognito window.", glyphName: "share",
                     steps: [app(chrome, "cmd", "l"), key("cmd", "c"), key("cmd", "shift", "n"), wait(400), key("cmd", "v"), key("return")]),
        ActionRecipe(id: "chrome.search", bundleID: chrome, appName: "Chrome", title: "Search in a new tab",
                     detail: "Asks what to search for, then searches in a new tab.", glyphName: "search",
                     steps: [app(chrome, "cmd", "t"), ask("Search for"), typeAnswer(enter: true)]),
        ActionRecipe(id: "chrome.duplicate", bundleID: chrome, appName: "Chrome", title: "Duplicate tab",
                     detail: "Opens the page you're on again in a new tab.", glyphName: "plus",
                     steps: [app(chrome, "cmd", "l"), key("cmd", "c"), key("cmd", "t"), key("cmd", "v"), key("return")]),

        ActionRecipe(id: "safari.copyLink", bundleID: safari, appName: "Safari", title: "Copy page link",
                     detail: "Copies the address of the page you're on.", glyphName: "paste",
                     steps: [app(safari, "cmd", "l"), key("cmd", "c"), key("escape")]),
        ActionRecipe(id: "safari.private", bundleID: safari, appName: "Safari", title: "Reopen in private window",
                     detail: "Copies the page link and opens it in a new private window.", glyphName: "share",
                     steps: [app(safari, "cmd", "l"), key("cmd", "c"), key("cmd", "shift", "n"), wait(400), key("cmd", "v"), key("return")]),
        ActionRecipe(id: "safari.search", bundleID: safari, appName: "Safari", title: "Search in a new tab",
                     detail: "Asks what to search for, then searches in a new tab.", glyphName: "search",
                     steps: [app(safari, "cmd", "t"), ask("Search for"), typeAnswer(enter: true)]),

        ActionRecipe(id: "finder.newFolder", bundleID: finder, appName: "Finder", title: "New folder, named",
                     detail: "Makes a folder and names it with your answer.", glyphName: "plus",
                     steps: [app(finder, "cmd", "shift", "n"), wait(300), ask("Folder name"), typeAnswer(enter: true)]),
        ActionRecipe(id: "finder.goTo", bundleID: finder, appName: "Finder", title: "Go to folder",
                     detail: "Asks for a path, like ~/Documents, and opens it.", glyphName: "arrowR",
                     steps: [app(finder, "cmd", "shift", "g"), wait(300), ask("Folder path"), typeAnswer(enter: true)]),
        ActionRecipe(id: "finder.find", bundleID: finder, appName: "Finder", title: "Find a file",
                     detail: "Asks for a name and searches this Mac.", glyphName: "search",
                     steps: [app(finder, "cmd", "f"), wait(300), ask("File name"), typeAnswer()]),
        ActionRecipe(id: "finder.downloads", bundleID: finder, appName: "Finder", title: "Downloads in new window",
                     detail: "Opens a new window on your Downloads folder.", glyphName: "desktop",
                     steps: [app(finder, "cmd", "n"), wait(300), key("cmd", "option", "l")]),
    ]

    // MARK: Chat and work

    private static let workRecipes: [ActionRecipe] = [
        ActionRecipe(id: "whatsapp.findChat", bundleID: whatsApp, appName: "WhatsApp", title: "Find chat",
                     detail: "Asks which chat, then opens it.", glyphName: "search",
                     steps: [app(whatsApp, "cmd", "f"), ask("Which chat?"), typeAnswer(), wait(500), key("down"), key("return")]),
        ActionRecipe(id: "whatsapp.message", bundleID: whatsApp, appName: "WhatsApp", title: "Message someone",
                     detail: "Asks who and what to say, then sends it.", glyphName: "send",
                     steps: [app(whatsApp, "cmd", "f"), ask("Which chat?"), typeAnswer(), wait(500), key("down"), key("return"),
                             wait(300), ask("Message"), typeAnswer(enter: true)]),
        ActionRecipe(id: "whatsapp.newChat", bundleID: whatsApp, appName: "WhatsApp", title: "New chat with",
                     detail: "Starts a new chat with the contact you name.", glyphName: "plus",
                     steps: [app(whatsApp, "cmd", "n"), wait(400), ask("Who?"), typeAnswer(), wait(500), key("return")]),

        ActionRecipe(id: "slack.jump", bundleID: slack, appName: "Slack", title: "Jump to",
                     detail: "Asks for a channel or person, then opens it.", glyphName: "arrowR",
                     steps: [app(slack, "cmd", "k"), ask("Channel or person"), typeAnswer(), wait(400), key("return")]),
        ActionRecipe(id: "slack.search", bundleID: slack, appName: "Slack", title: "Search Slack",
                     detail: "Asks what to search for and searches.", glyphName: "search",
                     steps: [app(slack, "cmd", "g"), ask("Search for"), typeAnswer(enter: true)]),
        ActionRecipe(id: "slack.status", bundleID: slack, appName: "Slack", title: "Set status",
                     detail: "Asks for a status and sets it.", glyphName: "pin",
                     steps: [app(slack, "cmd", "shift", "y"), wait(400), ask("Status"), typeAnswer(enter: true)]),

        ActionRecipe(id: "claude.fromClipboard", bundleID: claude, appName: "Claude", title: "New chat from clipboard",
                     detail: "Starts a chat and pastes what you copied.", glyphName: "paste",
                     steps: [app(claude, "cmd", "n"), wait(300), key("cmd", "v")]),
        ActionRecipe(id: "claude.ask", bundleID: claude, appName: "Claude", title: "Ask Claude",
                     detail: "Starts a chat with your question.", glyphName: "ask",
                     steps: [app(claude, "cmd", "n"), wait(300), ask("Ask Claude"), typeAnswer(enter: true)]),
        ActionRecipe(id: "claude.explain", bundleID: claude, appName: "Claude", title: "Explain clipboard",
                     detail: "Starts a chat asking to explain what you copied.", glyphName: "type",
                     steps: [app(claude, "cmd", "n"), wait(300), type("Explain this:\n"), key("cmd", "v"), key("return")]),

        ActionRecipe(id: "mail.newTo", bundleID: mail, appName: "Mail", title: "New email to",
                     detail: "Starts an email to the person you name.", glyphName: "send",
                     steps: [app(mail, "cmd", "n"), wait(500), ask("To"), typeAnswer()]),
        ActionRecipe(id: "mail.search", bundleID: mail, appName: "Mail", title: "Search mail",
                     detail: "Asks what to search for and searches.", glyphName: "search",
                     steps: [app(mail, "cmd", "option", "f"), ask("Search mail for"), typeAnswer(enter: true)]),
        ActionRecipe(id: "mail.check", bundleID: mail, appName: "Mail", title: "Check and show inbox",
                     detail: "Gets new mail and shows the inbox.", glyphName: "run",
                     steps: [app(mail, "cmd", "shift", "n"), key("cmd", "1")]),

        ActionRecipe(id: "notes.fromClipboard", bundleID: notes, appName: "Notes", title: "New note from clipboard",
                     detail: "Makes a note with what you copied.", glyphName: "paste",
                     steps: [app(notes, "cmd", "n"), wait(300), key("cmd", "v")]),
        ActionRecipe(id: "notes.titled", bundleID: notes, appName: "Notes", title: "New note, titled",
                     detail: "Makes a note with your answer as its title.", glyphName: "plus",
                     steps: [app(notes, "cmd", "n"), wait(300), ask("Title"), typeAnswer(enter: true)]),
        ActionRecipe(id: "notes.search", bundleID: notes, appName: "Notes", title: "Search notes",
                     detail: "Asks what to search for and searches.", glyphName: "search",
                     steps: [app(notes, "cmd", "option", "f"), ask("Search notes for"), typeAnswer()]),
    ]

    // MARK: Developer

    private static let devRecipes: [ActionRecipe] = [
        ActionRecipe(id: "xcode.cleanRun", bundleID: xcode, appName: "Xcode", title: "Clean and run",
                     detail: "Cleans the build folder, then runs.", glyphName: "build",
                     steps: [app(xcode, "cmd", "shift", "k"), wait(1500), key("cmd", "r")]),
        ActionRecipe(id: "xcode.cleanTest", bundleID: xcode, appName: "Xcode", title: "Clean and test",
                     detail: "Cleans the build folder, then runs the tests.", glyphName: "test",
                     steps: [app(xcode, "cmd", "shift", "k"), wait(1500), key("cmd", "u")]),
        ActionRecipe(id: "xcode.openQuickly", bundleID: xcode, appName: "Xcode", title: "Open quickly",
                     detail: "Asks for a file or symbol and opens it.", glyphName: "search",
                     steps: [app(xcode, "cmd", "shift", "o"), ask("File or symbol"), typeAnswer(), wait(500), key("return")]),

        ActionRecipe(id: "vscode.goToFile", bundleID: vsCode, appName: "VS Code", title: "Go to file",
                     detail: "Asks for a file name and opens it.", glyphName: "search",
                     steps: [app(vsCode, "cmd", "p"), ask("File name"), typeAnswer(), wait(400), key("return")]),
        ActionRecipe(id: "vscode.command", bundleID: vsCode, appName: "VS Code", title: "Run a command",
                     detail: "Asks for a command and runs it.", glyphName: "run",
                     steps: [app(vsCode, "cmd", "shift", "p"), ask("Command"), typeAnswer(), wait(400), key("return")]),
        ActionRecipe(id: "vscode.formatSave", bundleID: vsCode, appName: "VS Code", title: "Format and save",
                     detail: "Formats the file, then saves it.", glyphName: "build",
                     steps: [app(vsCode, "shift", "option", "f"), wait(300), key("cmd", "s")]),

        ActionRecipe(id: "terminal.runInTab", bundleID: terminal, appName: "Terminal", title: "Run in a new tab",
                     detail: "Opens a tab and runs the command you type.", glyphName: "terminal",
                     steps: [app(terminal, "cmd", "t"), wait(300), ask("Command"), typeAnswer(enter: true)]),
        ActionRecipe(id: "terminal.clearList", bundleID: terminal, appName: "Terminal", title: "Clear and list",
                     detail: "Clears the window and lists the folder.", glyphName: "terminal",
                     steps: [app(terminal, "cmd", "k"), type("ls\n")]),
        ActionRecipe(id: "terminal.newWindowRun", bundleID: terminal, appName: "Terminal", title: "Run in a new window",
                     detail: "Opens a window and runs the command you type.", glyphName: "terminal",
                     steps: [app(terminal, "cmd", "n"), wait(400), ask("Command"), typeAnswer(enter: true)]),
    ]

    // MARK: Calls and media

    private static let mediaRecipes: [ActionRecipe] = [
        ActionRecipe(id: "zoom.join", bundleID: zoom, appName: "Zoom", title: "Join a meeting",
                     detail: "Asks for the meeting ID and joins.", glyphName: "laptop",
                     steps: [app(zoom, "cmd", "j"), wait(600), ask("Meeting ID"), typeAnswer(enter: true)]),
        ActionRecipe(id: "zoom.quiet", bundleID: zoom, appName: "Zoom", title: "Mute and stop video",
                     detail: "Mutes you and turns your camera off.", glyphName: "mute",
                     steps: [app(zoom, "cmd", "shift", "a"), key("cmd", "shift", "v")]),
        ActionRecipe(id: "zoom.shareScreen", bundleID: zoom, appName: "Zoom", title: "Mute and share screen",
                     detail: "Mutes you, then starts sharing your screen.", glyphName: "share",
                     steps: [app(zoom, "cmd", "shift", "a"), key("cmd", "shift", "s")]),

        ActionRecipe(id: "spotify.searchPlay", bundleID: spotify, appName: "Spotify", title: "Search and play",
                     detail: "Asks for a song, artist or album and searches.", glyphName: "search",
                     steps: [app(spotify, "cmd", "l"), ask("Song, artist or album"), typeAnswer(enter: true)]),
        ActionRecipe(id: "spotify.quieter", bundleID: spotify, appName: "Spotify", title: "Much quieter",
                     detail: "Turns Spotify's volume down three steps.", glyphName: "audio",
                     steps: [app(spotify, "cmd", "down"), key("cmd", "down"), key("cmd", "down")]),
        ActionRecipe(id: "spotify.skipTwo", bundleID: spotify, appName: "Spotify", title: "Skip two songs",
                     detail: "Skips ahead two songs.", glyphName: "arrowR",
                     steps: [app(spotify, "cmd", "right"), key("cmd", "right")]),

        ActionRecipe(id: "music.search", bundleID: music, appName: "Music", title: "Search music",
                     detail: "Asks for a song, artist or album and searches.", glyphName: "search",
                     steps: [app(music, "cmd", "f"), ask("Song, artist or album"), typeAnswer(enter: true)]),
        ActionRecipe(id: "music.quieter", bundleID: music, appName: "Music", title: "Much quieter",
                     detail: "Turns Music's volume down three steps.", glyphName: "audio",
                     steps: [app(music, "cmd", "down"), key("cmd", "down"), key("cmd", "down")]),
        ActionRecipe(id: "music.skipTwo", bundleID: music, appName: "Music", title: "Skip two songs",
                     detail: "Skips ahead two songs.", glyphName: "arrowR",
                     steps: [app(music, "cmd", "right"), key("cmd", "right")]),

        ActionRecipe(id: "messages.newTo", bundleID: messages, appName: "Messages", title: "Text someone",
                     detail: "Asks who and what to say, then sends it.", glyphName: "send",
                     steps: [app(messages, "cmd", "n"), wait(400), ask("To"), typeAnswer(enter: true),
                             wait(400), ask("Message"), typeAnswer(enter: true)]),
        ActionRecipe(id: "messages.find", bundleID: messages, appName: "Messages", title: "Find conversation",
                     detail: "Asks for a name or word and searches.", glyphName: "search",
                     steps: [app(messages, "cmd", "f"), ask("Name or word"), typeAnswer()]),
    ]

    // MARK: Mac

    private static let macRecipes: [ActionRecipe] = [
        ActionRecipe(id: "mac.focus", bundleID: nil, appName: macName, title: "Focus",
                     detail: "Hides other apps and makes this one full screen.", glyphName: "desktop",
                     steps: [key("cmd", "option", "h"), wait(300), key("ctrl", "cmd", "f")]),
        ActionRecipe(id: "mac.startCall", bundleID: nil, appName: macName, title: "Start a call",
                     detail: "Opens Zoom and starts a meeting.", glyphName: "laptop",
                     steps: [.run(action: .launchApp(bundleID: zoom)), wait(1500), app(zoom, "ctrl", "cmd", "v")]),
        ActionRecipe(id: "mac.tidy", bundleID: nil, appName: macName, title: "Tidy up",
                     detail: "Hides other apps, then shows Mission Control.", glyphName: "mission",
                     steps: [key("cmd", "option", "h"), wait(300), .run(action: .system(action: .missionControl))]),
    ]
}

// MARK: - Suggestions on a page

extension DeckDocument {
    /// The recipes for `bundleID` (or the Mac's, for `nil`) that aren't on
    /// the deck yet, for "Add an Action" on the app's page.
    public func actionSuggestions(for bundleID: String?) -> [ActionRecipe] {
        let recipes = bundleID.map(ActionRecipes.recipes(for:)) ?? ActionRecipes.mac
        return recipes.filter { !containsKey(id: $0.keyID) }
    }

    public enum ActionAddResult: Sendable, Equatable {
        /// Added to the page with this ID.
        case added(pageID: String)
        /// The deck already has it.
        case alreadyThere
        /// No page and no room for one, or the page is full.
        case noRoom
    }

    /// Adds `recipe` as a key: on its app's page (made when missing), or
    /// the Mac page for a Mac Action. Once per deck.
    @discardableResult
    public mutating func addAction(_ recipe: ActionRecipe) -> ActionAddResult {
        if containsKey(id: recipe.keyID) { return .alreadyThere }
        let index: Int?
        if let bundleID = recipe.bundleID {
            index = ensureAppPage(for: bundleID, title: recipe.appName)
        } else {
            index = ensureMacPage()
        }
        guard let index else { return .noRoom }
        let pageID = pages[index].id
        guard DeckValidation.keyIssues(recipe.key).isEmpty, addKey(recipe.key, toPage: pageID) else { return .noRoom }
        return .added(pageID: pageID)
    }
}

// MARK: - Ranking

public enum ActionRanking {
    /// Added to a used Action's score on an app's page, so Actions come
    /// first once used (§6, "Actions first when used"). Above any
    /// shortcut's possible score; pinned keys still lead.
    public static let usedBoost: Double = 100
    /// Most Actions on the strip; the rest of its chips stay shortcuts.
    public static let stripLimit = 2

    /// Whether `key` is an Action (a multi-step sequence).
    public static func isAction(_ key: DeckKey) -> Bool {
        if case .sequence = key.action { return true }
        return false
    }

    /// The extra score for `key` with `usage` presses (decayed).
    public static func boost(for key: DeckKey, usage: Double) -> Double {
        isAction(key) && usage > 0 ? usedBoost : 0
    }

    /// The app a sequence works in: the one app its steps bring forward,
    /// or `nil` when none or several.
    public static func bundleID(of action: Action) -> String? {
        switch action {
        case let .appShortcut(bundleID, _), let .launchApp(bundleID), let .menuCommand(bundleID, _):
            return bundleID
        case let .sequence(steps):
            var app: String?
            for step in steps {
                guard let id = step.action.flatMap(bundleID(of:)) else { continue }
                if let app, app != id { return nil }
                app = id
            }
            return app
        default:
            return nil
        }
    }
}

// MARK: - Step text

public enum ActionStepText {
    /// "⌘L → ⌘C → esc → Ask: Which chat? → type", one line.
    public static func line(_ steps: [SequenceStep], appName: (String) -> String? = { _ in nil }) -> String {
        steps.map { short($0, appName: appName) }.joined(separator: " → ")
    }

    /// One step, short.
    public static func short(_ step: SequenceStep, appName: (String) -> String? = { _ in nil }) -> String {
        switch step {
        case let .delay(ms):
            return "wait " + seconds(ms)
        case let .ask(prompt):
            return "Ask: " + prompt
        case let .run(action):
            switch action {
            case let .shortcut(keys), let .appShortcut(_, keys):
                return ChordText.glyphs(keys)
            case let .typeText(text):
                if text.contains(AskMeStep.answerToken) { return text.hasSuffix("\n") ? "type answer ⏎" : "type answer" }
                return TypedTextSummary.line(text)
            case let .launchApp(bundleID):
                return "open " + (appName(bundleID) ?? bundleID.split(separator: ".").last.map(String.init) ?? "app")
            default:
                return action.summary(appName: appName)
            }
        }
    }

    /// "0.3 s", "2 s".
    public static func seconds(_ ms: Int) -> String {
        let s = Double(ms) / 1000
        return (s == s.rounded() ? String(Int(s)) : String(format: "%.1f", s)) + " s"
    }
}
