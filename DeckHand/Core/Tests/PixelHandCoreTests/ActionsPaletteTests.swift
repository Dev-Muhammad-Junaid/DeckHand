//
//  ActionsPaletteTests.swift
//  PixelHandCoreTests
//
//  `08-Deck-Rethink.md` §6: the Action library, the "Ask me" step (its
//  coding, where answers go, and that the wire never carries one), the
//  Action editor's model, Ask creating draft Actions, and the ⌘K palette's
//  search and ranking.
//

import Foundation
import PixelHandCore
import Testing

private let chrome = "com.google.Chrome"
private let whatsApp = "net.whatsapp.WhatsApp"
private let finder = "com.apple.finder"

private func typeAnswer(_ suffix: String = "") -> SequenceStep {
    .run(action: .typeText(text: AskMeStep.answerToken + suffix))
}

// MARK: - Library

@Suite("Action library recipes")
struct ActionLibraryRecipeTests {
    @Test("Every app in the plan has 2 to 5 Actions, and the Mac has its own")
    func coverage() {
        let apps = [ActionRecipes.chrome, ActionRecipes.safari, ActionRecipes.finder, ActionRecipes.whatsApp, ActionRecipes.slack,
                    ActionRecipes.claude, ActionRecipes.mail, ActionRecipes.notes, ActionRecipes.xcode, ActionRecipes.vsCode,
                    ActionRecipes.zoom, ActionRecipes.spotify, ActionRecipes.music, ActionRecipes.messages, ActionRecipes.terminal]
        #expect(apps.count == 15)
        for app in apps {
            let count = ActionRecipes.recipes(for: app).count
            #expect((2...5).contains(count), "\(app) has \(count)")
        }
        let mac = ActionRecipes.mac.map(\.title)
        #expect(mac.contains("Focus"))
        #expect(mac.contains("Start a call"))
    }

    @Test("Every recipe is a valid, storable sequence with a unique ID and a glyph that exists")
    func valid() {
        var ids = Set<String>()
        for recipe in ActionRecipes.all {
            #expect(ids.insert(recipe.id).inserted, "duplicate \(recipe.id)")
            #expect(ActionValidation.isValid(recipe.action, storable: true), "\(recipe.id): \(ActionValidation.issues(in: recipe.action, storable: true))")
            #expect(DeckValidation.keyIssues(recipe.key).isEmpty, "\(recipe.id)")
            #expect(PixelGlyphs.named(recipe.glyphName) != nil, "\(recipe.id) glyph \(recipe.glyphName)")
            #expect(recipe.steps.count >= 2, "\(recipe.id) is one step")
            #expect(!recipe.title.hasSuffix("…") && !recipe.title.hasSuffix("..."))
        }
    }

    @Test("An app's recipe brings its own app forward first, and every question is answered somewhere")
    func appFirst() {
        for recipe in ActionRecipes.all {
            if let bundleID = recipe.bundleID {
                #expect(recipe.steps.first?.action?.bundleID == bundleID, "\(recipe.id)")
                #expect(ActionRanking.bundleID(of: recipe.action) == bundleID, "\(recipe.id)")
            }
            for (index, step) in recipe.steps.enumerated() where step.askPrompt != nil {
                #expect(ActionEditing.note(for: index, in: recipe.steps)?.hasPrefix("Your answer is typed at step") == true, "\(recipe.id)")
            }
        }
    }

    @Test("The mockup's Actions are there with their steps")
    func mockup() throws {
        let copy = try #require(ActionRecipes.recipe(id: "chrome.copyLink"))
        #expect(copy.stepsLine() == "⌘L → ⌘C → esc")
        let find = try #require(ActionRecipes.recipe(id: "whatsapp.findChat"))
        #expect(find.stepsLine() == "⌘F → Ask: Which chat? → type answer → wait 0.5 s → ↓ → ↩")
        let clean = try #require(ActionRecipes.recipe(id: "xcode.cleanRun"))
        #expect(clean.steps.compactMap { $0.action?.chordKeys } == [["cmd", "shift", "k"], ["cmd", "r"]])
    }

