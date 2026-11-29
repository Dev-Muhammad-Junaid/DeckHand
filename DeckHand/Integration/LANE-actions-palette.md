# Lane: actions-palette (Actions library, Ask me, Action editor, ⌘K palette)

Branch `claude/pixelhand-lane-actions-palette`. It starts from `origin/claude/pixelhand-integration` (`751e488`, which adds the wave 2 briefs on top of `8283b5b`), with the three wave 1 lanes merged in the brief's order: `smart-shortcuts`, `shell-edges`, `polish33`. There was one conflict, in `DesignSystem/ContextChip.swift`, and it keeps both sides: `.accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))` then `.accessibilityIdentifier(identifier)`. After the merges, Core had 1605 passing tests and the type check passed, as the brief expects.

This lane implements `Product/Design/08-Deck-Rethink.md` §6.

The protocol is unchanged (17), and the fixtures were not re-recorded. "Ask me" runs on the device. The device answers every question before it sends, so a `deck.run` never carries a question (see "How Ask me stays off the wire" below). The deck schema is also unchanged (2). The new `SequenceStep.ask` is an extra case with its own key, `{"ask":{"prompt":…}}`. Older stored steps decode as before, and a missing prompt decodes as an empty, invalid question instead of failing.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1 Action library | Fixed | 49 ready-made Actions (`ActionRecipes`). Chrome 4, Safari 3, Finder 4, WhatsApp 3, Slack 3, Claude 3, Mail 3, Notes 3, Xcode 3, VS Code 3, Zoom 3, Spotify 3, Music 3, Messages 2, Terminal 3, plus 3 for the Mac (Focus, Start a call, Tidy up). It includes every mockup example: Copy page link, Reopen in Incognito, Find chat (with Ask me), Jump to, New chat from clipboard, New folder (named), Clean and run, Focus, Start a call. Each step is the app's own default US shortcut; the first step brings the app forward, and later steps press keys in it. Every recipe is a valid storable sequence with at least 2 steps, and every question it asks is typed somewhere (tested). **Offered:** (a) "Actions for <App>" (`ph.actions.suggestions`) on each app's Deck page and the Context page. Each row shows its steps in one line ("⌘L → ⌘C → esc"). A tap tries it once; Add (`ph.actions.add`) puts it on the app's page as a key, as one undo step. At most 3 show until "Show all". Close hides the panel for that app, on this device. (b) The editor's library sheet has "Actions for <App>" and "Mac Actions" at the top. (c) The ⌘K palette. **Ranking:** a used Action gets `ActionRanking.usedBoost` (+100) on its app's page, so it leads, after pinned keys. Up to 2 used Actions lead the strip and take chip places (`ShortcutShelfLayout.stripActions`, `StripItem.action`). Pressing an Action, from a key, a chip or the palette, counts under the one app its steps work in. | Core `Deck/ActionLibraryRecipes.swift`, `Deck/ActionLibrary.swift`, `Deck/DeckEssentials.swift` (out of lane); iOS `Actions/ActionSuggestionsPanel.swift`, `Deck/ActionLibrarySheet.swift`, `Shell/ContextStrip.swift`, `Shell/PixelHandShell.swift`, `ShortcutStore.swift`, `Deck/DeckKeyButton.swift` |
| 2 "Ask me" step | Fixed | New case `SequenceStep.ask(prompt:)`, with a migration-safe decoder. Where the answer goes: the next `typeText` step that holds `{answer}` before the next question gets the answer in place of the token. If there is no such step, the answer is typed right after the question (`AskMeStep.resolve`). Answers are one line, trimmed, at most 500 characters. A question is at most 80 characters, and an Action asks at most 4. The device asks **every** question before anything runs, then sends one ordinary sequence with the answers typed in (`AskMeStep.runnable`). Cancel, or swiping the sheet away, sends nothing, so an Action is never left half run. The sheet (`ph.askme.sheet`) has the question, the field, "1 of 2", Back, Next/Run, Cancel, and a footnote that names the app the answer is typed into. It is that run's confirmation, so no second "Run?" dialog appears. It works from Deck keys, strip chips, the palette, suggestions, the editor's Test and Ask plans. A key with questions doesn't show in widgets, and Siri/widget runs of it are refused (`.notDelivered`), because they can't show the sheet. | Core `Deck/Action.swift`, `Deck/ActionLibraryAskMe.swift`, `Deck/ActionValidation.swift`, `Deck/TypedTextSummary.swift`, `Intents/WidgetDeckSnapshot.swift`; iOS `Assist/ActionRunner.swift`, `Actions/AskMeSheet.swift`, `Intents/IntentBridge.swift`; Mac `Handlers/DeckHandler.swift` |
| 3 Action editor | Fixed | `ActionStepsEditor` replaces the inspector's old `SequenceEditor`. You can add a step (Keys, Type text, Wait, Open app, Ask me, Run a shortcut) at the end, or after a step from its menu. You can edit each step: run steps reuse `ActionFields`, Ask me edits its question in place, and Wait uses a stepper. To reorder, drag, or use Move up / Move down in the row menu and the VoiceOver actions. To delete, swipe, or use Delete step in the menu. **Test** (`ph.action.test`) runs one step on the Mac; a step that types the answer first asks for a sample answer. Each step shows its problem in plain words, or a note such as "Your answer is typed at step 3." or "No question comes before this step…". A Type text step added after a question types `{answer}`, and the step's form offers "Type the answer instead". The kind is now called "Action with steps" (was "Sequence"). | Core `Deck/ActionLibraryEditing.swift`; iOS `Actions/ActionStepsEditor.swift`, `Deck/KeyInspectorSheet.swift`, `Surfaces/DeckSurface.swift` (sender environment) |
| 4 Ask creates Actions | Fixed | A request like "make a key that …", "create an action to …" or "make me a button which …" becomes a **draft** (`AskPlan.intent = .makeKey`). Its Save as key button comes first (`AskFlow.isDraft`), and nothing runs unless you tap Run. When the request describes a library Action, the draft uses that Action's steps and says so ("From the Action library: Chrome · Reopen in Incognito."). For example, "copies the page link and opens it in Incognito" gives the Incognito Action. A request that names an app picks only that app's Actions. Otherwise the parser plans the rest as usual, reading "opens" and "makes" as "open" and "make". The parser also understands "ask me for the folder name" and "ask which chat" as an Ask me step, and "type it" or "type the answer" as a step that types the answer. Plans run their questions first, through the same sheet. Plans saved before this change still decode (`intent` is optional). The Try chips gained "Make a key that copies the page link". | Core `Assist/AskPlan.swift`, `Assist/AskCommandParser.swift`, new `Assist/AskCommandParser+Actions.swift`, `Assist/AskFlow.swift`, `Assist/AskPlan+Deck.swift`, `Assist/AskPlanDraft.swift`; iOS `Assist/AskModel.swift`, `Surfaces/AskSheet.swift` |
| 5 ⌘K palette | Fixed | "✦ Ask" (shell-edges) opens Ask with the field focused. While you type a new request, `ph.palette` shows **above** the field. It searches deck keys, Actions (on the deck, plus the front app's and the Mac's library Actions), the front app's menu commands not already on the deck, and Mac keys (`PaletteCatalog`). Ranking (`PaletteSearch`): exact title, then title prefix, then word start, then all words, then contains, then app or menu words, then fuzzy. Ties go to deck keys, then Actions, then menu commands, then Mac keys; usage and recent runs move a row up. Each action shows once, with at most 8 rows. A tap runs a row. **Return runs the top row.** When nothing matches strongly (score below 50), the top row is "Ask: “…”", so Return plans the sentence. The arrow button always plans. An empty field shows "Recently run" (8 at most, on this device only, `pixelhand.palette.recent.v1`). The top row is marked by fill only. Runs get the press highlight and a haptic, never the loader. Like Ask, the palette needs Pro (Ask is `.requiresPro(.ai)`). | Core new `Assist/PaletteSearch.swift`; iOS `Assist/PaletteModel.swift`, `Actions/PaletteResultsList.swift`, `Surfaces/AskSheet.swift` |
| polish33 scroll keys | Won't fix (here) | polish33 asked for a Scroll up / Scroll down key, wired to `DeckScrollRepeater`. That needs a new `Action` case, which is a protocol change (the Mac must run it), or a device-only key kind with its own touch-down/lift handling in `DeckKeyButton`. Neither is part of §6, and the brief says not to change the protocol unless needed. Left for a later lane. | — |

