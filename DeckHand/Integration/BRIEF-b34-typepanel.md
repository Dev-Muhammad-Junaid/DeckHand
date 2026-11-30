# Lane: Build 33 walk bugs: Type panel (lane name: b34-typepanel)

Branch: `claude/pixelhand-lane-b34-typepanel`. Handoff: `DeckHand/Integration/LANE-b34-typepanel.md`. UI test numbers: test53–test55.

## Scope

Read "Simulator walks (build 33)" and "Mac walks (build 33)" in `DeckHand/Integration/STATUS.md` in full, and `LANE-build33-fixes.md`.

1. **Bug B (P2): a tap at the start of the Live field lands on the field's second line.** `test30` on iPad and iPhone: tapping the field's start, typing "pixel hand", tapping the start again and typing "X" put both edits at the start of the second line ("…scratch: pixel Xhandtyping…"). The sync is correct; the caret is wrong. The first line seems scrolled out of view (like build 31 bug 2, "first line clipped"), probably only with a short document that wraps. Make the synced field show its text from the top (no hidden first line), and make a tap at the visible start put the caret at offset 0. Add Core tests for any scroll/inset maths, and keep `test30`'s exact-content check.
2. **Bug E: Accept ⇥ display (iPad, `test29`).** The Tab reaches the Mac but the field doesn't show the Mac's text afterwards within the wait. Find out whether the field misses the `textState` after a raw key (the reconciler's after-keys path) or the walk's wait is too short. Fix the app if it's the app.
3. **Gap from build33-fixes:** with no header (iPhone landscape with the keyboard up) there is no Live │ Compose switch, so someone left in Compose can't reach Accept. Add a compact mode toggle in the field row for that layout (Core layout + test).

Owned files: `DeckHandiOS/Keyboard/**`, Core `Input/**` (TypePanel*, TextSync*), and in the UI tests `test29`, `test30` and your range.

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
