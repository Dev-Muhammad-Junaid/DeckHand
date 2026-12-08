# Lane: Build 37 findings: live sync, mirror rate and Loom test timing (lane name: b38-sync)

Branch: `claude/pixelhand-lane-b38-sync`. Handoff: `DeckHand/Integration/LANE-b38-sync.md`. UI test numbers: test80–test83.

## Scope

Read in full: the sections "Mac build results (build 37)", "Simulator walks (build 37): targeted run", "Performance (build 37), Part B" and "Visual guide (build 37)" in `DeckHand/Integration/STATUS.md`, and `DeckHand/Integration/VISUAL-GUIDE-build37.md` (each finding row names its screenshots and what is wrong; the screenshots are on the Mac, so work from the descriptions). Also read `LANE-b37-shell.md` and `LANE-b37-livesync.md`.

Ownership across the three lanes:
- `b38-shell`: the shell, header, tab bar, sidebar and handles, the chip strip, More, the right column, the Pointer and Screen surface chrome, and the Deck.
- `b38-surfaces`: onboarding, pairing, Ask and the palette, Free plan and paywall, Settings content, the Inbox and Send, the Type panel, and the loupe.
- `b38-sync`: live sync (iOS and Mac), the mirror pipeline, the Mac host, Core sync engines, and Loom *tests* only.
If a fix needs another lane's file, keep the edit minimal and name it in your handoff.

Fix every P1 and P2 in your scope. Fix the P3s in your scope if they are cheap; say which you left and why.

1. **Bug B on iPad:** a tap at the Live field's start doesn't move the caret (`test30`, `test66`). It is fixed on the iPhone, so compare the two paths (the iPad's wider field, a hardware-keyboard path, the pointer-interaction tap, or the text-range mapping on the first wrapped line). "pixel hand" landed at the old caret: `…QA scratch: Xtyping from pixel handthe UI walk…` instead of `Xpixel handPixel Hand QA scratch: …`.
2. **`test29` on iPhone:** "The typed text never settled to SYNC (Typing blind: the Mac's text isn't shown)", and the Tab wasn't in the field. It passed on iPad. Find out whether this is a flake or a real iPhone-only path, and fix it.
3. **Perf P2, live-sync round trip:** p95 about 130 ms against a 120 ms budget. The Mac's `liveSync.apply` (type, then read back) is p50 90 ms and p95 106 ms of it. Cut the read-back cost (coalesce reads, skip the read when the edit is predictable, or read asynchronously and reconcile) without breaking the sync guarantees. Keep the signposts so the Mac can re-measure.
4. **Perf P2, the mirror ran at 15 fps:** the iPad asked for 15 fps, either from its frame-rate setting's default or from the "away" quality policy on loopback. Find out which. Make the default 30 fps where the budget allows (the Mac's mirror CPU was 12 % at 15 fps against a 25 % budget).
5. **Loom test timing (test-only, in `Tests/`):** `LoomStoreOverlayTests.swift:17` times out after 5 s waiting for `store.start()` under load, and `LoomTransferEngineTests.swift:448`'s `waitUntil pendingDataStreamCount == 1` times out. Widen or clock-inject these waits so the suites pass under a loaded CPU. This is an exception to the "don't touch Loom" rule: test files only, no source changes. Loom must stay product-agnostic, so no product names in Loom code, comments or commit messages.
6. **QA:** `test19`'s plan ("Show Mission Control") leaves Mission Control open, which ruins later Mac walks. Make the walk close it, by pressing Escape or running a plan that reverts.

Owned files: live-sync code on iOS and the Mac, the mirror pipeline and its quality policy, Core sync and perf code, `Tests/LoomKitTests/**` and `Tests/LoomTests/**` (tests only); in the UI tests `test19`, `test29`, `test30`, `test66`, their helpers, and your range.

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
