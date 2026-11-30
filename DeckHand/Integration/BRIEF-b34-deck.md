# Lane: Build 33 walk bugs: Deck, shell and Actions (lane name: b34-deck)

Branch: `claude/pixelhand-lane-b34-deck`. Handoff: `DeckHand/Integration/LANE-b34-deck.md`. UI test numbers: test56–test59.

## Scope

Read "Simulator walks (build 33)" and "Mac walks (build 33)" in `DeckHand/Integration/STATUS.md` in full, and `LANE-build33-fixes.md`.

**App bugs**
1. **C (P2?): iPad Action editor** (`test46` on iPad): a saved Action key's inspector shows no steps and no Add step (passes on iPhone). Fix the iPad inspector path.
2. **D (P3?): iPad ⌘K palette** (`test43` on iPad): Return in the palette's Ask field doesn't plan the sentence (passes on iPhone).
3. **Mac pill and left handle (iPad, `test40` and `test41`):** tapping the pill opens a "My Macs" sheet instead of the Macs sidebar (`DECISIONS.md` 2026-11-30, layout A + C: the pill opens the left sidebar). The left handle's assertion fails too. Make both open the sidebar.
4. **Settings › Deck (`test49`):** "Learn from what I use" (iPhone) and "Clear what Pixel Hand learned" (both) aren't found. Make sure the rows exist on both and the walk scrolls to them.
5. **The strip's "More…" (`test37`):** `ph.chip.more` isn't hittable on either device; on iPhone, search didn't filter in landscape.
6. **iPhone column swipe (`test40`):** swiping the Deck | Ask row toward the edge doesn't collapse the column.
7. **iPhone tab bar hit area:** `test38`, `test39`, `test44`, `test47`, `test48`, `test05` and `test16` (landscape Screen tab) report tabs "not hittable" though a hand tap works. Look for an invisible overlay over the tab bar (the edge handles, the toast layer, the column chrome) and fix it in the app.

**Walk fixes**
8. iPad: `test05`, `test38`, `test39` and `test44` look for `ph.tab.deck`; use deck-now's tab IDs (`ph.deck.tab.now` / `ph.deck.tab.pages`) through one helper.
9. `test35`: the Diagnostics session row shows "Session 5d1e720a", but the assertion fails. Match what the row really exposes.
10. `test20`: reset the remembered panel width first.

Owned files: `DeckHandiOS/Shell/**`, `Deck/**`, `Surfaces/DeckSurface.swift`, `Actions/**`, `Assist/**`, `Settings/SettingsDeckSection*`, the chip strip; in the UI tests the tests named here, their helpers, and your range.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 17).
- Two lanes run in parallel: `b34-typepanel` and `b34-deck`. Keep to your files; the UI test file is shared, so keep edits to the tests named here and your number range.

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 33 built and walked, build33-fixes merged; protocol 17). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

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