Copy follows the owner's rule: no trailing "…" on buttons ("More", "Add", "Run", "Show all 4"), and selection is shown by fill only. The plan's "Find chat…" and "Jump to…" are "Find chat" and "Jump to".

Mac "Focus": macOS has no default shortcut for Do Not Disturb, so the Action hides other apps (⌥⌘H) and goes full screen (⌃⌘F). "Start a call" opens Zoom and starts a meeting (⌃⌘V). It doesn't pause music: the media key toggles, so it could start music instead.

### How Ask me stays off the wire

- `ActionValidation` with `storable: false` (the wire) adds `askOnDeviceOnly` for any question, so `RemoteInputValidation.sanitize` drops such a `deck.run`.
- `DeckHandler` (Mac) fails the step if a question ever reaches it, instead of guessing.
- A Mac on an older build never sees the case.
- `Core/PROTOCOL.md` has a note under the history table. The version stays 17.

## Linux results

- `swift test --package-path DeckHand/Core`: **1637 tests in 299 suites passed** (32 new, in `ActionsPaletteTests.swift`). The new suites are "Action library recipes", "Ask me step", "Action editor", "Ask drafts Actions" and "⌘K palette". `DeckUITests` "Action library" now expects the two Actions sections first. `ProtocolContractTests` passes with the fixtures unchanged.
- `DeckHand/Scripts/linux-typecheck/run.sh`: **build complete**. It covers `Assist/ActionRunner.swift`, `Assist/PaletteModel.swift`, `Assist/AskModel.swift`, `ShortcutStore.swift` and the Mac `DeckHandler.swift`.
- `swiftc -parse` passes on every new or edited SwiftUI file (`Actions/*.swift`, `AskSheet`, `DeckKeyButton`, `KeyInspectorSheet`, `ContextStrip`, `PixelHandShell`, `DeckSurface`, `ActionLibrarySheet`, `IntentBridge`) and on `PixelHandUITests.swift`. Braces balance (500 / 500).