    @Test("Suggestions leave out what the deck has; adding puts it on the app page once")
    func suggestAndAdd() throws {
        var deck = DeckDocument.empty
        let before = deck.actionSuggestions(for: chrome)
        #expect(before.count == ActionRecipes.recipes(for: chrome).count)
        let recipe = before[0]
        let result = deck.addAction(recipe)
        guard case let .added(pageID) = result else { Issue.record("not added: \(result)"); return }
        let page = try #require(deck.page(id: pageID))
        #expect(page.appBundleID == chrome)
        #expect(page.keys.contains { $0.id == recipe.keyID && $0.action == recipe.action })
        #expect(deck.addAction(recipe) == .alreadyThere)
        #expect(!deck.actionSuggestions(for: chrome).contains(recipe))
        #expect(ActionRecipes.recipe(forKeyID: recipe.keyID) == recipe)
        #expect(DeckValidation.issues(in: deck).isEmpty)
    }

    @Test("A Mac Action goes on the Mac page")
    func macAction() throws {
        var deck = DeckDocument.empty
        let focus = try #require(ActionRecipes.mac.first)
        guard case let .added(pageID) = deck.addAction(focus) else { Issue.record("not added"); return }
        #expect(deck.page(id: pageID)?.isMacPage == true)
    }

    @Test("A used Action ranks first on its app page; an unused one doesn't jump the queue")
    func ranking() throws {
        var deck = DeckDocument.empty
        let recipe = try #require(ActionRecipes.recipe(id: "chrome.incognito"))
        _ = deck.addAction(recipe)
        let index = try #require(deck.pages.firstIndex { $0.appBundleID == chrome })
        // A pinned key still leads.
        var pinned = DeckKey(id: "imported.chrome.pinned", label: "Pinned", action: .appShortcut(bundleID: chrome, keys: ["cmd", "y"]))
        pinned.category = "History"
        pinned.pinnedToFirstRow = true
        deck.pages[index].keys.append(pinned)

        let unused = deck.shortcutShelves(for: chrome, usage: [:])
        let used = deck.shortcutShelves(for: chrome, usage: [recipe.keyID: 1])
        #expect(used.ranked.first?.key.id == pinned.id)
        #expect(used.ranked.dropFirst().first?.key.id == recipe.keyID)
        let unusedIndex = try #require(unused.ranked.firstIndex { $0.key.id == recipe.keyID })
        #expect(unusedIndex >= 1)
        #expect(ActionRanking.boost(for: recipe.key, usage: 0) == 0)
        // The strip: the used Action leads and takes a chip's place.
        #expect(used.stripActions.map(\.key.id) == [recipe.keyID])
        #expect(unused.stripActions.isEmpty)
        #expect(used.strip.count + used.stripActions.count <= ShortcutRanking.stripLimit)
        #expect(deck.stripActions(for: chrome, usage: [recipe.keyID: 1]).map(\.id) == [recipe.keyID])
        #expect(ActionRanking.boost(for: pinned, usage: 9) == 0)
    }
}

// MARK: - Ask me

@Suite("Ask me step")
struct AskMeStepTests {
    @Test("Round-trips through JSON as {\"ask\":{\"prompt\":…}}")
    func coding() throws {
        let step = SequenceStep.ask(prompt: "Which chat?")
        let data = try JSONEncoder().encode(step)
        #expect(String(decoding: data, as: UTF8.self) == #"{"ask":{"prompt":"Which chat?"}}"#)
        #expect(try JSONDecoder().decode(SequenceStep.self, from: data) == step)
        let action = Action.sequence(steps: [.run(action: .shortcut(keys: ["cmd", "f"])), step, typeAnswer()])
        #expect(try JSONDecoder().decode(Action.self, from: JSONEncoder().encode(action)) == action)
    }

