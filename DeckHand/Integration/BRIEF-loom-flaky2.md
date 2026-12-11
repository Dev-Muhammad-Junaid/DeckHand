# Lane: Loom test flakes found in build 39 (lane name: loom-flaky2)

Branch: `claude/pixelhand-lane-loom-flaky2`. Handoff: `DeckHand/Integration/LANE-loom-flaky2.md`. No UI test changes.

## Scope

Read "Mac build results (build 39), part 1" in `DeckHand/Integration/STATUS.md`, plus `LANE-loom-flaky.md` and the Loom section of `LANE-b39-sync.md`.

The build 39 Loom loop passed dedup 200/200 and LoomKit 50/50. The full package passed only 2 of 5 runs, while UI walks loaded the CPU:
1. `LoomOverlayProbeServerTests.swift:16`, "Overlay probe publishing works without Bonjour advertising", failed with `.timeout` in runs 3 and 5.
2. `LoomOrderedUnreliableSendQueueTests.swift:407` and `:411`, "Realtime display queue shapes drains into bounded bursts": the recorded payloads differed from the expected ones in run 4.

For each, find out whether it is a test timing assumption (a wall-clock wait, sleep-based ordering, or a real network or Bonjour dependency) or a real bug in the Loom source.
- Fix tests by injecting a clock, waiting on a condition instead of a fixed delay, or widening bounds with a reason.
- If the source is wrong, fix it, keep the public API unchanged, and add a regression test.
- Look at the neighbouring tests in those two suites for the same pattern, and fix them too.

## Rules beyond the ground rules

- **This lane may edit Loom** (`Sources/`, `Tests/`), overriding the ground rule. Loom must stay product-agnostic: no product or app names in code, comments, test names or commit messages. Follow the root `AGENTS.md` (Swift Testing, DocC for any public change).
- Loom doesn't build on Linux (Network and Security are missing). Parse-check every changed file with `swiftc -parse`, and write a **Mac command** in your handoff that loops the two suites 50 times and the full package 5 times under load.
- Don't touch the app or `DeckHand/Core`.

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
- Don't touch the Loom package (`Sources/`, `Tests/`), except as this brief's Rules allow.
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
