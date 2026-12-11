//
//  StoreDemo.swift
//  PixelHandCore
//
//  The App Store screenshot demo (`AppStore/Screenshots.md`). With
//  `PH_DEMO_STORE=1` in the launch environment of a Debug build, the iOS
//  app shows a sample Mac called "Studio" instead of looking for real ones:
//  a drawn desktop picture, a few made-up apps with drawn icons, sample
//  Deck pages, Now habits, and Pro unlocked. No Mac is needed and nothing
//  from the device or the network can appear.
//
//  This file is the part that can be tested on Linux: the gate and the
//  sample content. The app side is `DeckHandiOS/StoreDemo/`, compiled only
//  in Debug (`#if DEBUG`), and asks `isEnabled(environment:isDebugBuild:)`
//  with its own build flag, so a Release build answers `false` whatever
//  the environment says.
//
//  Rules for the content (tested in `StoreDemoTests`):
//  - no real names, no brands, no Apple product names: the apps are plain
//    nouns ("Editor", "Writer"), the Mac is "Studio", the display "Main
//    display";
//  - the deck is valid (`DeckValidation`) and has had the shortcut cleanup,
//    so the app doesn't rewrite it at launch;
//  - nothing is random: the same launch gives the same screenshots.
//

import Foundation

public enum StoreDemo {
    /// The launch environment variable that turns the demo on ("1").
    public static let environmentKey = "PH_DEMO_STORE"

    /// Whether the demo runs. Only a Debug build may run it, and only when
    /// the launch environment asks with exactly `PH_DEMO_STORE=1`. The app
    /// passes its own `#if DEBUG` answer as `isDebugBuild`; Release builds
    /// don't compile the demo at all.
    public static func isEnabled(environment: [String: String], isDebugBuild: Bool) -> Bool {
        guard isDebugBuild else { return false }
        return environment[environmentKey] == "1"
    }

    // MARK: - The sample Mac

    /// The sample Mac's name, as the header pill and the Macs list show it.
    public static let macName = "Studio"
    /// A fixed device ID, so per-Mac settings stay put between runs.
    public static let macDeviceID = UUID(uuidString: "5E1F0D3A-57D1-4C0D-9E30-0DE5A3B1C0DE")!
    /// The sample display the mirror shows (the bundled picture's size).
    public static let display = DisplayInfo(displayID: 1, name: "Main display", isMain: true, width: 1600, height: 1000)
    /// The drawn desktop picture (`DeckHandiOS/StoreDemo/StoreDemoDesktop.png`,
    /// a Debug-only resource), loaded with `UIImage(named:)`.
    public static let mirrorAssetName = "StoreDemoDesktop"
    /// A second paired Mac, so the Macs list shows more than one.
    public static let secondMacName = "Laptop"
    public static let secondMacDeviceID = UUID(uuidString: "5E1F0D3A-57D1-4C0D-9E30-0DE5A3B1C0DF")!

    /// The Macs list: Studio in use, Laptop paired and nearby.
    public static func macListings(now: Date) -> [MacListing] {
        [
            MacListing(
                deviceID: macDeviceID, name: macName, slot: 1, isActive: true,
                isReachable: true, isNearby: true, isPaired: true, lastUsedAt: now,
                glance: MacGlance(frontApp: frontApp.name, lockState: .unlocked, link: .wifi, updatedAt: now)
            ),
            MacListing(
                deviceID: secondMacDeviceID, name: secondMacName, slot: 2,
                isReachable: true, isNearby: true, isPaired: true, lastUsedAt: now.addingTimeInterval(-3_600),
                glance: MacGlance(frontApp: writer.name, lockState: .unlocked, link: .wifi, updatedAt: now.addingTimeInterval(-3_600))
            ),
        ]
    }

    // MARK: - Sample apps

    /// A made-up Mac app. Its icon is drawn by the app from `glyph` (a
    /// `PixelGlyphs` name) on a rounded square in `tint`.
    public struct App: Sendable, Equatable {
        public let bundleID: String
        public let name: String
        public let glyph: String
        /// Icon background, 0xRRGGBB.
        public let tint: UInt32

        public init(bundleID: String, name: String, glyph: String, tint: UInt32) {
            self.bundleID = bundleID
            self.name = name
            self.glyph = glyph
            self.tint = tint
        }
    }

    static let bundlePrefix = "app.pixelhand.demo."