    @Test("A missing prompt decodes as empty (invalid, not a crash); older steps still decode")
    func lenient() throws {
        let missing = try JSONDecoder().decode(SequenceStep.self, from: Data(#"{"ask":{}}"#.utf8))
        #expect(missing == .ask(prompt: ""))
        #expect(!ActionValidation.isValid(.sequence(steps: [missing]), storable: true))
        let delay = try JSONDecoder().decode(SequenceStep.self, from: Data(#"{"delay":{"milliseconds":300}}"#.utf8))
        #expect(delay == .delay(milliseconds: 300))
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(SequenceStep.self, from: Data(#"{"ask":{"prompt":"a"},"delay":{"milliseconds":1}}"#.utf8))
        }
    }

    @Test("Stored keys may ask; the wire never carries a question")
    func wire() {
        let action = Action.sequence(steps: [.ask(prompt: "Folder name"), typeAnswer("\n")])
        #expect(ActionValidation.isValid(action, storable: true))
        #expect(ActionValidation.issues(in: action, storable: false).contains(.askOnDeviceOnly))
        #expect(!RemoteInputValidation.isAcceptable(action))
        #expect(RemoteInputValidation.sanitize(.deck(.run(requestID: "r1", action: action))) == nil)
        let resolved = AskMeStep.runnable(action, answers: ["Invoices"])
        #expect(resolved == .sequence(steps: [.run(action: .typeText(text: "Invoices\n"))]))
        #expect(RemoteInputValidation.isAcceptable(resolved!))
    }

    @Test("The answer fills the next {answer} step, else is typed right after the question")
    func resolve() {
        let steps: [SequenceStep] = [
            .run(action: .shortcut(keys: ["cmd", "f"])),
            .ask(prompt: "Which chat?"),
            .delay(milliseconds: 100),
            typeAnswer(),
            .ask(prompt: "Message"),
            .run(action: .shortcut(keys: ["return"])),
        ]
        let out = AskMeStep.resolve(steps, answers: ["Mum", "On my way"])
        #expect(out == [
            .run(action: .shortcut(keys: ["cmd", "f"])),
            .delay(milliseconds: 100),
            .run(action: .typeText(text: "Mum")),
            .run(action: .typeText(text: "On my way")),
            .run(action: .shortcut(keys: ["return"])),
        ])
        #expect(AskMeStep.resolve(steps, answers: ["one"]) == nil)
    }

    @Test("Answers are one line, trimmed and capped; an empty answer types nothing")
    func answers() {
        #expect(AskMeStep.cleanAnswer("  two\nlines \r\n") == "two lines")
        #expect(AskMeStep.cleanAnswer(String(repeating: "x", count: 900)).count == AskMeStep.maxAnswerLength)
        let steps: [SequenceStep] = [.ask(prompt: "Name"), typeAnswer(), .run(action: .shortcut(keys: ["return"]))]
        #expect(AskMeStep.resolve(steps, answers: [""]) == [.run(action: .shortcut(keys: ["return"]))])
        #expect(AskMeStep.resolve([.ask(prompt: "Name")], answers: [" "]) == [])
    }

    @Test("Questions make the key type; too many or blank questions are refused")
    func validation() {
        let asks = Action.sequence(steps: [.ask(prompt: "Who?")])
        #expect(asks.typesText)
        #expect(asks.asksQuestions)
        #expect(asks.askPrompts == ["Who?"])
        let five = Action.sequence(steps: Array(repeating: SequenceStep.ask(prompt: "Q"), count: AskMeStep.maxQuestions + 1))
        #expect(ActionValidation.issues(in: five, storable: true).contains(.tooManyQuestions))
        #expect(ActionValidation.issues(in: .sequence(steps: [.ask(prompt: " ")]), storable: true).contains(.badPrompt))
        #expect(!AskMeStep.isPrompt(String(repeating: "q", count: AskMeStep.maxPromptLength + 1)))
        #expect(ActionValidation.Issue.badPrompt.message.contains("question"))
    }

    @Test("Widgets and Siri don't list a key that asks questions")
    func widgets() {
        var deck = DeckDocument.empty
        _ = deck.addAction(ActionRecipes.recipe(id: "finder.newFolder")!)
        _ = deck.addAction(ActionRecipes.recipe(id: "finder.downloads")!)
        let snapshot = WidgetDeckSnapshot.make(from: deck, macs: [], isPro: true, now: Date())
        #expect(!snapshot.allKeys.contains { $0.id == ActionRecipes.recipe(id: "finder.newFolder")!.keyID })
        #expect(snapshot.allKeys.contains { $0.id == ActionRecipes.recipe(id: "finder.downloads")!.keyID })
    }

    @Test("Run plan: ask, confirm typing, or send")
    func runPlan() {
        let asks = Action.sequence(steps: [.ask(prompt: "Who?"), typeAnswer()])
        #expect(ActionRunPlan.make(for: asks, confirm: false) == .ask(prompts: ["Who?"], action: asks))
        #expect(ActionRunPlan.make(for: .typeText(text: "hi"), confirm: false) == .confirm(.typeText(text: "hi")))
        #expect(ActionRunPlan.make(for: .shortcut(keys: ["cmd", "t"]), confirm: true) == .confirm(.shortcut(keys: ["cmd", "t"])))
        #expect(ActionRunPlan.make(for: .shortcut(keys: ["cmd", "t"]), confirm: false) == .send(.shortcut(keys: ["cmd", "t"])))
    }

    @Test("The sheet steps through questions: Next, then Run; Back returns")
    func sheet() {
        var state = AskMeSheetState(title: "Message someone", prompts: ["Which chat?", "Message"])
        #expect(state.progress == "1 of 2")
        #expect(state.primaryTitle == "Next")
        state.answer = "Mum"
        let done1 = state.advance()
        #expect(!done1)
        #expect(state.prompt == "Message")
        #expect(state.primaryTitle == "Run")
        state.answer = "Hi"
        let wentBack = state.back()
        #expect(wentBack)
        #expect(state.answer == "Mum")
        _ = state.advance()
        let done2 = state.advance()
        #expect(done2)
        #expect(state.answers == ["Mum", "Hi"])
        #expect(AskMeSheetState(title: "x", prompts: ["One"]).progress == nil)
        #expect(AskMeSheetState.footnote(appName: "WhatsApp").contains("WhatsApp"))
    }
}

// MARK: - Editor

@Suite("Action editor")
struct ActionEditorTests {
    @Test("Kinds round-trip from their templates")
    func kinds() {
        for kind in ActionStepKind.allCases {
            #expect(ActionStepKind(kind.template(frontBundleID: chrome)) == kind)
            #expect(PixelGlyphs.named(kind.glyphName) != nil)
        }
        #expect(ActionStepKind.typeText.template(frontBundleID: nil, after: [.ask(prompt: "Q")]) == typeAnswer())
    }

    @Test("Insert, move and remove keep the list in bounds")
    func edits() {
        var steps: [SequenceStep] = [.delay(milliseconds: 100)]
        steps = ActionEditing.insert(.askMe, into: steps, after: 0, frontBundleID: nil)
        #expect(steps.count == 2 && steps[1].askPrompt != nil)
        steps = ActionEditing.insert(.typeText, into: steps, frontBundleID: nil)
        #expect(steps[2] == typeAnswer())
        #expect(ActionEditing.move(steps, from: 0, by: -1) == steps)
        #expect(ActionEditing.move(steps, from: 0, by: 1)[1] == .delay(milliseconds: 100))
        #expect(ActionEditing.remove(steps, at: 9) == steps)
        #expect(ActionEditing.remove(steps, at: 0).count == 2)
        let full = Array(repeating: SequenceStep.delay(milliseconds: 1), count: ActionLimits.maxSequenceSteps)
        #expect(!ActionEditing.canAdd(full))
        #expect(ActionEditing.insert(.wait, into: full, frontBundleID: nil) == full)
    }

    @Test("Per-step problems and notes in plain words")
    func issues() {
        #expect(ActionEditing.issue(in: .ask(prompt: "")) != nil)
        #expect(ActionEditing.issue(in: .run(action: .macShortcut(name: ""))) != nil)
        #expect(ActionEditing.issue(in: .delay(milliseconds: 99_999)) != nil)
        #expect(ActionEditing.issue(in: .run(action: .shortcut(keys: ["cmd", "t"]))) == nil)
        let steps: [SequenceStep] = [.ask(prompt: "Q"), .run(action: .shortcut(keys: ["cmd", "t"])), typeAnswer()]
        #expect(ActionEditing.note(for: 0, in: steps) == "Your answer is typed at step 3.")
        #expect(ActionEditing.note(for: 0, in: [.ask(prompt: "Q")]) == "Your answer is typed right after this step.")
        #expect(ActionEditing.note(for: 0, in: [typeAnswer()])?.contains("No question") == true)
        #expect(ActionEditing.issues(in: []).contains(ActionValidation.Issue.emptySequence.message))
    }

    @Test("Test sends one step, with a sample answer where it needs one")
    func test() {
        #expect(ActionEditing.testAction(for: .delay(milliseconds: 1)) == nil)
        #expect(ActionEditing.testAction(for: .run(action: .shortcut(keys: ["cmd", "t"]))) == .shortcut(keys: ["cmd", "t"]))
        #expect(ActionEditing.testAction(for: typeAnswer("\n"), answer: "Mum") == .typeText(text: "Mum\n"))
        #expect(ActionEditing.testAction(for: typeAnswer(), answer: "") == nil)
        #expect(ActionEditing.testAction(for: .ask(prompt: "Q"), answer: "hello") == .typeText(text: "hello"))
        #expect(ActionEditing.testNeedsAnswer(typeAnswer()))
        #expect(!ActionEditing.testNeedsAnswer(.delay(milliseconds: 1)))
        let steps: [SequenceStep] = [.ask(prompt: "Which chat?"), .delay(milliseconds: 1), typeAnswer()]
        #expect(ActionEditing.testPrompt(for: 2, in: steps) == "Which chat?")
    }
}

// MARK: - Ask creates Actions

@Suite("Ask drafts Actions")
struct AskDraftActionTests {
    let parser = AskCommandParser()

    @Test("\"make a key that …\" is a draft; other requests aren't")
    func draftBody() {
        #expect(AskCommandParser.draftBody("Make a key that copies the page link") == "copies the page link")
        #expect(AskCommandParser.draftBody("please create an action to open Slack") == "open Slack")
        #expect(AskCommandParser.draftBody("make me a button which locks the screen") == "locks the screen")
        #expect(AskCommandParser.draftBody("make a new tab") == nil)
        #expect(AskCommandParser.draftBody("open Safari") == nil)
        #expect(!parser.plan("open Safari and make a new tab").isDraft)
    }

    @Test("A request the library knows uses its ready-made Action")
    func library() {
        let plan = parser.plan("make a key that copies the page link and opens it in Incognito")
        #expect(plan.isDraft)
        #expect(plan.intent == .makeKey)
        let recipe = ActionRecipes.recipe(id: "chrome.incognito")!
        #expect(plan.steps == recipe.steps.map(AskStep.init(sequenceStep:)))
        #expect(plan.notes.first?.contains("Reopen in Incognito") == true)
        #expect(plan.saveBlocker == nil)
        #expect(plan.savedAction == recipe.action)

        let finder = parser.plan("make a key that makes a new folder, named")
        #expect(finder.steps.contains(.ask(prompt: "Folder name")))
        #expect(ActionRecipes.match("New chat with someone in WhatsApp")?.id == "whatsapp.newChat")
        #expect(ActionRecipes.match("bake a cake") == nil)
    }

    @Test("Otherwise the body is planned, third-person verbs read as commands")
    func parsed() {
        let plan = parser.plan("Make a key that opens Safari and makes a new tab")
        #expect(plan.isDraft)
        #expect(plan.steps == [.action(.launchApp(bundleID: "com.apple.Safari")), .action(.appShortcut(bundleID: "com.apple.Safari", keys: ["cmd", "t"]))])
        #expect(plan.request == "Make a key that opens Safari and makes a new tab")
        #expect(plan.keyLabel() == "Opens Safari and makes a new tab")
    }

    @Test("\"ask me …\" adds a question and \"type it\" types the answer")
    func askMe() {
        let plan = parser.plan("press cmd f, ask me which chat, type it and press return")
        #expect(plan.steps == [
            .action(.shortcut(keys: ["cmd", "f"])),
            .ask(prompt: "Which chat?"),
            .typeText(AskMeStep.answerToken),
            .action(.shortcut(keys: ["return"])),
        ])
        #expect(plan.askPrompts == ["Which chat?"])
        #expect(AskSafety.reason(for: .ask(prompt: "Q")) == .typesText)
        let answered = plan.answering(["Mum"])
        #expect(answered?.steps == [.action(.shortcut(keys: ["cmd", "f"])), .typeText("Mum"), .action(.shortcut(keys: ["return"]))])
        #expect(plan.savedAction == .sequence(steps: [
            .run(action: .shortcut(keys: ["cmd", "f"])), .ask(prompt: "Which chat?"),
            .run(action: .typeText(text: AskMeStep.answerToken)), .run(action: .shortcut(keys: ["return"])),
        ]))
        #expect(AskCommandParser.askPrompt("ask me for the folder name") == "Folder name")
    }

    @Test("A blank question is a plan problem at its step")
    func badQuestion() {
        let plan = AskPlan(request: "x", steps: [.ask(prompt: "")], source: .edited)
        #expect(plan.issues.contains(.badQuestion(index: 0)))
        #expect(plan.issues.first { $0.stepIndex == 0 } != nil)
    }

    @Test("Plans saved before the intent field still decode, as run plans")
    func legacyPlan() throws {
        let json = #"{"request":"Take a screenshot","steps":[],"notes":[],"source":"parser"}"#
        let plan = try JSONDecoder().decode(AskPlan.self, from: Data(json.utf8))
        #expect(plan.intent == nil)
        #expect(!plan.isDraft)
    }

    @Test("A draft makes Save as key the primary, in the same button order")
    func flow() {
        var flow = AskFlow()
        flow.apply(.submit("make a key that …"))
        flow.apply(.planReady)
        #expect(flow.primaryAction() == .run)
        flow.isDraft = true
        #expect(flow.primaryAction() == .saveAsKey)
        #expect(flow.actions == [.run, .saveAsKey, .edit, .newRequest])
    }
}

