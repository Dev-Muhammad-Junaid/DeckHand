# Lane: Design audit fixes (lane name: da-fixes)

Branch: `claude/pixelhand-lane-da-fixes`. Handoff: `DeckHand/Integration/LANE-da-fixes.md`. UI test numbers: test64–test65 (only if a fix needs a walk).

## Scope

Fix the **proposed** findings in `DeckHand/Integration/LANE-design-audit.md` (P2 first, then P3), against the specs in `DeckHand/Product/Design/` (`02-Design-System.md`, `06-Pixel-Identity.md`, `07-Polish-Spec.md`, `08-Deck-Rethink.md`). Report per DA-ID: Fixed / Partly / Won't fix.

Decisions to apply (record them in your handoff):
- **DA-031:** say "Screen" for the surface everywhere a person sees it. "Live mirror" may stay only in the paywall's feature description.
- **DA-032:** use "pointer" everywhere.
- **DA-033:** the per-app list is "Shortcuts". Apple's Shortcuts app is "Shortcuts app", or "Mac shortcut" for one run from a key.
- **DA-034:** use "Forget".
- **DA-035:** the Pro feature name follows 08-Deck-Rethink ("Deck and Actions").
- **DA-029:** delete the debug-only classic layout and the dead file, if nothing live references them (prove it with a build-graph check). Otherwise propose.
- **Tokens:** add any missing ones to `PaletteTokens`/`PixelHandTheme` with tests in Core; never hard-code new literals.
- **Reduce Motion:** literal animations move to the motion tokens, which honour it (DA-016/017). Merge the two motion tables into one.
- **Hit areas:** at least 44 pt (DA-046) without changing the visual size.
- **AX3:** labels that truncate at AX3 (DA-041/042) wrap or switch layout at accessibility sizes.

Keep every existing `ph.` ID working. Core tests and the type check must stay green.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol (it is 19).
- The `perf` lane runs in parallel and changes behaviour on hot paths (input, live sync, mirror, SwiftUI invalidation, the Mac's monitors). Leave hot-path logic alone; if you restyle a file perf is likely to touch, keep the edit minimal and list it under out-of-lane edits.

## Ground rules (read before starting)

You are one lane in the Pixel Hand build programme, run by a coordinator session. Repository `Dev-Muhammad-Junaid/DeckHand`, starting from `claude/pixelhand-integration` (build 35 queued: live sync phases 2 and 3 merged; protocol 19). Work and push only on your lane branch (named below). Never push to `claude/pixelhand-integration` or `main`, and never open a PR. Push often; the coordinator merges.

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