## Re-check steps (iPad Pro 11" simulator, connected to a Mac)

Do each step in **portrait**, in **landscape**, and in a **Stage Manager window dragged down to iPhone width**.

1. **Palette.** Tap "✦ Ask" (or press ⌘K, or use the Ask tab or circle when narrow). The field is focused. A "Recently run" list sits above it once you have run something.
   - Type "new tab". The results above the field show New Tab (Key or Menu, with ⌘T), and the top row is filled. Press Return: ⌘T runs on the Mac, and the field loses focus.
   - Type "lock". Lock Screen (Mac) is listed. Don't run it.
   - Type "open safari and go to apple.com". The top row is "Ask: “…”". Press Return: a plan appears.
   - Clear the field. "Recently run" lists New Tab.
   - At iPhone width, the list and the field fit with no sideways scroll.
2. **Actions on a page.** Bring Chrome, Safari, Finder or another library app to the front, then open its Deck page. "Actions for Chrome" lists up to 3, each with its steps.
   - Tap "Copy page link": the address is copied on the Mac.
   - Tap Add: it leaves the list and appears as a key on the page. Undo removes it.
   - Close (×) hides the panel for that app.
3. **Ask me.** Add Finder's "New folder, named", then tap its key.
   - The sheet asks "Folder name" and says the answer is typed into Finder. Cancel: nothing happens on the Mac.
   - Tap the key again, type "Invoices", then press Return or Run. A folder named Invoices appears.
   - With WhatsApp's "Message someone", the sheet shows "1 of 2", then "2 of 2", and Back keeps the first answer.