// MARK: - Palette

@Suite("⌘K palette")
struct PaletteSearchTests {
    private func item(_ id: String, _ title: String, _ kind: PaletteItem.Kind = .key, keys: [String] = ["cmd", "t"], usage: Double = 0) -> PaletteItem {
        PaletteItem(id: id, title: title, kind: kind, action: .shortcut(keys: keys), usage: usage)
    }

    @Test("An empty field shows recent runs, newest first, only ones that still exist")
    func recents() {
        let items = [item("a", "New Tab"), item("b", "Lock Screen", keys: ["cmd", "ctrl", "q"])]
        let results = PaletteSearch.results(query: "  ", items: items, recents: ["b", "gone", "a"])
        #expect(results.map(\.id) == ["b", "a"])
        #expect(PaletteSearch.results(query: "", items: items).isEmpty)
        var recent = PaletteRecents()
        for id in ["a", "b", "a"] { recent.record(id) }
        #expect(recent.ids == ["a", "b"])
        for n in 0..<20 { recent.record("x\(n)") }
        #expect(recent.ids.count == PaletteRecents.limit)
    }

    @Test("Prefix beats word start beats contains beats fuzzy; no match is left out")
    func scoring() {
        let q = PaletteSearch.normalize("new")
        #expect(PaletteSearch.matchScore(query: q, item: item("1", "New Tab")) > PaletteSearch.matchScore(query: q, item: item("2", "Open New Window")))
        #expect(PaletteSearch.matchScore(query: "ab", item: item("3", "New Tab")) > 0)
        #expect(PaletteSearch.matchScore(query: "zz", item: item("4", "New Tab")) == 0)
        #expect(PaletteSearch.matchScore(query: "nt", item: item("5", "New Tab")) > 0)
        #expect(PaletteSearch.matchScore(query: "reopen", item: item("6", "Réopen Closed")) >= 80)
        #expect(PaletteSearch.matchScore(query: "tab new", item: item("7", "New Tab")) == 55)
    }

