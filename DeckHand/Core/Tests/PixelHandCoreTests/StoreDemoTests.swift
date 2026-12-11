//
//  StoreDemoTests.swift
//  PixelHandCoreTests
//
//  The App Store screenshot demo (`PH_DEMO_STORE=1`, `AppStore/Screenshots.md`):
//  it can't run in a Release build, it shows nothing real, and its sample
//  deck is one the app keeps as it is.
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("Store screenshot demo")
struct StoreDemoTests {
    // MARK: Gate

    @Test("A Release build never runs the demo, whatever the environment says")
    func releaseNeverRuns() {
        for value in ["1", "YES", "true", ""] {
            #expect(!StoreDemo.isEnabled(environment: [StoreDemo.environmentKey: value], isDebugBuild: false))
        }
        #expect(!StoreDemo.isEnabled(environment: [:], isDebugBuild: false))
    }

    @Test("A Debug build runs it only with PH_DEMO_STORE=1")
    func debugNeedsTheVariable() {
        #expect(StoreDemo.isEnabled(environment: ["PH_DEMO_STORE": "1"], isDebugBuild: true))
        #expect(!StoreDemo.isEnabled(environment: [:], isDebugBuild: true))
        for value in ["0", "YES", "true", " 1", ""] {
            #expect(!StoreDemo.isEnabled(environment: ["PH_DEMO_STORE": value], isDebugBuild: true))
        }
        #expect(!StoreDemo.isEnabled(environment: ["PH_QA_OUT": "1"], isDebugBuild: true))
    }

