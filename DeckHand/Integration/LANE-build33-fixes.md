# Lane: build 33 fixes (build33-fixes)

Branch `claude/pixelhand-lane-build33-fixes`, from `claude/pixelhand-integration`
at `a2b4aa5` (build 33 plus the brief). Brief: `BRIEF-build33-fixes.md`.
Protocol unchanged (**17**), fixtures not re-recorded. Deck schema unchanged
(**2**): the one new stored field is optional. Loom not touched.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1. P2: iPhone docked Live panel has no Accept (`test22`) | Partly: the walk is fixed and Core is guarded. No Core layout bug was found. | **What I checked.** Core never drops Accept in Live when the keys tab shows. I probed every window, keyboard (on screen, hardware, none), remembered place, width and height, for the iPhone 17 Pro in portrait and landscape, the iPad Pro 11" and a Stage Manager window at iPhone width. Accept is always listed with a real cell (new test `DockedLiveAcceptTests.everyDockedLayout`). The view draws exactly what Core lists (`TypePanel.actionBlock`), and the owner31 view diff touches nothing on that path. **Most likely cause.** The panel reopens in the mode it was last left in (`pixelhand.type.mode`, kept across launches and reinstalls), and Compose has no Accept, by design. `test34` is new in build 32, when the failure began. It switches to Compose and only best-effort switches back (`tapIfExists`), and `test18` also leaves Compose (the comment at its live-sync helper says so). So on the iPhone simulator `test22` opened in Compose, in both orientations. The iPad's simulator keeps its own defaults, which fits iPad passing. **Fix.** `test22` now picks Live first (`ensureLiveMode()`), and its failure message names the mode it saw. `test34` ends in Live and fails if it can't get there. New `test50` leaves the panel in Compose, reopens it, switches to Live, and asserts Accept in portrait, landscape and a narrow panel. **No Core test fails without a fix,** because there was no Core bug to fix. The new test guards the layout instead, and `composeIsRemembered` pins the remembered-mode behaviour the walks must handle. **Gap found, not fixed:** with no header (iPhone landscape with the keyboard up), the panel has no Live │ Compose switch. Someone left in Compose there can't get back to Accept without rotating or hiding the keyboard. That's a small follow-up for the Type panel owner: a mode toggle in the field row. | `Core/Tests/.../Build33FixTests.swift`, `PixelHandUITests/PixelHandUITests.swift` |
| 2. P3: a second device should say the Mac is in use | Fixed (no protocol change), with a caveat | **What the Mac reports:** nothing about other devices. There is also no one-device rule. Loom allows 32 authenticated sessions, and `DeviceAuthorizationManager.admit` grants every paired device. So a device that stalls at "Connecting to …" never reaches the Mac's session code, and no new message could tell it anything. The Mac's Bonjour record is fixed at launch (LoomKit has no runtime TXT update, and Loom is off limits). **What the remote does:** new Core `MacInUseNotice`. When a dial or reconnect for the same Mac has run `stallLimit` (12 s) while that Mac is still seen nearby, the toast becomes "**<Mac> may be in use by another device**", with **Try again** and Cancel. It reads "<Mac> is in use by <device>" only when the device is known. Nothing supplies a name today, so in practice the line always says "may". A Mac that has left the network, and the launch reconnect still waiting for this device's network, keep "Connecting to …". Try again (`MacSwitcher.retryConnect`) drops the back-off and dials now. **Caveat:** this is an inference. A waking Mac or a lossy network looks the same, hence "may". Why a second paired device stalled while the iPad was connected is still unexplained by the code. The Mac's `DeckHandLog.trust` lines for the simulator's attempt would show whether it ever arrived. | `Core/.../Macs/MacInUseNotice.swift`, `DeckHandiOS/ContentRootView.swift`, `DeckHandiOS/Macs/MacSwitcher.swift` |
| 3. `test32` reads the window as (0, 0, 0, 0) | Fixed | "Card centred" now measures against `windowFrame()` (the largest non-zero window, as `test23` does), and asserts the window isn't empty. The `test20` grip drag that aimed at `app.windows.firstMatch` now aims at a point in `windowFrame()`. | `PixelHandUITests/PixelHandUITests.swift` |
| 4. Scroll up / Scroll down Deck keys | Fixed | **Device-only key, no new `Action` case.** `DeckKey.scroll: DeckScrollDirection?` is optional and stored only, never sent. Its `action` holds the fallback, Page Up / Page Down (`.shortcut(["pageup"])`), and that fallback is all a `deck.run` ever carries. **Held on the Deck:** `DeckKeyButton` reads `DeckScrollKeys.press(for:)`. For `.hold`, a `DragGesture(minimumDistance: 0)` updating a `@GestureState` starts polish33's `DeckScrollRepeater` on touch-down and ends it on lift or cancel. A press is a third of the mirrored display's height (else the main display's, else the 300 pt fallback, via the `\.deckScrollHeight` environment value), always in the labelled direction, and repeats after 0.4 s, then every 0.12 s. Every message is an existing `input.mouseScroll`, sent with the new `TrackpadSender.sendDeckScroll`. VoiceOver's activate (no touch) runs one press (`DeckScrollRepeater.pressOnce`). A held key shows no chord. **Where they come from:** the action library's new "Scroll" section (Scroll up, Scroll down, with "A third of the screen per press. Hold to keep scrolling."). **Glyphs:** two 9 × 9 arrows in `DeckScrollKeys`, outside the 40-glyph board set. **Elsewhere** (⌘K palette, the strip, widgets, Siri, an older build) the key runs its Page Up / Page Down. If the inspector changes the key's action, it becomes an ordinary key. Outside edit mode a scroll key has no context menu, because its long press would end the hold. Edit it in Edit mode. | Core `Deck/DeckScrollKeys.swift` (new), `Deck/DeckDocument.swift`, `Deck/DeckPresentation.swift`, `Deck/ActionLibrary.swift`; iOS `Deck/DeckKeyButton.swift`, `Deck/DeckScrollRepeater.swift`, `Deck/ActionLibrarySheet.swift`, `Surfaces/DeckSurface.swift`, `TrackpadSender.swift` |

## Linux results

- `swift test --package-path DeckHand/Core`: **1675 tests in 305 suites
  passed** (was 1666 in 302). The new suites, in `Build33FixTests.swift`,
  are "Live keeps Accept in the docked panel and every width class",
  "A Mac in use by another device" and "Scroll up / Scroll down Deck
  keys". `DeckUITests` "Action library" now expects the `scroll` section
  after `mac`.
- `DeckHand/Scripts/linux-typecheck/run.sh DeckHandiOS/Deck/DeckScrollRepeater.swift DeckHandiOS/Macs/MacSwitcher.swift`:
  **Build complete** (the default list includes `TrackpadSender.swift`).
- `swiftc -parse` passes on `DeckKeyButton.swift`, `DeckSurface.swift`,
  `ContentRootView.swift`, `ActionLibrarySheet.swift` and
  `PixelHandUITests.swift`. The UI tests' braces balance (548 / 548), and
  their 52 test names are unique.

## Re-check steps

On the iPad Pro 11" simulator, do each step in portrait, in landscape, and
in a Stage Manager window dragged down to iPhone width. Then do steps 1–2
on the iPhone 17 Pro.

1. **Accept in Live.** Open the Type panel, switch to Compose, close it,
   then open it again: it opens in Compose (no Accept, by design). Switch
   to Live: ⇥ ACCEPT is beside the field. Drag the panel narrow (iPad):
   still there. Run `test22` and `test50`.
2. **Mac in use.** With the real iPad connected to the Mac, launch the
   simulator, or tap the Mac in its picker. If it sits at "Connecting to
   <Mac>…", then after about 12 s the toast reads "<Mac> may be in use by
   another device" with Try again and Cancel. Try again goes back to
   "Connecting to …" and the line returns 12 s later. Cancel stops.
   Disconnect the iPad and tap Try again: it connects. Quit the Mac app (it
   leaves the network): the toast keeps "Connecting to …" or ends with the
   usual failure, never "in use". With a free Mac nothing changes. Run
   `test52` with `PH_QA_MAC_IN_USE=1`.
3. **`test32`.** "Card centred" compares against a non-zero window frame.
4. **Scroll keys.** Deck › Pages › Edit › Add key. Search "Scroll": the
   Scroll section lists Scroll up and Scroll down with their arrows. Add
   Scroll down, then Done. The key shows its arrow and no chord.
   - With a long page in front on the Mac, a tap scrolls down a third of
     the screen. Hold: after 0.4 s it keeps scrolling quickly until you
     lift. Scroll up goes up.
   - Do it with the Mac's natural scrolling **on and off**: the direction
     doesn't change.
   - Hold, then slide off the key or start scrolling the Deck: the Mac
     stops.
   - Long-press outside edit mode: no context menu.
   - With VoiceOver, a double tap scrolls once.
   - In ⌘K, "Scroll down" runs Page Down.
   - Run `test51` (it scrolls the Mac, so only with the owner's OK).

**On the Mac:** nothing changed. In step 4, confirm the Mac scrolls
smoothly and that no scroll gesture is left open after you lift (the
next trackpad scroll behaves normally).

## PixelHandUITests changes

- `test22`: calls `ensureLiveMode()` before checking Accept, and its
  message names the mode it saw.
- `test34`: ends with `ensureLiveMode()` and asserts it didn't leave
  Compose.
- `test32`: measures "card centred" against `windowFrame()`. `test20`'s
  grip drag targets a point in `windowFrame()`.
- New `test50_LiveAcceptAfterCompose`, `test51_DeckScrollKeys` (it scrolls
  the Mac, so it needs the Mac free) and `test52_MacInUseNotice` (needs
  `PH_QA_MAC_IN_USE=1` and another device holding the Mac; without that
  it only checks that no notice shows).
- New helpers: `ensureLiveMode()`, `typePanelModeName()`.
- New IDs: `ph.connect.inUse` (the in-use toast) and `ph.connect.tryAgain`.
  The scroll keys use the existing `ph.deck.key`, and the existing
  `ph.<area>.<name>` IDs are unchanged.

## Compile risks (most likely first)

1. `DeckKeyButton`:
   - `.simultaneousGesture(DragGesture(minimumDistance: 0).updating($isHeld) {…}, including: holds ? .all : .subviews)` on the `Group`.
   - `.onChange(of: isHeld)` calling `startScrolling()` / `stopScrolling()`.
   - `@State private var scroller: DeckScrollRepeater?`, created lazily in `repeater()` from a non-mutating context. Writing `@State` from a method is fine in SwiftUI, but if the compiler complains, make it `@State private var scroller = DeckScrollRepeater?.none`.
   - The repeater's closure pattern `case let .input(.mouseScroll(dx: _, dy: dy, phase: phase))`.
   - Behaviour risk: a zero-distance drag on a key inside the Deck's scroll view may delay the page's own scrolling when the drag starts on a scroll key. It applies to scroll keys only (`.subviews` mask on every other key).
2. `ContentRootView.switchToast`:
   - `.task(id: (dialing ?? reconnecting)?.deviceID)` (`UUID?` id) using the `let`s declared in the same view builder.
   - `inUseToast` builds `let retry = Button(…).buttonStyle(…)` and `let toast = PHToast(…)…`, and reuses each twice, inside `ViewThatFits`.
   - The `else if let stalled = (dialing ?? reconnecting), …, MacInUseNotice.shows(…)` branch in the `Group`.
3. `DeckSurface.keyView`: `.environment(\.deckScrollHeight, …)` (the key is declared `private` in `DeckKeyButton.swift`, the extension internal), and `if canEdit, editing || DeckScrollKeys.press(for:) == .tap` inside `.contextMenu`.
4. `PixelHandUITests`: `app.coordinate(withNormalizedOffset: .zero).withOffset(…)` in `test20`, and `key.press(forDuration:)` in `test51`.
5. `DeckKey.init` gained a trailing `scroll:` parameter with a default. Call sites that list the earlier parameters are unchanged.

## Out-of-lane edits

- `DeckHandiOS/Deck/DeckScrollRepeater.swift` (polish33): added
  `pressOnce(_:visibleHeight:)` and updated the header comment.
- `DeckHandiOS/Deck/DeckKeyButton.swift`, `Deck/ActionLibrarySheet.swift`,
  `Surfaces/DeckSurface.swift` (smart-shortcuts and actions-palette): the
  hold path, the scroll preset, the environment value and the
  context-menu condition. Nothing else in them changed.
- Core `Deck/DeckDocument.swift` (the optional `scroll` field),
  `Deck/DeckPresentation.swift` (`DeckGlyphs.resolve` draws a scroll
  key's arrow), `Deck/ActionLibrary.swift` (the Scroll section, and
  `ActionPreset.glyph` finding the arrows).
- `DeckHandiOS/TrackpadSender.swift`: `sendDeckScroll(dy:phase:)`.
- `DeckHandiOS/ContentRootView.swift` and `Macs/MacSwitcher.swift`
  (multimac): the in-use toast and `retryConnect`.
- `Core/Tests/.../DeckUITests.swift`: the library-sections expectation.
- Not touched: the Type panel's view and layout (item 1 needed no code
  change there), the Mac app, `project.yml`, `PROTOCOL.md`, Loom
  (`Sources/`, `Tests/`).

## STATUS.md check before handoff

Integration's latest `STATUS.md` ("Simulator walks (build 33)") adds no
P1 or P2 in this lane's area. Its one confirmed bug is `test22`, fixed
above. Its note that the iPad has no Deck tab, and that the iPhone's
reads as not hittable, shaped `test51`: it taps the tab at its centre if
there is one, then goes through `ph.deck.tab.pages`.

Lane: READY TO MERGE