    @Test("Return runs a strong match; a sentence with no strong match goes to Ask")
    func top() {
        let items = [item("a", "New Tab"), item("b", "New Window", keys: ["cmd", "n"]), item("c", "Lock Screen", .mac, keys: ["cmd", "ctrl", "q"])]
        let results = PaletteSearch.results(query: "new t", items: items)
        #expect(PaletteSearch.top(results)?.item?.id == "a")
        #expect(results.last == .ask("new t"))
        let sentence = PaletteSearch.results(query: "open safari and go to apple.com", items: items)
        #expect(sentence.first == .ask("open safari and go to apple.com"))
    }

    @Test("Ties: deck keys, then Actions, menu commands, Mac; used and recent rise; one row per action")
    func ties() {
        let items = [
            item("mac", "Lock", .mac, keys: ["cmd", "1"]),
            item("menu", "Lock", .menu, keys: ["cmd", "2"]),
            item("action", "Lock", .action, keys: ["cmd", "3"]),
            item("key", "Lock", .key, keys: ["cmd", "4"]),
            item("dup", "Lock", .menu, keys: ["cmd", "4"]),
        ]
        let ids = PaletteSearch.results(query: "lock", items: items).compactMap(\.item?.id)
        #expect(ids == ["key", "action", "menu", "mac"])
        let used = PaletteSearch.results(query: "lock", items: items.map { var i = $0; if i.id == "mac" { i.usage = 8 }; return i })
        #expect(used.first?.item?.id == "mac")
        let recent = PaletteSearch.results(query: "lock", items: items, recents: ["menu"])
        #expect(recent.first?.item?.id == "menu")
        #expect(PaletteSearch.results(query: "lock", items: items, limit: 3).count == 3)
    }

