# Lane: Build 36 walk bugs: live sync and the Type panel (lane name: b37-livesync)

Branch: `claude/pixelhand-lane-b37-livesync`. Handoff: `DeckHand/Integration/LANE-b37-livesync.md`. UI test numbers: test66–test68.

## Scope

Read "Simulator walks (build 36), rerun with the Mac unlocked" in `DeckHand/Integration/STATUS.md` in full, plus `LANE-b34-typepanel.md`, `LANE-live-sync.md`, `LANE-live-sync-web.md`, `LANE-perf.md` and `LANE-b34-deck.md`.

1. **P2 regression: Mac → iPad sync (`test28`).** Text added to the TextEdit document on the Mac never shows in the Live field (it keeps the old text). Build 33 passed. Suspects: the perf lane's changes to live sync (debounce and throttle, the AX observer, main-thread hops, the capped text window; `LANE-perf.md`), live-sync-web's `FocusTextObserver+Web`, or b34-typepanel's selection-echo change. Find the cause by reading the diffs since build 33 (`git log 12c69d3..HEAD -- DeckHand/DeckHandMac/Focus* DeckHand/DeckHandiOS/Keyboard DeckHand/Core/Sources/PixelHandCore/Input`), fix it, and add a Core test that fails without the fix (reconciler and observer plan).
2. **Bug B (P2) is still open.** In `test30`, a tap at the Live field's start puts the caret at the start of line 2 when the first line wraps ("Pixel Hand QA " wraps in the field). b34-typepanel removed `scrollRangeToVisible`, but the tap still maps to the wrong line. Check `textContainerInset`/`contentInset`, the placeholder's top constraint, the caret-mark overlay intercepting the tap, and the first-line layout at the field's width. A tap at the visible start must be offset 0. Keep `test30`'s exact-content check, and add a test for the wrapped-first-line case (Core maths, and a walk if needed).
3. **`test29`, iPad "No text field":** find whether the walk opens Live before looking, or the field's ID changed; fix the app or the walk.
4. **`test22`, iPhone:** the corner drag didn't make the panel taller (208 → 208 pt), and the target chip and Close weren't hittable with the loupe open. Make the iPhone panel resizable as on iPad (or document why not), and keep chips hittable with the loupe open.

Owned files: `DeckHandiOS/Keyboard/**`, `DeckHandMac/Focus*`, `DeckHandMac/FocusTextSync*`, Core `Input/**` (TextSync*, TypePanel*); in the UI tests `test22`, `test28`–`test30` and your range.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 19).
- Two lanes run in parallel: `b37-livesync` and `b37-shell`. Keep to your files; the UI test file is shared, so keep edits to the tests named here and your number range.
- In your handoff, list **the walks the Mac should run** for your fixes (from build 37 on, Mac builds run targeted walks).

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 36 built and walked; protocol 19). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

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
