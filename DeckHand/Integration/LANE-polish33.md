# Lane polish33: motion fixes, scroll step and copy tweaks

Branch `claude/pixelhand-lane-polish33`, from `claude/pixelhand-integration`
(`d680552`). Protocol unchanged (17). Brief: `BRIEF-polish33.md`.

## Items

| ID | Status | Note | Files |
|---|---|---|---|
| 1. Live dot never moves | Fixed | `LivePixel` no longer uses a repeating `phaseAnimator`. A `TimelineView` (30 fps, paused under Reduce Motion) draws each frame from `LivePixelBreath` in Core, so only opacity and glow change and no animation transaction exists to leak into the dot's position. `.geometryGroup()` resolves its geometry with its container, and it holds lit for 0.45 s after it appears (sidebar or sheet settling) before breathing. Checked every use: `MacsSidebar`, `MacCard`, `ControlBadge`, `ControlToolbar`, the Send sheet (`TransferSheet` target row). `StatusPixel` has no animation. The parents' `.animation` modifiers are all value-scoped (`listing`, `target.state`, `notice`), none blanket. The Mac's `MacStatusPixel` already scopes its animations to the dot's opacity (OR-09), so no change there. | `Shared/PixelArt.swift`, `Core/.../Design/LivePixelBreath.swift`, `Core/Tests/.../LivePixelBreathTests.swift` |
| 2. Surface switches fade | Fixed | New `PixelMoment` in Core: `surfaceSwitch` has no pixel transition and fades in 0.16 s ease-in-out on every device, with or without Reduce Motion. `onboarding` keeps the dissolve; `connected`, `pairingSuccess` and `proUnlocked` keep the power-on. `PixelHandMotion.surfaceSwitch` reads the plan. The shell's surface swap uses `.transition(.opacity)` with that animation. The connecting → connected `.powerOn` is unchanged. | `Core/.../Design/PixelTransitionPlan.swift`, `Core/Tests/.../PixelTransitionPlanTests.swift`, `DeckHandiOS/DesignSystem/PixelTransitions.swift`, `DeckHandiOS/Shell/PixelHandShell.swift` (out of lane, see below) |
| 3. Scroll step | Partly | Core plan done and tested: `DeckScrollStep` gives one third of the Mac's visible height per press (300 pt when unknown, clamped to 120–600 pt), spread over 6 messages (`begin`, `changed` ×5, then `end`) within 0.1 s. Holding repeats: the first repeat comes after 0.4 s, then one every 0.12 s. The wire sign is fixed by direction (Scroll up sends a negative `dy`, which is a positive wheel value, so content above is revealed). The keys ignore the iPad's natural-scrolling switch, and the Mac posts the value as-is. `DeckScrollRepeater` (iOS, no SwiftUI) drives a held key from the plan. **Not wired to a key:** the Deck has no Scroll up or Scroll down `Action` yet. Adding one is an `Action` case in the Actions library, which `actions-palette` (wave 2) owns. That lane should call `begin(_:visibleHeight:)` on touch-down and `end()` on lift, passing the main display's height from `session.mirrorDisplays` when it's known. | `Core/.../Deck/DeckScrollStep.swift`, `Core/Tests/.../DeckScrollStepTests.swift`, `DeckHandiOS/Deck/DeckScrollRepeater.swift` |
| 4a. CaptureSheetChrome sentence case | Fixed (already) | "Screenshot failed" and "Mac is locked" were already in sentence case on integration. No change. | — |
| 4b. MacPanelCopy | Fixed | "Ready for a device" is now "Waiting for an iPhone or iPad". "1 device connected · ready" and the lowercase "· locked" were already in place. A bare "Locked" stays capitalised because it starts the line. | `Core/.../Design/MacPanelCopy.swift`, `MacPanelDesignTests.swift` |
| 4c. TransferCopy | Fixed | "Always from this device" is now "Always accept from this device". It shows on the Mac panel prompt and the iOS Inbox. Added a copy test. | `Core/.../Transfer/TransferCopy.swift`, `TransferPolicy.swift` (comments), `TransferTests.swift` |
| 4d. Deck key "…, on <Mac>" | Fixed | `DeckKeySpeech` in Core: the value reads "⌘C, on Studio", or "on Studio" when there is no chord, and only when 2+ Macs are paired. The shell sets a new `\.deckTargetMacName` environment value from `peerName` and the count of `MacSwitcher.shared.listings` with `isPaired`. `DeckKey`, `DeckKeyRow` and `ContextChip` read it. Outside the shell (the classic control view) it is `nil`, so nothing changes there. | `Core/.../Copy/DeckKeySpeech.swift`, `DeckKeySpeechTests.swift`, `DeckHandiOS/DesignSystem/DeckKey.swift`, `ContextChip.swift`, `Shell/PixelHandShell.swift` |
| 4e. `session` debug lines → Diagnostics | Fixed | iOS: the classic toolbar's `session xxxxxxxx` line is gone. Settings › Diagnostics has a "Session" row (monospaced, selectable, `ph.settings.diagnostics.session`). `ConnectionDiagnostics.sessionID` is set when the session starts pairing and cleared at session end. Mac: the panel row's `session` line is gone. The id now shows only as the hover tooltip ("Session 1a2b3c4d") on the connected row's link-badge line, because the Mac panel has no Diagnostics page. | `DeckHandiOS/Control/ControlToolbar.swift`, `Control/ControlSessionModel+Pairing.swift`, `Settings/ConnectionDiagnostics.swift`, `Settings/SettingsDiagnosticsSection.swift`, `DeckHandMac/Pairing/PairingMenuSection.swift` |