    @Test("The catalog lists deck keys, Actions, the front app's menu commands and Mac keys")
    func catalog() {
        var deck = DeckDocument.empty
        _ = deck.addAction(ActionRecipes.recipe(id: "chrome.copyLink")!)
        let index = deck.pages.firstIndex { $0.appBundleID == chrome }!
        deck.pages[index].keys.append(DeckKey(id: "k1", label: "New Tab", action: .appShortcut(bundleID: chrome, keys: ["cmd", "t"])))
        let menu = [
            AppShortcutBinding(id: "m1", bundleID: chrome, displayName: "File › New Tab", keys: ["cmd", "t"], category: "File"),
            AppShortcutBinding(id: "m2", bundleID: chrome, displayName: "History › Show Full History", keys: ["cmd", "y"], category: "History"),
            AppShortcutBinding(id: "m3", bundleID: chrome, displayName: "Apple › Lock Screen", keys: ["cmd", "ctrl", "q"], category: "Apple"),
        ]
        let items = PaletteCatalog.items(document: deck, frontBundleID: chrome, frontAppName: "Chrome", menuCommands: menu)
        let kinds = Dictionary(grouping: items, by: \.kind)
        #expect(kinds[.action]?.contains { $0.id == "key." + ActionRecipes.recipe(id: "chrome.copyLink")!.keyID } == true)
        #expect(kinds[.action]?.contains { $0.id == "recipe.chrome.incognito" } == true)
        #expect(kinds[.action]?.contains { $0.id == "recipe.chrome.copyLink" } == false)
        #expect(kinds[.key]?.contains { $0.title == "New Tab" } == true)
        #expect(kinds[.menu]?.map(\.title) == ["Show Full History"])
        #expect(kinds[.mac]?.contains { $0.title == "Lock Screen" } == true)
        #expect(Set(items.map(\.id)).count == items.count)
        let results = PaletteSearch.results(query: "history", items: items)
        #expect(results.first?.item?.kind == .menu)
    }
}