    /// The app side is compiled only in Debug: every file in
    /// `DeckHandiOS/StoreDemo/` is one `#if DEBUG … #endif` block, except
    /// the launch switch, whose Release branch is the constant `false`.
    @Test("The app's demo files are compiled out of Release builds")
    func appFilesAreDebugOnly() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // PixelHandCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Core
            .deletingLastPathComponent() // DeckHand
            .appendingPathComponent("DeckHandiOS/StoreDemo", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        #expect(names.contains("StoreDemoLaunch.swift"))
        #expect(names.count >= 2)
        for name in names {
            let source = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            let code = source
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("//") }
            if name == "StoreDemoLaunch.swift" {
                // `#if DEBUG` … `#else` … `static let isActive = false` … `#endif`.
                let release = code.drop { $0 != "#else" }.prefix { $0 != "#endif" }
                #expect(code.contains("#if DEBUG"), "\(name) has no #if DEBUG")
                #expect(release.contains("static let isActive = false"), "\(name): the Release branch must be the constant false")
                #expect(release.count == 2, "\(name): the Release branch holds only the constant")
            } else {
                let body = code.drop { $0.hasPrefix("import ") }
                #expect(body.first == "#if DEBUG", "\(name) must start with #if DEBUG after its imports")
                #expect(code.last == "#endif", "\(name) must end with #endif")
                #expect(!code.contains("#else"), "\(name) must have no Release branch")
            }
        }
    }

    /// The drawn desktop picture is bundled for Debug only, and has the
    /// sample display's size.
    @Test("The demo's picture matches the sample display and stays out of Release")
    func pictureIsDebugOnly() throws {
        let deckHand = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let png = try Data(contentsOf: deckHand.appendingPathComponent("DeckHandiOS/StoreDemo/\(StoreDemo.mirrorAssetName).png"))
        // PNG signature, then the IHDR chunk: width and height, big-endian.
        #expect(png.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        func uint32(at offset: Int) -> Int {
            png[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) }
        }
        #expect(uint32(at: 16) == StoreDemo.display.width)
        #expect(uint32(at: 20) == StoreDemo.display.height)
        let project = try String(contentsOf: deckHand.appendingPathComponent("project.yml"), encoding: .utf8)
        #expect(project.contains("EXCLUDED_SOURCE_FILE_NAMES: \(StoreDemo.mirrorAssetName).png"))
    }

    // MARK: Content

    @Test("Nothing the demo shows names a brand, an Apple product or a real app")
    func noBrands() {
        for text in StoreDemo.visibleText {
            let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
            let lowered = text.lowercased()
            for forbidden in StoreDemo.forbiddenWords {
                let hit = forbidden.contains(" ") ? lowered.contains(forbidden) : words.contains(forbidden)
                #expect(!hit, "“\(text)” uses “\(forbidden)”")
            }
        }
        for app in StoreDemo.apps {
            #expect(app.bundleID.hasPrefix("app.pixelhand.demo."))
            #expect(PixelGlyphs.named(app.glyph) != nil, "\(app.name)'s icon glyph \(app.glyph) isn't in the set")
        }
    }

    @Test("The sample deck is valid and already cleaned up, so the app keeps it")
    func deckIsValid() throws {
        let deck = StoreDemo.deck
        #expect(DeckValidation.isValid(deck))
        #expect(!DeckMigration.needsShortcutCleanup(deck))
        let decoded = try DeckMigration.decode(DeckMigration.encode(deck))
        #expect(decoded == deck)
        #expect(deck.appPage(for: StoreDemo.frontApp.bundleID) != nil)
        #expect(deck.macPage != nil)
        // Every pixel glyph the keys name is in the set.
        for page in deck.pages {
            for key in page.keys {
                if case let .pixel(id)? = key.appearance.glyph {
                    #expect(PixelGlyphs.named(id) != nil, "\(key.label): \(id)")
                }
            }
        }
    }

    @Test("The front app's page has a full row of essentials and an Action")
    func frontAppHasEssentials() {
        let deck = StoreDemo.deck
        let strip = deck.stripBindings(for: StoreDemo.frontApp.bundleID, appName: StoreDemo.frontApp.name, usage: [:], limit: ShortcutRanking.stripLimit)
        #expect(strip.count == ShortcutRanking.stripLimit)
        let page = deck.appPage(for: StoreDemo.frontApp.bundleID)
        #expect(page?.keys.contains { if case .sequence = $0.action { true } else { false } } == true)
    }

    @Test("The sample week gives Now an app that follows and keys used this week")
    func habitsHaveReasons() {
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        let log = StoreDemo.habits(now: now)
        #expect(log.switches[StoreDemo.editor.bundleID]?[StoreDemo.writer.bundleID] != nil)
        let first = log.keys[StoreDemo.frequentEditorKeys[0]]
        #expect((first?.uses(inWeekBefore: now.timeIntervalSinceReferenceDate) ?? 0) >= 7)
        let usage = StoreDemo.usage(now: now)
        #expect(!usage.weights(bundleID: StoreDemo.editor.bundleID, at: now).isEmpty)
        // Same input, same output: screenshots don't change between runs.
        #expect(StoreDemo.habits(now: now) == log)
    }

    @Test("Editor's menus give the Pages panel a row of new suggestions")
    func menusGiveSuggestions() throws {
        let id = StoreDemo.editor.bundleID
        let menus = try #require(StoreDemo.menuShortcuts[id])
        let page = try #require(StoreDemo.deck.appPage(for: id))
        let ranked = DeckSuggestionRanker.rank(menus, bundleID: id, existing: page.keys)
        // Every menu item survives the ranker: none repeats a page key,
        // none is an excluded command, all make valid keys.
        #expect(ranked.count == menus.count)
        #expect(ranked.count >= 4)
        for suggestion in ranked {
            #expect(DeckValidation.keyIssues(suggestion.key).isEmpty, "\(suggestion.binding.displayName)")
        }
    }

    @Test("The sample field puts the Live field in sync")
    func liveFieldSyncs() {
        var reconciler = TextSyncReconciler()
        _ = reconciler.receive(StoreDemo.focusedText(), now: 1)
        #expect(reconciler.isSynced)
        #expect(reconciler.badge(now: 1) == .sync)
        #expect(reconciler.text == StoreDemo.liveFieldText)
    }

    @Test("Ask's demo examples use a sample app")
    func askExamplesAreOwn() {
        #expect(!StoreDemo.askExamples.isEmpty)
        let appNames = Set(StoreDemo.apps.map(\.name))
        let named = StoreDemo.askExamples.filter { example in appNames.contains { example.contains($0) } }
        #expect(!named.isEmpty, "At least one example uses a sample app")
    }

    /// The capture: nine distinct shots, the same list in the test and in
    /// `Screenshots.md`, the Pointer's tip and the keyboard intro off.
    @Test("The capture test, script and shot list agree")
    func captureSetup() throws {
        let deckHand = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let test = try String(contentsOf: deckHand.appendingPathComponent("PixelHandUITests/StoreScreenshotTests.swift"), encoding: .utf8)
        let script = try String(contentsOf: deckHand.appendingPathComponent("Scripts/store-screenshots.sh"), encoding: .utf8)
        let list = try String(contentsOf: deckHand.appendingPathComponent("AppStore/Screenshots.md"), encoding: .utf8)

        let names = test.components(separatedBy: "shot(\"").dropFirst()
            .compactMap { $0.split(separator: "\"").first.map(String.init) }
            .filter { $0.first?.isNumber == true }
        #expect(names.count == 9)
        #expect(Set(names).count == names.count, "Every shot has its own name")
        for (index, name) in names.enumerated() {
            #expect(name.hasPrefix(String(format: "%02d-", index + 1)), "\(name) is out of order")
            #expect(list.contains(name), "Screenshots.md doesn't list \(name)")
        }
        #expect(test.contains("\"-pixelhand.pointer.coachMarkSeen\", \"YES\""))
        #expect(test.contains("paywall-terms"))
        for domain in ["com.apple.Preferences", "com.apple.keyboard.preferences"] {
            #expect(script.contains(domain), "The script doesn't set \(domain)")
        }
        #expect(script.contains("DidShowContinuousPathIntroduction -bool true"))
        #expect(script.contains("upload/$2") && script.contains("iphone-6.9") && script.contains("ipad-13"))
    }

    @Test("The sample Mac and display have the agreed names")
    func sampleMac() {
        #expect(StoreDemo.macName == "Studio")
        #expect(StoreDemo.display.width * 10 == StoreDemo.display.height * 16)
        #expect(StoreDemo.runningBundleIDs.first == StoreDemo.frontApp.bundleID)
        #expect(Set(StoreDemo.runningBundleIDs).isSubset(of: Set(StoreDemo.apps.map(\.bundleID))))
    }
}