## Linux results

- `swift test --package-path DeckHand/Core`: **1565 tests in 286 suites
  passed**. The new suites are "Deck scroll step", "Live pixel breath" and
  "Deck key speech", and "Pixel transitions" and "Mac panel copy" were
  extended.
- `DeckHand/Scripts/linux-typecheck/run.sh DeckHand/DeckHandiOS/Deck/DeckScrollRepeater.swift`:
  build complete. The default list includes `ConnectionDiagnostics.swift`.
  `DeckScrollRepeater.swift` was passed as an extra file and isn't in the
  default list yet.
- `swiftc -parse` passes on every touched SwiftUI file and on
  `PixelHandUITests.swift`. Braces balance in the UI tests file (414/414).

## Re-check on the iPad Pro 11" simulator

Do each step in portrait, in landscape, and in a Stage Manager window
dragged down to iPhone width.

1. **Live dot.** Connect, then open the Macs sidebar (left edge, or tap the
   Mac pill). The active Mac's mint dot is in its corner from the first
   frame, holds lit for about half a second, then breathes in brightness
   only. Do the same with the Send sheet (target row), the `MacCard`s in
   My Macs and the live badge. Nothing drifts, slides or grows. Under
   Reduce Motion the dot is lit and still.
2. **Surface fade.** Switch Pointer → Screen → Deck: each switch is a short
   plain cross-fade with no pixel cells, the same with Reduce Motion on or
   off. Disconnect and reconnect: the power-on still plays. Onboarding
   pages still dissolve.
3. **Copy.** With VoiceOver on and two paired Macs, a Deck key reads
   "<title>, ⌘C, on <Mac>" (or "…, on <Mac>"), and so does a context chip.
   With one Mac, no Mac name is read. In the Inbox, an incoming-item prompt
   shows "Always accept from this device".
4. **Diagnostics.** Settings › Diagnostics shows "Session" with 8 hex
   characters while connected, and the row is gone after disconnecting.
   In the classic control view the toolbar has no `session` line.
5. **On the Mac.** With no device connected, the panel header reads
   "Waiting for an iPhone or iPad". A connected device row has no
   `session` line, and hovering its link badge line shows "Session …". An
   incoming-file prompt's third button reads "Always accept from this
   device" and isn't clipped.
6. **Scroll step** (once `actions-palette` wires a key): a press scrolls a
   third of the screen in the labelled direction with the Mac's natural
   scrolling **on and off**. Holding repeats after 0.4 s, then quickly.

## PixelHandUITests

- `test35_SessionIDInDiagnostics`: opens Settings and checks
  `ph.settings.diagnostics.session` (new ID) in Diagnostics.
- `test36_SurfaceFadeAndKeyMacName`: switches surfaces and takes
  mid-fade and settled snapshots. With one Mac listed, it checks that a
  `ph.deck.key` value doesn't name the Mac. With more listed it records
  the value, because the sidebar also lists nearby unpaired Macs.
- All existing `ph.<area>.<name>` IDs are unchanged.

## Compile risks (most likely first)

1. `Shared/PixelArt.swift` `LivePixel`: `TimelineView(.animation(minimumInterval:paused:))`
   with a `@State Date?`, plus `.geometryGroup()` (iOS 17 / macOS 14, both
   within the deployment targets). The file is also compiled into the Mac
   app and the app-side tests. They import `PixelHandCore` through
   `PixelHandCoreExports.swift`, which `LivePixelBreath` needs.
2. `PixelTransitionPlan.timing(_:reduceMotion:)` is now overloaded for
   `PixelTransition` and `PixelMoment`. Typed call sites resolve. A bare
   `.dissolve` or `.powerOn` literal is unambiguous because `PixelMoment`
   has no such cases.
3. `PixelHandShell`: `MacSwitcher.shared.listings.filter(\.isPaired)` uses
   a key-path-as-function on `MacListing` (`public var isPaired`).
4. `DeckScrollRepeater`: `@MainActor` closure typealias `Send`. Swift 6
   `Task` captures `[weak self]` and `chunks` (a Sendable array). It passed
   the Linux type check.
5. `PairingMenuSection`: `.help` on the `if` branch's `HStack`.
6. `ControlToolbar.connectionID` is now unused inside the toolbar. It is
   kept so `ControlView` needs no change. This only matters for an
   unused-property lint.

## Out-of-lane edits

- `DeckHandiOS/Shell/PixelHandShell.swift` (owned by `shell-edges`):
  - the surface swap's `.transition(...)` became `.transition(.opacity)`
    with its comment, and the matching `.animation(...)` became
    `PixelHandMotion.surfaceSwitch` (two lines in `canvas(centre:plan:margin:)`);
  - one `.environment(\.deckTargetMacName, ...)` modifier, next to
    `.environment(\.showsShortcutHints, ...)`.
- `DeckHandiOS/DesignSystem/DeckKey.swift` and `ContextChip.swift`: the
  accessibility value only, plus the environment reads. The Deck's
  contents (`smart-shortcuts`) are untouched.
- `DeckHandMac/Pairing/PairingMenuSection.swift`: the `session` line was
  removed and its id moved to a tooltip.

Lane: READY TO MERGE
