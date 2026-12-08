# Lane: Build 37 findings: onboarding, Ask, Type panel and sheets (lane name: b38-surfaces)

Branch: `claude/pixelhand-lane-b38-surfaces`. Handoff: `DeckHand/Integration/LANE-b38-surfaces.md`. UI test numbers: test76–test79.

## Scope

Read in full: the sections "Mac build results (build 37)", "Simulator walks (build 37): targeted run", "Performance (build 37), Part B" and "Visual guide (build 37)" in `DeckHand/Integration/STATUS.md`, and `DeckHand/Integration/VISUAL-GUIDE-build37.md` (each finding row names its screenshots and what is wrong; the screenshots are on the Mac, so work from the descriptions). Also read `LANE-b37-shell.md` and `LANE-b37-livesync.md`.

Ownership across the three lanes:
- `b38-shell`: the shell, header, tab bar, sidebar and handles, the chip strip, More, the right column, the Pointer and Screen surface chrome, and the Deck.
- `b38-surfaces`: onboarding, pairing, Ask and the palette, Free plan and paywall, Settings content, the Inbox and Send, the Type panel, and the loupe.
- `b38-sync`: live sync (iOS and Mac), the mirror pipeline, the Mac host, Core sync engines, and Loom *tests* only.
If a fix needs another lane's file, keep the edit minimal and name it in your handoff.

Fix every P1 and P2 in your scope. Fix the P3s in your scope if they are cheap; say which you left and why.

1. **VG-001 (P1), onboarding:** the buttons aren't pinned above the bottom edge. At AX3 on iPad and iPhone, Continue sits under the home indicator, and the iPad AX3 walk never got past page 2. The iPhone 17e in landscape has the same problem at the default text size. Pin the actions and let the content scroll.
2. **VG-002 (P1), the AX3 trackpad hint on iPhone:** in landscape its "Got it" is off-screen.
3. **VG-004 (P2), Ask's action row:** Run and Save as key are cut in half in iPad portrait.
4. **VG-024 (P2), discoverability:** onboarding never introduces the Deck, Ask, the Type panel or Send. Add a short, skippable page or tips, in line with the approved deck rethink.
5. Visual guide P2s: VG-005 to VG-009 (Ask), VG-017, VG-018 and VG-027 (Free plan and paywall), VG-019 (gestures copy), VG-022 (Inbox), VG-023 (loupe), VG-025 and VG-026 (onboarding and pairing on the other devices), VG-033 (Settings), VG-035 to VG-038 (Type panel). VG-007's raw `{answer}` token is a real bug: render the template. P3s: VG-039, VG-040, VG-048 to VG-052, VG-054 and VG-055.

Owned files: onboarding, pairing, `Assist/**`, the palette, paywall and Free plan, Settings content, the Inbox and Send sheets, the Type panel, the loupe; in the UI tests the walks you touch, their helpers, and your range.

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
