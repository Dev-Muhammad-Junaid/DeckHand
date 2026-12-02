# Lane: Build 36 walk bugs: shell, Deck and walks (lane name: b37-shell)

Branch: `claude/pixelhand-lane-b37-shell`. Handoff: `DeckHand/Integration/LANE-b37-shell.md`. UI test numbers: test69–test72.

## Scope

Read "Simulator walks (build 36), rerun with the Mac unlocked" in `DeckHand/Integration/STATUS.md` in full, plus `LANE-b34-typepanel.md`, `LANE-live-sync.md`, `LANE-live-sync-web.md`, `LANE-perf.md` and `LANE-b34-deck.md`.

1. **iPhone tab bar "not hittable" for XCTest even with the Mac unlocked** (`test57`, `test47`, `test16`). Real taps work, so something transparent sits over the bar in the accessibility hit test. That would also break Full Keyboard Access and Voice Control. Find it (the Type panel host, the toast layer, the edge-swipe recognisers, the column chrome, the PiP/Duo layers) and fix it in the app. Prove it with `test57`.
2. **iPad landscape: the left handle and the Mac pill didn't open the Macs sidebar** (`test40`, `test41`). b34-deck's fix didn't take on the device. Reproduce from the screenshot state, fix, and check by hand in your reasoning. Also: in `test59`, My Macs was open over the pill; tapping the pill should open the sidebar, not the old My Macs sheet.
3. **`test19`: no Run after planning (iPad).**
4. **`test46`: "Add step is there" (iPad):** the assertion's expectation versus build 34's C fix (Add step shown first). Make the walk and the app agree.
5. **`test37` iPhone landscape: "No More chip"**, and **`test58`:** More is reported past the strip's end. Check whether the walk reads a scrolled copy or More really is off-screen. Fix whichever is wrong.
6. **Walk fixes:**
   - Settings walks (`test09`, `test12`, `test35`, `test49`): scope `app.buttons["Settings"]` to the menu (a hidden ⌘-command "Settings" with an {inf, inf} frame matches first).
   - `test04` iPad: Disconnect's activation point is invalid; tap through the menu correctly.

Owned files: `DeckHandiOS/Shell/**`, `Surfaces/**`, `Deck/**`, `Assist/**`, `Actions/**`, the chip strip; in the UI tests the tests named here, their helpers, and your range.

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
