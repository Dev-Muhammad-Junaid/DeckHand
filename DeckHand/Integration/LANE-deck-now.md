# Lane: deck-now (the Now page, the adaptive first Deck tab)

Branch `claude/pixelhand-lane-deck-now`. It starts from `claude/pixelhand-integration` (`751e488`) with the three wave 1 lanes merged in the brief's order: `smart-shortcuts`, `shell-edges`, `polish33`. The expected `ContextChip.swift` conflict is resolved to keep both sides: `.accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))`, then `.accessibilityIdentifier(identifier)`. After the merges, Core had 1605 passing tests and the type check passed.

This lane implements `Product/Design/08-Deck-Rethink.md` §7 on top of smart-shortcuts' ranking and usage counts. The protocol is unchanged (17). The deck schema is unchanged (2): nothing new goes into the deck document.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1 Tabs Now · Pages · Ask | Fixed | The column switch has three segments (`DeckColumnTab`). Now and Pages both use the column's `.deck` mode, and a new `@SceneStorage("pixelhand.deck.tab")` (`DeckTab`) picks between them. Pages is today's `DeckSurface`, unchanged. IDs: `ph.deck.tab.now`, `ph.deck.tab.pages`, and Ask keeps `ph.column.ask`. The segments' capsule keeps the old `ph.column.deck` ID as a container, so the existing tests that tap it land on Pages (the middle segment), and the ones that swipe it still collapse the column. Selection shows by colour and fill only. Switching tabs swaps the content at once, with no motion. | Core `Deck/NowPageTabs.swift`; iOS `Shell/RightColumnChrome.swift`, `Shell/PixelHandShell.swift`, `Deck/NowDeckTabs.swift` |
| 2 Now, top row | Fixed | "For <App>": the front app's essentials from `DeckDocument.shortcutShelves(for:usage:)`, the strip's ranking with the same `ShortcutUsageStore` weights. Mac keys are never on this row. Short titles. **Actions first:** `actions-palette` hasn't merged, so sequence keys (`Action.sequence`) on the app's page are the Actions. They come first, with a "3 steps" line. Once the Action library stores its Actions as sequence keys on the app's page, they show up here with no change. With no front app: "Open an app on your Mac to see its keys here". | Core `Deck/NowPagePlan.swift`; iOS `Deck/NowPageView.swift` |
| 3 Now, second row | Fixed | "Your usual next step". (a) The app usually opened after the front one: `HabitLog.recordSwitch` on every front-app change, with a 14-day half-life. It needs a weight of 2 or more. It's a launch key with the app's icon. Its line reads "After Chrome", and VoiceOver reads "You open Slack after Chrome". (b) Keys often used at this hour: 24 hour buckets with half weight for the neighbouring hours, a 14-day half-life and a weight of 2 or more. The line reads "Used 9× this week" (presses in the last 7 days), or "Often at this time" when there were fewer than 2 this week. An app's own shortcut or menu command shows only while that app is in front (`NowPagePlan.runs`). (c) 2–3 Mac keys from the Mac page. The most-used come first, then Lock Screen, Mission Control and Spotlight. A key that asks first (Log Out, Force Quit Front App) is never offered unless it's used, and Lock Screen is the one exception. Habits leave room for at least 2 Mac keys. | Core `Deck/HabitLog.swift`, `Deck/NowPagePlan.swift`; iOS `Deck/NowPageView.swift`, `Deck/NowHabitStore.swift` |
| 4 Pin | Fixed | Long-press › Pin (a context menu, plus a VoiceOver action with the same name) pins the key into the slot it's in (`NowPins`: one key per slot, one slot per key). A pinned key keeps that slot whatever the front app or the habits do, and the suggestions fill the slots around it. Long-press › Unpin lets it go. A pin stores a snapshot of the key in this device's defaults (`nowPins.v1`), not in the deck document. A pinned Mac key counts toward the 3. | Core `Deck/NowPagePlan.swift`; iOS `Deck/NowHabitStore.swift`, `Deck/NowPageView.swift` |
| 5 Privacy | Fixed | The habit log and pins are stored in `UserDefaults.standard` (`nowHabits.v1`, `nowPins.v1`). They never go into the deck document, never sync to the Mac and are never logged. `HabitLog`'s `description`, `debugDescription` and mirror show sizes only, and this is tested. Settings › Deck (new section, after Apps) has "Learn from what I use" (on; `ph.settings.deck.learn`) and "Clear what Pixel Hand learned" (`ph.settings.deck.clear`). Clear asks first, then clears the habit log and smart-shortcuts' usage counts. Pins stay. With learning off nothing is recorded (habits and usage), and Now shows only essentials and Mac keys. | iOS `Settings/SettingsDeckSection.swift`, `SettingsView.swift` (one line), `Deck/NowHabitStore.swift`, `ShortcutStore.swift` (see out-of-lane) |
| 6 Pure model in Core | Fixed | `HabitLog`, `NowPagePlan`, `NowSlot`, `NowReason`, `NowKey`, `NowPins`, `DeckTab`, `DeckColumnTab` and `NowPageCopy`, with 29 tests. The view is in iOS `Deck/`. | as above |
| 7 iPhone and portrait | Fixed | Wherever the Deck is a whole surface (the iPhone Deck tab, iPad portrait's Deck tab, Book, Laptop, the deck panel under the pad), a small Now \| Pages switch sits on top (`DeckTabbedSurface`). It shares the column's scene-stored tab, so Now is the default everywhere and the choice carries between orientations. Inside the right column (iPad landscape, iPad portrait's side column, iPhone landscape's rail) the column's own switch picks the tab instead. | iOS `Deck/NowDeckTabs.swift`, `Shell/PixelHandShell.swift` |

Decisions to review:
- **Free plan:** Now is part of Decks (Pro). In the free plan the Now tab shows the Deck's own locked state, the same as Pages. The strip's essentials stay free as before.
- **Reason text:** the key's line is short ("After Chrome") because a key is about 80 pt wide. The full "You open Slack after Chrome" is what VoiceOver reads. The mockup's "you go here after Chrome" is the same idea.
- **Learning off also stops the Deck's usage ranking from counting.** "Learn from what I use" reads as covering both, and Clear resets both.

## Linux results

- `swift test --package-path DeckHand/Core`: **1634 tests in 297 suites passed**. That is the 1605 after the merges plus 29 new, in `NowPageTests.swift`: the suites "Habit log" (8), "Now page plan" (18) and "Deck tabs" (3).
- `DeckHand/Scripts/linux-typecheck/run.sh`: **build complete**. `Deck/NowHabitStore.swift` was added to the default list, because `ShortcutStore.swift` (already in the list) now uses it.
- `swiftc -parse` passes on every new or edited SwiftUI file (`NowPageView`, `NowDeckTabs`, `SettingsDeckSection`, `RightColumnChrome`, `PixelHandShell`, `DeckKeyButton`, `SettingsView`) and on `PixelHandUITests.swift`. Braces balance (480 / 480).

## Re-check steps

On the iPad Pro 11" simulator, connected to a Mac. Switch between Chrome, Slack and another app on the Mac a few times first.

1. **Portrait.** Tap the Deck tab. It opens on **Now**: a Now | Pages switch on top, then "For <front app>" with up to 6 keys, then "Your usual next step". The second row has Lock Screen and Mission Control with a "Mac" line, and never Log Out. Tap **Pages**: the Deck is exactly as before (header, page dots, Mac ⋯, More). Tap **Now** again.
2. **Front app.** Bring another app to the front on the Mac. The top row changes to that app's keys, with no animation. After going Chrome → Slack 2 or more times, with Chrome in front, the second row starts with Slack (its icon and the line "After Chrome"). Tapping it brings Slack to the front.
3. **Hour keys.** Press one Deck key or chip a few times, then come back to Now. It shows on the second row with "Used N× this week" (unless it's already on the top row).
4. **Pin.** Long-press a key on Now › Pin. Its line reads "Pinned". Switch apps on the Mac: it stays in the same spot and the other keys fill around it. Long-press › Unpin.
5. **Landscape.** The column's tabs read **Now · Pages · Ask**, with Now selected. Pages shows the Deck. Ask is Ask. "✦ Ask" still opens the column on Ask. Swiping the tab row toward the right edge still collapses the column.
6. **Stage Manager window dragged down to iPhone width:** the Deck surface has its Now | Pages switch, and Now's keys reflow 3 to a row. Widen it back: the column shows Now · Pages · Ask, on the same tab.
7. **Settings › Deck:** "Learn from what I use" (on) and "Clear what Pixel Hand learned". Turn learning off: Now's second row shows only Mac keys (and pins). Clear asks first. After Clear, the second row loses its learned keys, and pins stay.
8. **AX3+:** Now's keys show as rows, and the column's segments show glyphs only.

There are no Mac changes.

## PixelHandUITests changes

- New: `test47_NowPageDefault`, `test48_NowPinKeepsSlot` and `test49_SettingsDeckLearning` (this lane's range).
  - test47: the Deck opens on Now in portrait (`ph.deck.tab.now` selected, `ph.deck.now`, `ph.now.habitRow`). Pages hides Now. In landscape the column has Now, Pages and `ph.column.ask`, and Now comes back from Ask.
  - test48: long-press the first key of the habits row › Pin. After Pages and back to Now, the same key is first. Then Unpin.
  - test49: Settings › Deck has the switch. It toggles off and on. Clear asks for confirmation.
- New helper `showDeckPages()`. It's called right after the Deck tab in `test05`, `test14`, `test21`, `test36`, `test38` and `test39`, which check the Pages UI (header, edit, page dots, More).
- Kept every existing ID. `ph.column.deck` is now the column switch's container (Now · Pages · Ask), so `test13` and `test40`–`test42` keep working: tapping it selects Pages, and swiping it collapses.
- New IDs: `ph.deck.tab.now`, `ph.deck.tab.pages`, `ph.deck.now`, `ph.now.appRow`, `ph.now.habitRow`, `ph.settings.deck.learn` and `ph.settings.deck.clear`. Now's keys keep the design system's `ph.deck.key`.

## Compile risks (most likely first)

1. `NowPageView`: the `if entitlements.allows(.decks) { GeometryReader { … let plan = makePlan(); ScrollView … } } else { DeckSurface }` body. `row(...)` is a `@ViewBuilder` func with `if let empty, shown.isEmpty` and a `ForEach(shown, id: \.self)` whose content is `if let … { } else { Color.clear }`. `DeckKeyButton(…, isEditing: false, caption:)` skips `onEdit` and `onRemove` (both defaulted, caption last, as in `DeckSurface`).
2. `RightColumnSwitch` gained `@Binding var deckTab: DeckTab` after `mode`. All three call sites in `PixelHandShell` pass `deckTab:` second. `static func glyph(_:) -> GlyphBitmap` returns `PixelGlyphs.wake` for Now.
3. `PixelHandShell.deck(sender:columns:inset:inColumn:)` is now `@ViewBuilder` with `let _ = columns` and an `if inColumn` / `else`.
4. `.recordsNowHabits(frontBundleID: session.activeBundleID)` on the shell: a `ViewModifier` with `onChange(of:) { old, new in }` (the iOS 17 form, used elsewhere).
5. `SettingsDeckSection`: `SettingsToggle(_, glyph:, subtitle:, isOn: $habits.learns)` on an `@ObservedObject` store, and a `.confirmationDialog` on the destructive `Button`. `SettingsView`'s `Group` now has 14 sections (it relies on variadic `ViewBuilder`, as it did with 13).
6. `NowHabitStore` (`@MainActor ObservableObject`) is called from `ShortcutStore.recordPress` and `DeckKeyButton.recordPress`, which are both on the main actor. It's checked on Linux.

Behaviour risks:
- In the landscape column, the strip card sits above Now's top row, so the front app's top chips can show twice. Now's row follows the same ranking. If that reads as noise, hide the strip card while Now shows.
- A key pinned on the top row stays there after an app switch, even though its shortcut is for the app it came from. That's by design (the user pinned it).

## Out-of-lane edits

- `DeckHandiOS/ShortcutStore.swift` (smart-shortcuts): `recordPress` returns early when "Learn from what I use" is off, and also records the press into `NowHabitStore`. That's 3 lines.
- `DeckHandiOS/Deck/DeckKeyButton.swift` (smart-shortcuts): `recordPress`'s `default:` branch now records keys that work anywhere (launch, system, sequence, typing) into `NowHabitStore`. App shortcuts already go through `ShortcutStore`.
- `DeckHandiOS/Shell/RightColumnChrome.swift` (shell-edges): `RightColumnSwitch` has three segments and the new `deckTab` binding (the brief's "the Deck column's tab bar"). `EdgeHandle`, `EdgeSwipeOut`, `CloseColumnAction` and the collapse button are untouched.
- `DeckHandiOS/Shell/PixelHandShell.swift` (shell-edges / polish33): the `deckTab` scene storage and binding, `deckTab:` on the three `RightColumnSwitch` calls, `inColumn: true` on the three column `deck(...)` calls, the `deck(...)` helper, and `.recordsNowHabits` after `onChange(of: runningBundleIDs)`. The transition line and the layout functions are unchanged.
- `DeckHandiOS/SettingsView.swift`: one line, `SettingsDeckSection()` after `SettingsAppsSection()`.
- `Scripts/linux-typecheck/run.sh`: `Deck/NowHabitStore.swift` added to the default list.

Lane: READY TO MERGE