4. **Ranking.** Press an Action key a few times, then switch apps and back. The Action leads its page after pinned keys, and leads the strip (at most 2 Actions; the other chips are shortcuts).
5. **Editor.** Deck › Edit, then tap an Action key. Steps are numbered, each with a glyph and kind, and a question step reads "Your answer is typed at step N."
   - Add step › Ask me. Add step › Type text (it reads "type answer").
   - Drag to reorder, or use the row menu's Move up and Move down. Swipe to delete.
   - Tap ▶ on a Keys step: it runs on the Mac. Tap ▶ on the Type step: it asks for a sample answer, then types it.
   - Clear a question: "Type the question to ask…" shows in red.
6. **Ask drafts.** Type "make a key that copies the page link and opens it in Incognito". The plan comes from the Action library, with a note saying so, and **Save as key** is the first button. Save it: the key is on Chrome's page.
   - Type "make a key that opens Safari and makes a new tab": the plan has Open Safari, then ⌘T in Safari.
7. **Widgets.** A key with questions isn't offered in the widget's key list.

Mac: one change only. `DeckHandler` refuses a question step if one ever arrives, and nothing else changes on the Mac.

## PixelHandUITests changes (test43–test46)

- `test43_PaletteSearchAndRun`, in landscape and portrait. Typing shows `ph.palette` above `ph.ask.field`, and a `ph.palette.row` runs. For a sentence, `ph.palette.ask` is above the other rows and Return plans it (`ph.ask.run` appears). The test then snaps Recently run.
- `test44_ActionSuggestions`, in portrait and landscape. It checks `ph.actions.suggestions` and `ph.actions.suggestion`, and that `ph.actions.add` removes the row. If the front app has no library Actions, it only takes a snapshot.
- `test45_AskMeSheet`. "ask me which word, type it" plans an Ask me step. Run shows `ph.askme.sheet`, Cancel (`ph.askme.cancel`) closes it, and a second Run with `ph.askme.field` plus `ph.askme.run` types the answer.
- `test46_AskDraftsActionAndEditor`. A "make a key that …" draft shows `ph.ask.saveAsKey` before `ph.ask.run`. After saving, the key's inspector shows `ph.action.step` and `ph.action.addStep`.
- New IDs: `ph.palette`, `ph.palette.row`, `ph.palette.ask`, `ph.askme.sheet`, `ph.askme.field`, `ph.askme.run`, `ph.askme.back`, `ph.askme.cancel`, `ph.actions.suggestions`, `ph.actions.suggestion`, `ph.actions.add`, `ph.actions.showAll`, `ph.action.step`, `ph.action.addStep`, `ph.action.test`, `ph.action.question`. All existing IDs are unchanged.

## Compile risks (most likely first)

1. `Actions/AskMeSheet.swift` `AskMePresenter`:
   - `withCheckedContinuation` inside `@MainActor` methods creates a `UIHostingController` and a `UIAlertController` in the body closure. This relies on Swift 6's `#isolation` inheritance. If the compiler calls the closure nonisolated, wrap the body in `MainActor.assumeIsolated`.
   - The `@MainActor` nested `Once<T>` and `DismissWatcher: NSObject, UIAdaptivePresentationControllerDelegate`.
   - `var host` is captured before it is assigned.
   - `UIWindowScene.keyWindow` needs iOS 15.
