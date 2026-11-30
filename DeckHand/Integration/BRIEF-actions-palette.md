# Lane: Actions library, Ask-me step, editor and ⌘K palette (lane name: actions-palette)

Branch: `claude/pixelhand-lane-actions-palette`. Handoff: `DeckHand/Integration/LANE-actions-palette.md`. UI test numbers: test43–test46.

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

Implement `08-Deck-Rethink.md` §6, on top of smart-shortcuts' shelves, ranking and labels:
1. **Action library** (Core, data plus tests): ready-made Actions (`Action.sequence`) for Chrome, Safari, Finder, WhatsApp, Slack, Claude, Mail, Notes, Xcode, VS Code, Zoom, Spotify, Music, Messages and Terminal, plus Mac ones (Focus, Start a call). Use the examples in `rd-deck-rethink/index.html` §Actions as a starting set; 3–5 per app, only real default shortcuts of each app (check them). Offered as suggestions on each app's page and in the strip's ranking (Actions first when used).
2. **"Ask me" step**: a new `SequenceStep` case `ask(prompt:)`. The device shows a small text field sheet; the answer is typed by the next `typeText` placeholder step (or appended as typed text). Cancel stops the Action. Codable with a migration-safe decoder; if the protocol must change, follow the protocol rules (prefer running sequences on the device so it doesn't).
3. **Action editor**: create, reorder, delete and edit steps (keys, type text, wait, open app, ask me, run a Shortcuts shortcut); test-run a step.
4. **Ask creates Actions**: "make a key that …" yields a draft Action the user reviews before saving (extend `AskPlan` / `AskCommandParser`).
5. **⌘K palette**: the header "✦ Ask" button (shell-edges) opens Ask with a results list above the field that searches deck keys, Actions, the front app's imported commands and Mac keys as you type; tap runs it; Return runs the top result; empty field shows recent. Pure search/rank in Core with tests.

Owned files: Core `Deck/Action.swift`, new `Deck/ActionLibrary*`, `Assist/AskPlan.swift`, `Assist/AskCommandParser.swift`, new palette search in `Assist/`; iOS `Assist/**`, the Action editor (new), the header Ask button's popover content. Announce any edit to smart-shortcuts' files.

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
