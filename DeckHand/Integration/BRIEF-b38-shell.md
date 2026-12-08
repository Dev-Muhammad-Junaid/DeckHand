# Lane: Build 37 findings: shell, navigation and Deck (lane name: b38-shell)

Branch: `claude/pixelhand-lane-b38-shell`. Handoff: `DeckHand/Integration/LANE-b38-shell.md`. UI test numbers: test72–test75.

## Scope

Read in full: the sections "Mac build results (build 37)", "Simulator walks (build 37): targeted run", "Performance (build 37), Part B" and "Visual guide (build 37)" in `DeckHand/Integration/STATUS.md`, and `DeckHand/Integration/VISUAL-GUIDE-build37.md` (each finding row names its screenshots and what is wrong; the screenshots are on the Mac, so work from the descriptions). Also read `LANE-b37-shell.md` and `LANE-b37-livesync.md`.

Ownership across the three lanes:
- `b38-shell`: the shell, header, tab bar, sidebar and handles, the chip strip, More, the right column, the Pointer and Screen surface chrome, and the Deck.
- `b38-surfaces`: onboarding, pairing, Ask and the palette, Free plan and paywall, Settings content, the Inbox and Send, the Type panel, and the loupe.
- `b38-sync`: live sync (iOS and Mac), the mirror pipeline, the Mac host, Core sync engines, and Loom *tests* only.
If a fix needs another lane's file, keep the edit minimal and name it in your handoff.

Fix every P1 and P2 in your scope. Fix the P3s in your scope if they are cheap; say which you left and why.

1. **VG-003 (P1), iPhone tab bar:** the glass capsule is drawn over the Pointer, Screen and Deck buttons, washing out their labels. It is very likely why every `ph.tab.*` is "there but not hittable" (`test57`, `test47`, `test16`, and probably `test70` "Ask didn't open"). Fix the layering and the hit testing, and prove it with `test57`.
2. **More:** its search doesn't filter on either device (`test37`, `test58`). On iPhone, More is not hittable in portrait (325, 658) and lies past the strip's end in landscape (x 731). Fix the app, or the walk if the walk is wrong.
3. **iPad landscape:** the left handle still doesn't open the Macs sidebar (`test40`, `test59`). `ph.header.more` at (790, 38, 44×44) exists but is not hittable (`test69`). This is the third build with the handle bug, so find the root cause (gesture priority, an overlay, or the column layout in landscape) rather than patching.
4. **AX3:** More doesn't show Settings on screen, and More is the only way to Settings (VG-032; `test04`, `test09` and `test12` fail on it). Make Settings reachable at every text size.
5. Visual guide P2s: VG-010 to VG-016 (Deck), VG-020 and VG-021 (header and controls; glyph-only controls need labels or tooltips per the owner's glyph rule), VG-028 (Pointer), VG-029 and VG-030 (right column), VG-031 (Screen), VG-034 (strip). P3s: VG-041 to VG-047, VG-053, VG-056 and VG-057.

Owned files: `DeckHandiOS/Shell/**`, `Deck/**`, `Actions/**`, the chip strip, the Pointer and Screen surface chrome; in the UI tests the walks named here, their helpers, and your range.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 19).
- Three lanes run in parallel: `b38-shell`, `b38-surfaces` and `b38-sync`. Keep to your files; the UI test file is shared, so keep edits to the tests named here and your number range.
- In your handoff, list **the walks the Mac should run** for your fixes (Mac builds run targeted walks).

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 37 built, walked, visual guide and perf Part B done; protocol 19). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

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
