# Lane: Motion fixes, scroll step and copy tweaks (lane name: polish33)

Branch: `claude/pixelhand-lane-polish33`. Handoff: `DeckHand/Integration/LANE-polish33.md`. UI test numbers: test35–test36.

## Scope

1. **Live dot never moves** (`Shared/PixelArt.swift`, `LivePixel`): see `08-Deck-Rethink.md` §9. The breathing must change only opacity and glow; when the dot appears inside the sliding Macs sidebar, the Send sheet or any sheet, it must sit still in its final place from the first frame. Check every `LivePixel` and `StatusPixel` use (`MacsSidebar`, `MacCard`, `ControlBadge`, `ControlToolbar`, the Send sheet) for the same leak, including any implicit `.animation` on parents.
2. **Surface switches fade**: `PixelHandShell` uses `.pixelDissolve` between Pointer, Screen and Deck. Use a 0.16 s cross-fade on every device; keep the dissolve and power-on only for onboarding, connected, pairing success and Pro unlocked. Update `PixelTransitionPlan` (Core) and its tests. One-line edit in `PixelHandShell.swift` (shared with `shell-edges`: announce it).
3. **Scroll step** for the Deck's Scroll up / Scroll down keys: one third of the visible screen per press, repeating while held (first repeat after 0.4 s, then every 0.12 s), always moving the content in the labelled direction whatever the Mac's natural-scrolling setting. Pure step and repeat plan in Core, tested.
4. **Copy tweaks** from `LANE-ux-polish.md` ("Core copy" and follow-ups): `CaptureSheetChrome` titles in sentence case ("Screenshot failed", "Mac is locked"); `MacPanelCopy` "Ready for a device" → "Waiting for an iPhone or iPad", "1 device connected · ready", lowercase "locked"; `TransferCopy` "Always from this device" → "Always accept from this device"; deck key spoken value "…, on <Mac>" when 2+ Macs are paired (pass the Mac name into `DeckKey`/`ContextChip` labels); move the `session` debug lines to Settings › Diagnostics. Update Core copy tests.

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
