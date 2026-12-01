# Lane: Design audit (code side of the visual guide pass) (lane name: design-audit)

Branch: `claude/pixelhand-lane-design-audit`. Handoff: `DeckHand/Integration/LANE-design-audit.md`. UI test numbers: none (no walks; IDs only).

## Scope

Do the **"cloud `design-audit` lane"** section of `DeckHand/Integration/BRIEF-visual-guide.md` in full. Read the whole brief for context and the design specs in `DeckHand/Product/Design/` (`02-Design-System.md`, `06-Pixel-Identity.md`, `07-Polish-Spec.md`, `08-Deck-Rethink.md`).
- Hard-coded colours, fonts, paddings, radii and animation durations that bypass `PixelHandTheme`; SF Symbols where the pixel glyph set should be; near-duplicate components.
- Every user-facing string: tone, one noun per thing, truncation risk at AX3.
- Every interactive element: a `ph.<area>.<name>` ID and a 44 pt hit area.
- The feature inventory from code (entry points per feature) for the reachability matrix.
- Findings numbered `DA-001…` with P1–P3, file and line. Make only safe mechanical fixes (token substitutions, missing IDs) with tests passing; propose everything else.

Handoff: `LANE-design-audit.md` with the findings table, the feature inventory, and what you fixed.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Number new UI tests from `test35` up, using your lane's range below, so lanes don't collide.
- Don't change the protocol (it is 19).
- Two lanes run in parallel: `perf` and `design-audit`. `perf` changes behaviour on hot paths and leaves styling alone; `design-audit` makes only mechanical token substitutions in views and changes no logic. If you must touch a file the other lane is likely to touch, keep the edit minimal and list it under out-of-lane edits.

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
