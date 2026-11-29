# Lane: Shell layout A + C: edge handles, Mac pill hub, Ask button (lane name: shell-edges)

Branch: `claude/pixelhand-lane-shell-edges`. Handoff: `DeckHand/Integration/LANE-shell-edges.md`. UI test numbers: test40–test42.

## Scope

Implement `08-Deck-Rethink.md` §8:
1. Remove the header's left sidebar and right column buttons (iPad landscape). Add one edge-handle component used on both sides: thin, centred vertically, 44 pt hit area, tap or swipe in to open, swipe out (or tap outside on compact) to close, with the existing column/sidebar animations. IDs `ph.edge.left`, `ph.edge.right`.
2. Tapping the Mac pill opens the left sidebar (Macs list) instead of the dropdown. With 2+ Macs paired, a horizontal swipe on the pill switches to the previous/next Mac (light haptic, the name slides in the swipe direction, an accessibility action "Next Mac"/"Previous Mac"). With one Mac: no swipe, no chevron. Pure switch plan (order, wrap, threshold) in Core with tests.
3. The header ⌘K button reads "✦ Ask" (⌘K hint only with a hardware keyboard, as now) and opens the right column on its Ask tab with the field focused, opening the column first if closed.
4. Portrait iPad and iPhone keep the bottom-right column button; no edge handles there. Stage Manager narrow windows follow portrait rules.
5. Keep existing IDs working where the control still exists; update UI tests that tapped the removed buttons to use the edge handles.

Owned files: `Shell/ShellHeader.swift`, `Shell/RightColumnChrome.swift`, `Shell/MacsSidebar.swift`, `Shell/PixelHandShell.swift` (layout parts; `polish33` changes one transition line), the header Ask button, `Macs/**` for switching. Don't touch the Deck's contents (`smart-shortcuts` owns them).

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
