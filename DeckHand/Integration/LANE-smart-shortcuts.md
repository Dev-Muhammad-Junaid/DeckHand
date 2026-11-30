# Lane: smart-shortcuts

Branch `claude/pixelhand-lane-smart-shortcuts`, from `claude/pixelhand-integration` (build 32 queued, protocol 17).
Implements `Product/Design/08-Deck-Rethink.md` §1–§5: shortcut shelves, usage ranking, labels, filtered import, the one-time cleanup, the Mac group and the 6-chip strip.

Protocol unchanged (17). Deck schema unchanged (2): the new `DeckDocument.shortcutCleanupVersion` is optional, so documents from older builds decode as before, older builds ignore it, and an unchanged deck still encodes to the same bytes. The Mac page is a `.custom` page with the ID `mac`, so older builds read it as an ordinary page.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1 Core `ShortcutShelves` | Fixed | Classifies Mac / Essential / More. The Mac set: Lock Screen, Log Out [any user], Force Quit, Force Quit <app>, Settings/Preferences, Spotlight, Mission Control, Show Desktop, plus anything from the Apple menu. Each command has one canonical key (`mac.<command>`). Generic means a title (with the app's name stripped) and chord shared by 3+ apps. Reuses `DeckSuggestionRanker.excluded`, `isExcluded`, `genericEditing`, `chordFingerprint` and `normalizedTitle`. | `Core/.../Deck/ShortcutShelves.swift` |
| 2 Usage-ranked essentials | Fixed | `ShortcutUsage` keeps local press counts per app per key, halving every 14 days (pruned, capped, hostile data reads as empty). `DeckSuggestionRanker.essentialScore` extends `score`: usage (`4·log2(1+n)`, the biggest weight), well-known commands, the menu prior (File neutralised), chord weight, −generic, −excluded, +hand-made, +curated. `DeckDocument.shortcutShelves` puts pinned keys first and gives at most 6 chips and at most 12 page keys; a pinned or hand-made key is never hidden. A chip or Deck key press is recorded. The counts live in `UserDefaults.standard` (`shortcutUsage.v1`), never in the deck document, never synced, never logged: `description` and the mirror show only sizes, and this is tested. | `Core/.../Deck/ShortcutUsage.swift`, `DeckEssentials.swift`, `Assist/DeckSuggestionRanker.swift`; iOS `ShortcutStore.swift` (`ShortcutUsageStore`), `Shell/ContextStrip.swift`, `Deck/DeckKeyButton.swift`, `QuickActionsBar.swift` |
| 3 Labels | Fixed | `ShortcutLabel` strips the menu path and the app's name ("WhatsApp › Quit WhatsApp" → "Quit") and is never empty. It adds the menu as a caption only when two keys on a page read the same; on Deck keys the caption goes on the line under the name, before the chord ("File · ⌘N"). Category glyphs: tab, window, find, send, run, navigate, view, share, edit, new, close, settings, lock, other. `DeckGlyphs.resolveForDisplay` swaps the keyboard placeholder for the category glyph, and `resolve` is unchanged. Applied to strip chips, Deck keys and Shortcuts sheet rows (pixel glyph instead of the SF Symbol). Hand-made key names are left as the user typed them. | `Core/.../Deck/ShortcutLabel.swift`; iOS `ContextStrip.swift`, `DeckKeyButton.swift`, `AppShortcutsSheet.swift` |
| 4 Filtered import | Fixed | `DeckDocument.importShortcuts` returns `ShortcutImportResult` (toApp, toMore, toMac). Mac keys go to the Mac page, deduplicated across apps by canonical ID or chord. The rest are stored with short labels and their menu as category, then ranked. `importChips` and `ShortcutStore.importBindings` go through it. The banner (`ShortcutImportCopy`) reads "Added 12 to WhatsApp, 5 to More." and adds ", N to Mac" when the Mac page gained keys. | `DeckEssentials.swift`, `DeckDocument+Chips.swift`; iOS `ShortcutStore.swift`, `AppShortcutsSheet.swift`, `ControlSessionModel.swift` (`appMenuShortcutsResponse` case only) |
| 5 Cleanup migration | Fixed | `DeckMigration.cleanUpShortcuts` is versioned (`shortcutCleanupVersion = 1`, stored on the document). It moves app pages' imported Mac keys to the Mac page (deduplicated), shortens imported labels, and leaves keys below the top 12 in More (still stored, hidden by the shelves). It never deletes, never moves or relabels pinned or hand-made keys, and when the deck is full it leaves Mac keys where they are. `DeckStore` runs it once at load and logs counts only. Tests use an owner-shaped deck (WhatsApp, Claude and Chrome pages full of Apple › keys). `DeckLoadPlan` is unchanged, so its contract tests still hold. | `Core/.../Deck/DeckMigration+ShortcutCleanup.swift`, `DeckDocument.swift`, `DeckValidation.swift` (repair keeps the version); iOS `Deck/DeckStore.swift` |
| 6 Mac group | Fixed | The Mac page (title "Mac", ID `mac`) is always last in `orderedPages`, seeded with the Mac set; Lock Screen, Log Out and Force Quit Front App ask before running. In the header, the run-mode ⋯ (`ph.deck.macMenu`, shown when the header has room for it) and the edit-mode ⋯ (`ph.deck.pageMenu`) both have a "Mac" section that runs a Mac key (with a confirmation where the key asks first) and a "Mac page" entry (`ph.deck.macPage`). The strip never shows a Mac key, even a hand-made one. | `DeckDocument.swift`, `DeckPresentation.swift`, `DeckEssentials.swift`; iOS `Surfaces/DeckSurface.swift` |
| 7 Strip | Fixed | At most 6 ranked chips (3 while text-editing chips show), each with a category glyph and a short title, then "More" (`ph.chip.more`), which opens the Shortcuts sheet: grouped by menu as before, now with search (title, menu or chord). The same `ContextStrip` serves landscape top and portrait bottom. App pages on the Deck show their ≤ 12 essentials plus a "More (N)" key (`ph.deck.more`) that opens the same sheet. The Context page shows the front app's essentials. Edit mode still shows every stored key. | iOS `Shell/ContextStrip.swift`, `DesignSystem/ContextChip.swift`, `AppShortcutsSheet.swift`, `Surfaces/DeckSurface.swift`, `Shell/PixelHandShell.swift` (one line) |
| 8 IDs | Fixed | Kept `ph.strip`, `ph.strip.chip`, `ph.strip.actions` and every `ph.deck.*`. No `ph.chip.*` IDs existed before this lane. Added `ph.chip.more`, `ph.deck.macPage`, `ph.deck.macMenu`, `ph.deck.more` and `ph.apps.shortcuts` (the Shortcuts sheet). `ContextChip` takes an `identifier` (default `ph.strip.chip`). | as above |

Departure from the plan's wording: the owner's rule for glyphs, dots and loaders says buttons carry no trailing "…". The chip and key read "More" (not "More…"), and the Mac keys read "Force Quit" and "Settings". Easy to change back if the coordinator prefers the plan's text.

Ranking choice: a press is recorded at once, but the strip doesn't re-rank in the same moment, so a chip never moves under the finger that just pressed it. The order updates the next time the strip draws, for example on an app switch.

## Linux results

- `swift test --package-path DeckHand/Core`: **1576 tests in 289 suites passed** (29 of them new, in `SmartShortcutsTests.swift`: labels, shelves, usage, ranking, filtered import, cleanup).
- `DeckHand/Scripts/linux-typecheck/run.sh`: **passes** (covers `ShortcutStore.swift` and `DeckStore.swift`).
- `swiftc -parse` passes on every edited SwiftUI file and on `PixelHandUITests.swift`. Braces balance (428 / 428).

## Re-check steps

On the iPad Pro 11" simulator, connected to a Mac with WhatsApp, Claude or Chrome imported before this build:

1. **First launch of this build (cleanup)**: open Deck. The last page dot is "Mac" and holds Lock Screen, Log Out, Force Quit, Force Quit Front App, Settings, Spotlight, Mission Control and Show Desktop. No app page shows an "Apple ›" key or a menu path in a name. Each app page shows at most 12 keys plus "More (N)".
2. **Portrait**: the bottom strip shows at most 6 chips for the front app, each with a glyph that differs by kind (not all keyboards), then "More". It never shows Quit, Hide, Copy, Paste, Lock Screen or Log Out. Tap "More": the Shortcuts sheet opens grouped by menu, with a search field. Type a word to filter, or nonsense to see "No shortcuts match".
3. **Landscape**: the same checks on the top strip. In the Deck column, the header ⋯ (Mac keys) lists the Mac keys. Lock Screen asks before running. "Mac page" jumps to the last page.
4. **Stage Manager window dragged to iPhone width**: the strip still caps at 6 (3 with a text field focused). The Deck header goes to two rows and keeps the Mac ⋯ in the second row. "More" scrolls into view at the strip's end.
5. **Import**: in an app's Shortcuts sheet, choose ⋯ › Import from <app>. The banner reads "Added N to <App>, M to More." (plus ", K to Mac" the first time a Mac key is new). A second import says "Already up to date".
6. **Ranking**: press one chip from the end of the list a few times, then switch apps and back. It moves to the front of the strip and the Deck page. Pin a key (Deck › key › Pin to first row): it stays first.
7. **Hand-made keys**: make a key on an app page and run the cleanup again on a fresh install. The key stays on the page with its own name.

Mac: no Mac files changed. The Mac's menu reader output is unchanged; only the iPad's handling of it is.

## PixelHandUITests changes

Added `test37_StripEssentialsAndMore`, `test38_DeckMacGroup` and `test39_DeckAppPageMore` (the lane's range). Existing IDs are unchanged.
- test37: portrait and landscape. At most 6 app chips, none of them a Mac, Quit or Hide key; `ph.chip.more` opens `ph.apps.shortcuts`; the search field filters.
- test38: `ph.deck.macMenu` (or the edit-mode `ph.deck.pageMenu`) lists Lock Screen and opens `ph.deck.macPage`; the Mac page has Lock Screen and is the last page dot.
- test39: portrait and landscape. `ph.deck.more` opens the Shortcuts sheet; skipped when the front app has 12 or fewer shortcuts.

## Compile risks (most likely first)

1. `DeckSurface.swift`: `.accessibilityIdentifier("ph.deck.more")` is applied outside the design system's `DeckKey`, which sets `ph.deck.key` itself. If the inner ID wins, test39 won't find `ph.deck.more`; it compiles either way. Fix: give `DeckKey` an `identifier` parameter, as `ContextChip` now has.
2. `DeckSurface.swift`: the new `macMenu` and `macSection` use `Menu`, `Section("Mac")`, `ForEach(macKeys)` over `PixelHandCore.DeckKey`, and `.menuOrder(.fixed)`. The surface also has a second `.confirmationDialog` driven by a `Binding(get:set:)` on `macConfirm`.
3. `DeckSurface.swift`: `shelvedKeys(on:editing:)` assigns `let bundleID: String` across switch branches, and `ShelvedKeys` and `MoreShortcuts` are private structs at the end of the file.
4. `AppShortcutsSheet.swift`: `.searchable(text:placement: .navigationBarDrawer(displayMode: .always), prompt:)` on the `NavigationStack` content; `PHGlyph(glyph:pitch:)` replaces the SF Symbol in `ShortcutCard`.
5. `ContextStrip.swift`: `StripChip.send` now uses explicit `return` in every branch (one branch has two statements). `ContextChip(..., identifier:)` is a new memberwise argument, after `accessibilityTitle` and before the trailing `action`.
6. `DeckKeyButton.swift`: the new `caption` property comes after `onRemove` in the memberwise initializer, and `DeckSurface` passes it last. `DeckKeyFace.init` gained `caption:` with a default, so the other callers are unchanged.

## Out-of-lane edits

- `DeckHandiOS/Shell/PixelHandShell.swift`: one line. The strip's `bindings:` now comes from `shortcuts.stripBindings(for:appName:)` instead of `shortcuts.bindings(for:)`.
- `DeckHandiOS/Surfaces/DeckSurface.swift`: the Deck page and key rendering (shelves, the More key, the Mac menus). The brief's "Deck/** key rendering" and §6 need it, but the file sits outside `Deck/`.
- `DeckHandiOS/DesignSystem/ContextChip.swift`: added the `identifier` parameter (default unchanged), for `ph.chip.more`.
- `DeckHandiOS/QuickActionsBar.swift` (legacy bar): uses the ranked strip and records presses, so it follows the same rules.
- `Core/.../Deck/DeckPresentation.swift`: `orderedPages` puts the Mac page last.

Lane: READY TO MERGE