2. `Actions/ActionStepsEditor.swift`:
   - `ForEach(Array(steps.enumerated()), id: \.offset)` with `.onMove` / `.onDelete` and `.contextMenu` plus `.accessibilityActions` on each row.
   - A `Menu` button whose label has two `Text`s (title and help).
   - The `EnvironmentKey` holding `TrackpadSender?` (an actor, so Sendable).
   - An `if case let … , steps[..<index].contains(where:)` inside the `NavigationLink`'s `Form`.
3. `Surfaces/AskSheet.swift`:
   - `if case let .item(item)? = PaletteSearch.top(paletteResults)`.
   - The new `plan()` function: the arrow button, the Try and Recent chips, and the "Ask" row call it, while `onSubmit` calls `submit()`, which runs the palette's top row first.
   - `@ObservedObject` `PaletteModel.shared` and `DeckStore.shared`.
4. `Shell/ContextStrip.swift`: new `StripItem.action(PixelHandCore.DeckKey)` case. `var actions: [PixelHandCore.DeckKey] = []` sits between `bindings` and `foldedApps` in the memberwise order, and `PixelHandShell` passes `actions:` right after `bindings:`. Inside `static func send`, `await ActionRunner.run(…)` is called from a `@MainActor` static function.
5. `Deck/DeckKeyButton.swift`: `await DeliveryTracker.run($tracker) { delivery }` inside a `Task { @MainActor in }` that also calls the private `recordPress()`.
6. `Actions/PaletteResultsList.swift`: `ForEach(Array(results.enumerated()), id: \.element.id)`, and a `background(_:in:)` that is either `Color.clear` or `accentTint`.
7. `Deck/ActionLibrarySheet.swift`: `presetRow` now starts with a `let` and then `return row(…)`.

## Out-of-lane edits

- **smart-shortcuts files:**
  - `Core/.../Deck/DeckEssentials.swift`: the ranking boost for used Actions, `ShortcutShelfLayout.stripActions` (a new property with a default, so the memberwise init still works), and `stripActions(for:)`.
  - `DeckHandiOS/ShortcutStore.swift`: added `usageWeights(for:)` and `stripActions(for:appName:limit:)`.
  - `Shell/ContextStrip.swift`: the `actions` parameter and the `.action` chip.
  - `Surfaces/DeckSurface.swift`: `ActionSuggestionsPanel` before `DeckSuggestionsPanel`, and `.environment(\.actionSender, sender)` on the key inspector.
  - `Deck/DeckKeyButton.swift`: the Ask me path, and Action presses now count.
- **shell-edges file:** `Shell/PixelHandShell.swift`, one line (`actions:` on `ContextStrip`).
- **Deck editor files:**
  - `Deck/KeyInspectorSheet.swift`: the private `SequenceEditor` is replaced by `ActionStepsEditor`.
  - `Deck/ActionLibrarySheet.swift`: a recipe preset adds the recipe's own key.
- **Ask:** `Surfaces/AskSheet.swift` (the palette and runs with questions). Core `Assist/AskFlow.swift` (`isDraft`), `Assist/AskPlan+Deck.swift` (`singleApp` skips questions), `Assist/AskPlanDraft.swift` (`stepIndex` for the new issues).
- **Core, small:**
  - `Deck/ActionValidation.swift`: issues `badPrompt`, `askOnDeviceOnly`, `tooManyQuestions`.
  - `Deck/TypedTextSummary.swift`: `KeyRunConfirmation.typingApp` stops at a question.
  - `Intents/WidgetDeckSnapshot.swift`: keys with questions aren't listed.
  - `Core/Tests/.../DeckUITests.swift`: the library-sections expectation.
  - `Core/PROTOCOL.md`: the note; the version is unchanged.
- **Other:** iOS `Intents/IntentBridge.swift` refuses keys with questions. Mac `Handlers/DeckHandler.swift` gains the `.ask` case.
- **Not touched:** the `deck-now` lane's files (the Now page). The Loom package (`Sources/`, `Tests/`).

Lane: READY TO MERGE