    public static let editor = App(bundleID: bundlePrefix + "editor", name: "Editor", glyph: "region", tint: 0x3D5AFE)
    public static let writer = App(bundleID: bundlePrefix + "writer", name: "Writer", glyph: "type", tint: 0xF2A93B)
    public static let browser = App(bundleID: bundlePrefix + "browser", name: "Browser", glyph: "search", tint: 0x1FA37A)
    public static let files = App(bundleID: bundlePrefix + "files", name: "Files", glyph: "deck", tint: 0x4A90D9)
    public static let player = App(bundleID: bundlePrefix + "player", name: "Player", glyph: "play", tint: 0xE5484D)
    public static let planner = App(bundleID: bundlePrefix + "planner", name: "Planner", glyph: "pin", tint: 0x8E6CEF)
    public static let shell = App(bundleID: bundlePrefix + "shell", name: "Shell", glyph: "terminal", tint: 0x30343F)

    /// Every installed app, in the order the Mac would list them.
    public static let apps: [App] = [editor, writer, browser, files, player, planner, shell]

    /// The app in front on the sample Mac.
    public static let frontApp = editor

    /// Running apps, most recently used first (the dock's order).
    public static let runningBundleIDs: [String] = [editor, writer, browser, files, player].map(\.bundleID)

    // MARK: - Sample deck

    /// The sample Deck: Home, a page each for Editor, Writer and Browser,
    /// and the Mac group.
    public static var deck: DeckDocument {
        DeckDocument(
            pages: [homePage, editorPage, writerPage, browserPage, macPage],
            followFrontApp: true,
            shortcutCleanupVersion: DeckMigration.shortcutCleanupVersion
        )
    }

    static var homePage: DeckPage {
        DeckPage(id: DeckPage.homeID, title: "Home", kind: .home, keys: [
            key("home.editor", "Editor", glyph: .appIcon(bundleID: editor.bundleID), .launchApp(bundleID: editor.bundleID)),
            key("home.writer", "Writer", glyph: .appIcon(bundleID: writer.bundleID), .launchApp(bundleID: writer.bundleID)),
            key("home.browser", "Browser", glyph: .appIcon(bundleID: browser.bundleID), .launchApp(bundleID: browser.bundleID)),
            key("home.player", "Player", glyph: .appIcon(bundleID: player.bundleID), .launchApp(bundleID: player.bundleID)),
            key("home.play", "Play/Pause", glyph: .pixel(id: "play"), .media(key: .playPause)),
            key("home.next", "Next", glyph: .symbol(name: "forward.fill"), .media(key: .next)),
        ])
    }

