# Lane: Smart shortcuts: shelves, ranking, labels, filtered import, cleanup (lane name: smart-shortcuts)

Branch: `claude/pixelhand-lane-smart-shortcuts`. Handoff: `DeckHand/Integration/LANE-smart-shortcuts.md`. UI test numbers: test37–test39.

## Scope

Implement `08-Deck-Rethink.md` §1–§5 in full:
1. **Core `ShortcutShelves`** (new, `Core/Sources/PixelHandCore/Deck/`): classify each binding as Mac, Essential or More; the Mac set (Lock Screen, Log Out [any user], Force Quit, Force Quit <app>, Settings…/Preferences…, Spotlight, Mission Control, Show Desktop); generic detection (title + chord shared by 3+ apps); reuse and extend `DeckSuggestionRanker` signals rather than duplicating them.
2. **Usage-ranked essentials**: local press counts per app per key with a 14-day half-life (record when a chip or deck key runs), pinned keys first, at most 6 for the strip and 12 for the app's first Deck page. Counts never leave the device and never appear in logs or diagnostics.
3. **Labels**: `ShortcutLabel` in Core: strip the menu path and app name, disambiguate collisions with a menu caption, choose a category glyph. Apply in the chip strip and Deck keys (and the Shortcuts sheet rows).
4. **Filtered import**: `importBindings`/`importChips` run the classifier: Mac keys go to the Mac group (deduplicated across apps), the rest land ranked; the import banner says how many were added to the app and how many to More.
5. **One-time cleanup migration** of existing documents (`DeckMigration`, versioned): as §5. Never delete; never move user-pinned or hand-made keys. Tests with a document shaped like the owner's (WhatsApp, Claude, Chrome pages full of Apple › keys).
6. **Mac group**: one Deck page "Mac" (last page) plus the header ⋯ menu entries; the strip never shows Mac keys.
7. **Strip**: at most 6 chips + "More…" (opens the Shortcuts sheet grouped by menu, with search). Landscape top and portrait bottom both.
8. Keep `ph.chip.*`, `ph.deck.*` IDs; add `ph.chip.more`, `ph.deck.macPage`.

Owned files: Core `Deck/**` (except `Action.swift`), `Assist/DeckSuggestionRanker.swift`, `Models/AppShortcutBinding.swift`, `Models/CuratedShortcuts.swift`; iOS `ShortcutStore.swift`, `AppShortcutsSheet.swift`, the chip strip views, `Deck/**` key rendering. `ControlSessionModel.swift` only at the `appMenuShortcutsResponse` case.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 17).
- Lanes running in parallel: `polish33`, `smart-shortcuts`, `shell-edges`. Keep to your files.

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 32 queued: the build 31 owner lanes are merged; protocol 17). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

Read first:
- `DeckHand/Integration/OWNER-REVIEW-visual-qa-build18.md`: the owner's review, including the **rule for glyphs, dots and loaders**, which applies to everything you touch.
- `DeckHand/Integration/VISUAL-QA-build18.md`: the findings.
- `DeckHand/Product/Design/08-Deck-Rethink.md` and its mockups `DeckHand/Product/Design/rd-deck-rethink/index.html`: the approved plan this lane implements.
- `DeckHand/Product/Design/`: the design system.
- `DeckHand/Integration/DECISIONS.md` and `LANES.md`.

How to work:
- Put pure logic (layout plans, state machines, copy) in Core, `DeckHand/Core`, with Swift Testing tests.
- Run `swift test --package-path DeckHand/Core` and `DeckHand/Scripts/linux-typecheck/run.sh` on Linux. Swift 6.2 is at `/opt/swift-dl/swift-6.2-RELEASE-ubuntu24.04/usr/bin`; if it is missing, install the swift.org 6.2 Ubuntu 24.04 tarball there.
- The app files (SwiftUI, AppKit, UIKit) are first compiled on the Mac build, so keep the APIs conservative and list your compile risks.
- iOS uses public APIs only. Mac private APIs go through dlsym.
- Never copy code from other projects; re-implement.
- Don't touch the Loom package (`Sources/`, `Tests/`).
- Don't bump the protocol unless you must. If you do, bump `PixelHandProtocol.version`, re-record with `PH_RECORD_FIXTURES=1 swift test --package-path DeckHand/Core --filter ProtocolContractTests`, and update `expectedCaseCount` and the `PROTOCOL.md` history.
- Keep to your owned files. If you must edit another lane's file, keep the edit minimal and announce it in the handoff.
- Commit trailers:
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`

## Handoff

Write `DeckHand/Integration/LANE-<name>.md` with:
- a per-ID table (ID | Status Fixed/Partly/Won't fix | Note | Files);
- the Linux test results;
- re-check steps on the iPad Pro 11" simulator: portrait, landscape, and a Stage Manager window dragged down to iPhone width; and for Mac items, on the Mac;
- the `PixelHandUITests` changes, if any (keep the existing `ph.<area>.<name>` IDs working, and add IDs for new controls);
- compile risks, most likely first;
- out-of-lane edits.

The file's last line must be exactly `Lane: READY TO MERGE`. Push it.
