# Lane: build 33 fixes (lane name: build33-fixes)

Branch: `claude/pixelhand-lane-build33-fixes`. Handoff: `DeckHand/Integration/LANE-build33-fixes.md`. UI test numbers: test50–test52 for new walks.

## Scope

Read "Simulator walks (build 32)" and "Mac build results (build 33)" in `DeckHand/Integration/STATUS.md`, plus `LANE-owner31-typepanel.md`, `LANE-polish33.md` and `LANE-actions-palette.md`.

1. **P2 regression: the iPhone's docked Live panel has no Accept (Tab).** `test22` fails on iPhone 17 Pro in portrait and landscape ("Live has no Accept (Tab) action"); builds 30 and 31 passed. The owner31-typepanel action layout seems to have dropped Accept from the iPhone's docked Live panel. Restore it (and check every panel width class keeps Accept in Live), with a Core layout test that fails without the fix. Keep its ID as `test22` expects.
2. **P3: a second device should say the Mac is in use.** While another device holds the Mac's one connection, a second device sits at "Connecting to …" with no explanation. Show "<Mac> is in use by <device>" (or "by another device" when unknown) with Try again, using what the Mac already reports if possible; if it needs a protocol change, keep it additive and follow the protocol rules.
3. **Walk fix: `test32` reads the window frame as (0, 0, 0, 0)** on "card centred" (the same measuring bug `test23` had); measure against the app window the way `test23` was fixed.
4. **Scroll up / Scroll down Deck keys** (`DECISIONS.md` 2026-11-30): wire them to polish33's `DeckScrollRepeater` (a third of a screen per press, repeating while held, always in the labelled direction). The actions-palette lane noted this needs either a new `Action` case (protocol change) or a device-only key kind with touch-down/lift handling in `DeckKeyButton`; prefer the device-only route that sends existing scroll messages, so the protocol stays 17. Core tests for the plan.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 17).
- No other lane runs in parallel; the Mac build loop is still walking build 33, so check `STATUS.md` for new findings before you hand off and fix any P1/P2 it adds in your area.

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 33 built: the deck rethink is merged; protocol 17). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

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