    static var editorPage: DeckPage {
        let id = editor.bundleID
        return DeckPage(id: DeckPage.appPageID(for: id), title: editor.name, kind: .app(bundleID: id), keys: [
            DeckKey(
                id: "demo.editor.export-share",
                appearance: KeyAppearance(label: "Export & Send", glyph: .pixel(id: "send")),
                action: .sequence(steps: [
                    .run(action: .appShortcut(bundleID: id, keys: ["cmd", "shift", "e"])),
                    .delay(milliseconds: 400),
                    .run(action: .shortcut(keys: ["return"])),
                ])
            ),
            appKey(id, "brush", "Brush", ["b"], symbol: "paintbrush.pointed"),
            appKey(id, "eraser", "Eraser", ["e"], symbol: "eraser"),
            appKey(id, "new-layer", "New Layer", ["cmd", "shift", "n"], symbol: "square.3.layers.3d"),
            appKey(id, "export", "Export", ["cmd", "shift", "e"], symbol: "square.and.arrow.up"),
            appKey(id, "zoom-in", "Zoom In", ["cmd", "="], symbol: "plus.magnifyingglass"),
            appKey(id, "zoom-out", "Zoom Out", ["cmd", "-"], symbol: "minus.magnifyingglass"),
            appKey(id, "fit", "Fit Canvas", ["cmd", "0"], symbol: "arrow.up.left.and.arrow.down.right"),
            appKey(id, "grid", "Show Grid", ["cmd", "'"], symbol: "grid"),
            appKey(id, "flip", "Flip Horizontal", ["cmd", "shift", "h"], symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right"),
            appKey(id, "duplicate", "Duplicate Layer", ["cmd", "j"], symbol: "plus.square.on.square"),
            appKey(id, "palette", "Colour Picker", ["i"], symbol: "eyedropper"),
        ])
    }

    static var writerPage: DeckPage {
        let id = writer.bundleID
        return DeckPage(id: DeckPage.appPageID(for: id), title: writer.name, kind: .app(bundleID: id), keys: [
            appKey(id, "bold", "Bold", ["cmd", "b"], symbol: "bold"),
            appKey(id, "italic", "Italic", ["cmd", "i"], symbol: "italic"),
            appKey(id, "heading", "Heading", ["cmd", "option", "1"], symbol: "textformat.size"),
            appKey(id, "comment", "Comment", ["cmd", "option", "m"], symbol: "text.bubble"),
            appKey(id, "word-count", "Word Count", ["cmd", "shift", "c"], symbol: "number"),
            appKey(id, "focus", "Focus Mode", ["cmd", "shift", "f"], symbol: "rectangle.center.inset.filled"),
        ])
    }

    static var browserPage: DeckPage {
        let id = browser.bundleID
        return DeckPage(id: DeckPage.appPageID(for: id), title: browser.name, kind: .app(bundleID: id), keys: [
            appKey(id, "new-tab", "New Tab", ["cmd", "t"], symbol: "plus.square"),
            appKey(id, "reopen", "Reopen Tab", ["cmd", "shift", "t"], symbol: "arrow.uturn.backward"),
            appKey(id, "address", "Address Bar", ["cmd", "l"], symbol: "magnifyingglass"),
            appKey(id, "reader", "Reader", ["cmd", "shift", "r"], symbol: "doc.text"),
            appKey(id, "next-tab", "Next Tab", ["ctrl", "tab"], symbol: "arrow.right.square"),
            appKey(id, "bookmarks", "Bookmarks", ["cmd", "option", "b"], symbol: "book"),
        ])
    }

    static var macPage: DeckPage {
        DeckPage(id: DeckPage.macID, title: "Mac", kind: .custom, keys: [
            key("mac.mission", "Mission Control", glyph: .pixel(id: "mission"), .system(action: .missionControl)),
            key("mac.desktop", "Show Desktop", glyph: .pixel(id: "desktop"), .system(action: .showDesktop)),
            key("mac.lock", "Lock Screen", glyph: .pixel(id: "lock"), .shortcut(keys: ["ctrl", "cmd", "q"])),
            key("mac.spotlight", "Spotlight", glyph: .pixel(id: "search"), .shortcut(keys: ["cmd", "space"])),
        ])
    }

    static func key(_ id: String, _ label: String, glyph: KeyGlyph, _ action: Action) -> DeckKey {
        DeckKey(id: "demo.\(id)", appearance: KeyAppearance(label: label, glyph: glyph), action: action)
    }

    /// An app page key, with the ID an imported menu shortcut would get.
    static func appKey(_ bundleID: String, _ slug: String, _ label: String, _ keys: [String], symbol: String) -> DeckKey {
        DeckKey(
            id: "demo.\(bundleID.dropFirst(bundlePrefix.count)).\(slug)",
            appearance: KeyAppearance(label: label, glyph: .symbol(name: symbol)),
            action: .appShortcut(bundleID: bundleID, keys: keys)
        )
    }

    // MARK: - Sample habits (Now)

    /// A week of made-up use ending at `now`: Writer usually follows
    /// Editor, and a few Editor keys are pressed most days, so Now has its
    /// "After Editor" and "Used 9× this week" reasons to show.
    public static func habits(now: Date, calendar: Calendar = .current) -> HabitLog {
        var log = HabitLog()
        for day in 0..<7 {
            let base = now.addingTimeInterval(-Double(day) * 24 * 60 * 60 - 30 * 60)
            log.recordSwitch(from: editor.bundleID, to: writer.bundleID, at: base)
            if day % 3 == 0 { log.recordSwitch(from: editor.bundleID, to: browser.bundleID, at: base.addingTimeInterval(-600)) }
            for (index, keyID) in frequentEditorKeys.enumerated() where day < 7 - index * 2 {
                log.recordPress(keyID: keyID, bundleID: editor.bundleID, at: base.addingTimeInterval(Double(index) * 60), calendar: calendar)
                if index == 0 {
                    log.recordPress(keyID: keyID, bundleID: editor.bundleID, at: base.addingTimeInterval(120), calendar: calendar)
                }
            }
        }
        return log
    }

    /// The Deck's press counts for the same week (the essentials ranking).
    public static func usage(now: Date) -> ShortcutUsage {
        var usage = ShortcutUsage()
        for day in 0..<7 {
            let base = now.addingTimeInterval(-Double(day) * 24 * 60 * 60)
            for (index, keyID) in frequentEditorKeys.enumerated() where day < 7 - index * 2 {
                usage.record(bundleID: editor.bundleID, keyID: keyID, at: base.addingTimeInterval(Double(index) * 60))
            }
        }
        return usage
    }

    /// Editor keys pressed most often first.
    static let frequentEditorKeys = ["demo.editor.export-share", "demo.editor.brush", "demo.editor.new-layer", "demo.editor.export"]

    // MARK: - Menus, Ask and the Live field

    /// Editor's menu shortcuts as the Mac's menu walk would send them, so
    /// the Pages panel shows finished suggestions instead of "Reading
    /// Editor's menus…" (the demo has no Mac to read them). None repeats a
    /// key already on Editor's page.
    public static var menuShortcuts: [String: [AppShortcutBinding]] {
        let id = editor.bundleID
        func item(_ slug: String, _ menu: String, _ title: String, _ keys: [String], _ symbol: String) -> AppShortcutBinding {
            AppShortcutBinding(
                id: "demo.menu.editor.\(slug)",
                bundleID: id,
                displayName: "\(menu) › \(title)",
                keys: keys,
                sfSymbol: symbol,
                category: menu
            )
        }
        return [id: [
            item("crop", "Image", "Crop", ["cmd", "option", "c"], "crop"),
            item("merge", "Layer", "Merge Down", ["cmd", "e"], "square.2.layers.3d.bottom.filled"),
            item("invert", "Select", "Invert", ["cmd", "shift", "i"], "circle.lefthalf.filled"),
            item("resize", "Image", "Resize", ["cmd", "option", "i"], "arrow.up.left.and.down.right.magnifyingglass"),
        ]]
    }

    /// Ask's "Try" examples in the demo: brand-free requests that use the
    /// sample apps, in place of the app's own examples (which name real
    /// apps).
    public static let askExamples = [
        "Open Writer and make a new page",
        "Pause playback and lock the screen",
        "Take a screenshot",
        "Press ⌘⇧P",
        "Show Mission Control",
        "Make a key that exports and sends",
    ]

    /// The text of the field in front on the sample Mac (a draft in
    /// Writer), with the caret at its end.
    public static let liveFieldText = "Poster ideas: bigger title, warmer colours, and send the proof to the print shop by Friday."

    /// The sample Mac's focused field, as its `textState` message would
    /// carry it: readable, editable, native text. The demo hands it to the
    /// Type panel's Live field so its badge reads "In sync".
    public static func focusedText(revision: UInt32 = 1) -> FocusedTextState {
        let length = liveFieldText.utf16.count
        return FocusedTextState(
            field: FieldToken(7),
            revision: revision,
            readable: .yes,
            window: TextWindow(start: 0, value: liveFieldText),
            length: length,
            selection: .caret(length),
            canSetSelection: true,
            canEdit: true,
            engine: .native
        )
    }

    // MARK: - Checks

    /// Words that must never appear in the demo's text: brands, Apple
    /// product names and real app names (App Review guideline 2.3.7 and
    /// the listing's trademark rules in `AppStore/StoreListing.md`).
    public static let forbiddenWords: [String] = [
        "apple", "mac os", "macos", "macbook", "imac", "ipad", "iphone", "studio display", "pro display",
        "safari", "finder", "xcode", "keynote", "pages", "numbers", "music", "mail", "notes", "terminal",
        "chrome", "google", "slack", "whatsapp", "claude", "anthropic", "figma", "photoshop", "adobe",
        "spotify", "notion", "microsoft", "vscode", "vs code", "stream deck", "elgato",
    ]

    /// Every visible string the demo shows (names, page titles, labels).
    public static var visibleText: [String] {
        var text = [macName, secondMacName, display.name]
        text += apps.map(\.name)
        for page in deck.pages {
            text.append(page.title)
            text += page.keys.map(\.label)
        }
        for bindings in menuShortcuts.values {
            text += bindings.map(\.displayName)
        }
        text += askExamples
        text.append(liveFieldText)
        return text
    }
}
