# Lane: Now tab: the adaptive first Deck page (lane name: deck-now)

Branch: `claude/pixelhand-lane-deck-now`. Handoff: `DeckHand/Integration/LANE-deck-now.md`. UI test numbers: test47–test49.

## Start state (do this first)

Integration (`8283b5b`) doesn't have wave 1 yet: build 32 must be tested exactly as queued. Branch from `origin/claude/pixelhand-integration`, then merge the three wave 1 lanes in this order:

```sh
git merge --no-ff origin/claude/pixelhand-lane-smart-shortcuts
git merge --no-ff origin/claude/pixelhand-lane-shell-edges
git merge --no-ff origin/claude/pixelhand-lane-polish33
```

One conflict is expected, in `DeckHandiOS/DesignSystem/ContextChip.swift`. Resolve it to keep both sides:
`.accessibilityValue(DeckKeySpeech.value(chord: chord, macName: targetMacName))` then `.accessibilityIdentifier(identifier)`.
Core then has 1605 passing tests and the type check passes. Read `LANE-smart-shortcuts.md`, `LANE-shell-edges.md` and `LANE-polish33.md` before you start.

## Scope

Implement `08-Deck-Rethink.md` §7, on top of smart-shortcuts' ranking and usage counts:
1. The Deck column's tabs become **Now · Pages · Ask** (`ph.deck.tab.now`, `ph.deck.tab.pages`, keep the Ask tab's ID). Pages is today's Deck, unchanged.
2. **Now, top row**: the front app's 6 essentials (smart-shortcuts' ranking), Actions first once the Action library exists (read them through the deck document; if `actions-palette` hasn't merged, show sequence keys when present).
3. **Now, second row**: habits learned on the device: the app usually opened after the current one (transition counts from front-app changes, 14-day half-life), keys used often at this hour of day, and 2–3 Mac keys. Each suggested key shows a short reason line ("you open Slack after Chrome", "used 9× this week").
4. **Pin**: long-press › Pin keeps a key on Now in place; pinned keys never move.
5. Privacy: nothing leaves the device, nothing in logs or diagnostics; Settings › Deck gets "Learn from what I use" (on) and "Clear what Pixel Hand learned".
6. Pure model in Core (`NowPagePlan`, habit counts) with tests; the view in iOS `Deck/`.
7. iPhone and portrait: Now is the default tab of the Deck surface too.

Owned files: new Core `Deck/NowPage*`, `Deck/HabitLog*`; iOS `Deck/Now*` (new), the Deck column's tab bar, the Settings › Deck rows. Announce any edit to smart-shortcuts' or shell-edges' files.

## Rules beyond the ground rules

- Core tests must compile on macOS too. Always write `PixelHandCore.TextRange`, never bare `TextRange` (Carbon clash).
- Check the argument order of any memberwise initializer you call.
- After editing `PixelHandUITests.swift`, run `swiftc -parse` on it and check its braces balance. Use your lane's UI test range below, so lanes don't collide.
- Don't change the protocol unless you must (it is 17).
- Lanes running in parallel: `actions-palette`, `deck-now`. Keep to your files.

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
