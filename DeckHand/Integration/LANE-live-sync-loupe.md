# Lane: live sync phase 3, tap and drag in the Type panel's loupe

Branch `claude/pixelhand-lane-live-sync-loupe`, from
`origin/claude/pixelhand-integration` at `ea307c9` (build 34). Spec:
`Product/Design/RD-live-sync-and-caret.md` ("Tap or drag in the loupe",
"Mouse pointer vs text caret", "Phase 3"); decisions: `DECISIONS.md`
2026-11-27 (phase 3 after the joystick and web opt-in), 2026-11-25 (OR-16:
trackpad style on the picture, no "tap where you touch"), 2026-11-29
(security first, Universal Control). **Protocol 17 → 18** (see "Protocol"
and "Merging with `live-sync-web`").

No `project.yml` or Info.plist change (new files sit in folders XcodeGen
already globs). Nothing in the live-sync reading or allow-list code
(`FocusTextSync`, `FocusTextObserver`, `TextSyncPolicy`, `LiveTextSync`)
changed; this lane only calls `FocusTextObserver.secureInputEnabled()` and
`FocusReader.frontTransient()`, which already exist.

## What it does

- **Tap in the loupe** → the Mac clicks at that point and then puts its
  pointer back where it was (`CGWarpMouseCursorPosition`, no event), so the
  trackpad doesn't jump. The click places the caret natively in every app
  (native, web, Electron, terminals with mouse reporting). Taps in a row
  become double and triple clicks (word, line): the Mac counts them with
  its own double-click interval.
- **Hold, then drag** → a real mouse drag (down, moves, up): a selection.
  Released, the pointer goes back.
- **The loupe's own look-around** (new, so the hold has something not to
  fight): a one-finger slide pans the loupe, a pinch zooms it (up to 8×).
  A chosen view stays until the caret *moves* outside it (typing on, a
  click elsewhere) or another field takes the focus; then it follows the
  caret again.
- **Feedback:** a pixel ripple at the tapped point (three rings of 2 pt
  dots, 0.45 s; Reduce Motion: one ring for 0.2 s), a light haptic when
  the hold arms (and a four-dot anchor mark), a selection haptic on a tap,
  and accent selection bands from the anchor to the finger while dragging
  (shaped like a text selection). The Mac's own selection and a synced
  field update from the Mac as usual (nothing new on that path).

### Why a new message (OR-16 doesn't click at mapped points)

The brief expected OR-16 to already "click at mapped points". It doesn't:
by the owner's OR-16 answer 3 the picture pointer is **trackpad style only**
(relative `mouseDelta` + `mouseClick` where the pointer already is), and
there is no absolute-position input message in protocol 17. Placing a
click at a loupe point, and restoring the pointer afterwards, needs the
Mac to know the absolute point and the pre-click position, so the lane adds
one message, `input.pointAt`, with `restorePointer` as a field (the brief's
"restore pointer after" option). Composing it from `mouseDelta`s would
depend on acceleration and display edges and couldn't restore the pointer
exactly.

The mapping is OT-12's: `FocusLoupe`'s crop is normalized display
coordinates, and the mirror shows the whole display without letterbox, so
loupe → display is one scale and offset (`LoupePointerMapping`). Display →
global uses `CGDisplayBounds`' origin on the Mac, the same space
`FocusReader` reports the field in, so multi-display layouts (displays left
of or above the main one, negative origins) and scaled modes need nothing
more. OR-16's `PictureZoom` is for the mirror pane's relative pointer and
isn't involved.

## Gesture rules (Core `Input/LoupeTouchGesture.swift`)

One recognizer decides every touch from raw touches (`LoupeTouchSurface`
is a plain `UIView`, no gesture recognizers racing):

| Gesture | Rule | Sends |
| --- | --- | --- |
| Tap | one finger lifted within **8 pt** of where it landed (any duration) | `click` at the landing point |
| Pan | one finger past **8 pt** *before* **0.35 s** | nothing (loupe pans) |
| Hold | one finger still (≤ 8 pt) for **0.35 s** → armed (haptic, crop freezes) | nothing yet |
| Hold, lift | armed, lifted without moving | `click` at the anchor |
| Hold, drag | armed, then > **2 pt** from the anchor | `down` at the anchor, `move`s (≤ 60/s), `up` at the lift point |
| Pinch | a second finger before the drag starts | nothing (loupe zooms/pans) |
| Second finger mid-drag | | `up` where it was; then nothing until all lift |
| Cancel (system gesture, loupe closes) | armed: nothing; dragging: | `cancel` |

- 0.35 s sits between a tap and the system long press (0.5 s), near the
  trackpad's 0.4 s (`DragPolicy.holdDelay`); 8 pt is a fingertip's wobble.
- A still drag re-sends its point every **1 s** (`DragPolicy.keepDownInterval`);
  the Mac releases a press nobody refreshed for **5 s**
  (`DragPolicy.hostReleaseAfter`).
- While armed or dragging the loupe **holds its crop still** (the caret
  following would slide text under the finger); the drag maps through that
  frozen crop. A finger past the loupe's edge keeps dragging along it.
- Pan and pinch work even when taps are off (locked, secure, Universal
  Control): looking is harmless. Taps and holds do nothing then.

## Guards

- **Pro:** the loupe is Pro (`.requiresPro(.mirror)` on the target chip,
  `entitlements.allows(.mirror)` in the host), so the free plan sees the
  existing paywall and never reaches the touch layer;
  `LoupePointerAvailability` also returns `.needsPro` first, and the touch
  layer isn't attached then.
- **Remote** (`LoupePointerAvailability.decide`): mirror on and showing a
  display (not a window mirror), not locked, not a secure field
  (`TypingTarget.requiresSecureEntry`, the build 31 rule: lock screen,
  password boxes, unknown fields while locked), pointer not on another
  device (`TypingTarget.pauseReason`), a crop to aim at. The loupe says
  "Taps are off while the Mac is locked." / "Taps are off in password
  fields." / "Your Mac's pointer is on another device." in its small print.
- **Mac** (`LoupePointerHost`, checked on every request, not trusting the
  remote): locked/off console (also the lock gate), `IsSecureEventInputEnabled()`,
  a focused `AXSecureTextField`, Universal Control or other transient
  system UI in front (`FocusReader.frontTransient`). `up` and `cancel`
  always release (a drag that meets a lock or secure input mid-way ends
  where it is and the pointer is restored).
- **Clamp:** the point is clamped inside the focused window's part on the
  request's display, 2 pt from its edges (Accessibility `AXFocusedWindow`,
  else `AXMainWindow`, 0.1 s timeout). No window, or none on that display:
  refused. So a tap never lands outside the field's window.
- **Displays:** unknown display id → refused; the display's size differs
  from what the remote mapped by more than 1 pt (resolution or scaled-mode
  change) → refused.
- Logs say the phase and refusal reason, never a point.

## Protocol 18

`input.pointAt(request: PointAtRequest)` (`Core/Input/LoupePointer.swift`),
remote → Mac:

```json
{"input":{"pointAt":{"request":{"displayHeight":982,"displayID":2,"displayWidth":1512,"gesture":7,"phase":"click","restorePointer":true,"x":640.5,"y":212.25}}},"v":18}
```

- `phase`: `click` · `down` · `move` · `up` · `cancel`; `gesture` ties a
  press to its moves (a `move`/`up` for another gesture or another remote
  is ignored).
- `RemoteInputValidation`: finite numbers, display 1…32 768 pt, the point
  on it within 64 pt (the Mac clamps anyway).
- `LockPolicy`: `click`/`down`/`move` refused while locked; `up`/`cancel`
  always allowed.
- Fixtures: new `input.pointAt.json`, `input.pointAt.down.json`; every
  fixture and `MANIFEST` re-recorded at `v: 18`; `expectedCaseCount` 64 →
  65; `PROTOCOL.md` history line 18.

### Merging with `live-sync-web`

That lane may also bump to 18. **Whichever merges second renumbers** (the
`PROTOCOL.md` rule): rebase, set `PixelHandProtocol.version` to 19, move
its history line to 19 (and the doc comment in `PixelHandProtocol.swift`),
re-record with

```sh
PH_RECORD_FIXTURES=1 swift test --package-path DeckHand/Core --filter ProtocolContractTests
swift test --package-path DeckHand/Core
```

and add the two `expectedCaseCount`s' increments together. This lane's
protocol surface is only the `pointAt` case (plus its lines in
`RemoteInputValidation`, `LockPolicy`, `ProtocolContractTests`), so the
conflict is mechanical: `PixelHandProtocol.swift` (version + doc line),
`PROTOCOL.md` (history), `ProtocolContractTests.swift` (samples,
`caseName`, count) and the fixture files' `"v"`.

## Files

| | |
| --- | --- |
| Core (new) | `Input/LoupePointer.swift` (wire type, mapping, Mac placement, `LoupePointerHost`, `LoupePointerAvailability`), `Input/LoupeTouchGesture.swift`, `Input/LoupeLook.swift` (pan/zoom, highlight bands, ripple) |
| Core (edits) | `Protocol/InputMessage.swift` (one case), `Protocol/PixelHandProtocol.swift` (18), `Input/RemoteInputValidation.swift`, `System/LockPolicy.swift` (one case), `PROTOCOL.md` |
| Core tests | `LoupePointerTests.swift` (new, 8 suites, 45 tests, more cases through arguments), `ProtocolContractTests.swift`, fixtures |
| Mac (new) | `Input/LoupePointerService.swift` (type-checked on Linux), `Input/LoupePointerGlue.swift` (AX/CG) |
| Mac (edits) | `Handlers/InputHandler.swift` (one case), `InputInjector.swift` (`loupeButton`, `loupeDrag`), `Input/DragGuard.swift` (one line in `InteractionSession.connectionRemoved`) |
| iOS (new) | `Keyboard/LoupePointerModel.swift` (type-checked on Linux), `Keyboard/LoupeTouchSurface.swift` (touch view + overlay) |
| iOS (edits) | `Keyboard/FocusLoupeView.swift`, `TrackpadSender.swift` (`sendPointAt`) |
| UI walk | `PixelHandUITests.test60_LoupeTapAndDrag` |
| Type check | `Scripts/linux-typecheck/run.sh` (+2 files), `Stubs.swift` (`InputInjector.loupeButton/loupeDrag`, `LoupePointerGlue`) |

Out-of-lane edits, all additive: `InputInjector.swift` (two methods),
`DragGuard.swift` (one line), `TrackpadSender.swift` (one method),
`LockPolicy.swift` and `RemoteInputValidation.swift` (one case each), the
type-check script and stubs.

## Tests

- `swift test --package-path DeckHand/Core`: **1749 tests pass** (45 new
  in `LoupePointerTests`): mapping through the crop, iPad rotations (four
  loupe shapes), portrait/large Mac displays, four zoom levels (1 loupe pt
  = 1/zoom display pt), outside-the-loupe taps vs drags, nonsense input;
  placement on three displays with negative origins, the window clamp and
  inset, a window spanning two displays, refusals (unknown/changed display,
  no window, window elsewhere); the host's click/restore, double and
  triple clicks, drag with clamp, strangers and stale gestures, every
  guard, the lock mid-drag, `up` under secure input, cancel/disconnect/
  timeout; the remote's guard order and copy; every touch rule
  (thresholds, throttle, keep-alive, pinch, second finger, cancel); pan,
  anchored zoom and its limits, when a chosen view gives way; highlight
  bands, ripple and its dots; validation and the lock gate per phase.
- `DeckHand/Scripts/linux-typecheck/run.sh`: passes, now including
  `LoupePointerService.swift` and `LoupePointerModel.swift`. The SwiftUI /
  UIKit / AX files pass `swiftc -parse`.
- **UI walk** `test60_LoupeTapAndDrag` (needs a connected Mac like the
  other walks, but the loupe is faked): launches with
  `-qa.fakeLoupeMirror YES`, which draws a stand-in display and field in
  the loupe and **records** requests in `ph.type.loupe.lastPointer`
  instead of sending them (the real Mac is never clicked at stand-in
  coordinates). It taps (expects `click x,y` inside the stand-in field),
  slides quickly (expects nothing new: a pan), holds then drags (expects
  the last request to be `up`), with screenshots `loupe-fake-mirror`,
  `loupe-tap-ripple`, `loupe-panned`, `loupe-drag-selected`. With
  `PH_QA_FREE=1` it records `loupe-paywall`.

## Mac checklist (by hand)

iPad on the Mac, mirror on (a display, not a window), Type panel open,
loupe open (target chip). Watch the Mac's pointer: after every tap or drag
it must be back where it was, with no visible jump on the next trackpad
move.

1. **TextEdit**, a few lines: tap mid-word in the loupe → the caret lands
   there (a ripple shows), the Live field's caret follows. Double-tap → the
   word is selected; triple → the line. Hold until the haptic, drag across
   two lines → accent bands follow the finger, TextEdit selects the same
   text; release → the selection stays, pointer restored.
2. **Safari**, a search field and a `<textarea>` on a page: tap places the
   caret; hold-drag selects. Tap near the field's edge on a page whose
   window is small: the click stays inside the window.
3. **Claude desktop** (Electron), the message box: tap places the caret,
   hold-drag selects (works even with web text sync off: it's a real
   click).
4. **Terminal**: a plain shell → a tap does what a click does there (no
   caret move, by design); `vim` or `less` with mouse reporting (`:set
   mouse=a`) → the cursor moves to the tap.
5. **Multi-display:** move TextEdit to a second display left of or above
   the main one, mirror that display, repeat 1. Then change its resolution
   (scaled mode) while the loupe is open and tap once: nothing happens
   (logged "displayChanged"); the next snapshot fixes it.
6. **Pan and zoom:** slide quickly → the loupe pans, the Mac does
   nothing. Pinch → the loupe zooms around the fingers (max 8×). Type on
   the iPad until the caret leaves the view → it follows again.
7. **Locked Mac** (⌃⌘Q): the loupe says "Taps are off while the Mac is
   locked."; taps and holds do nothing on the lock screen (nothing clicks
   the password box or the user picker).
8. **Password field** (Safari login, System Settings): "Taps are off in
   password fields."; a tap does nothing. Also with the iPad's guard off
   (send by hand), the Mac refuses (`secure`).
9. **Universal Control**: move the Mac's pointer onto another Mac/iPad:
   "Your Mac's pointer is on another device."; taps do nothing; the pointer
   isn't pulled back.
10. **Mid-drag safety:** start a drag, then lock the Mac from its keyboard
    → the button is released (no stuck selection drag after unlock). Start
    a drag and kill the iPad app → the Mac releases within 5 s.
11. **Free plan** (`PH_QA_FREE=1` or Unlock Pro off): the target chip opens
    the paywall; there's no loupe and nothing to tap.
12. Reduce Motion: the ripple is one ring that appears and goes.

## Compile risks (most likely first)

None of the SwiftUI, UIKit or AX code can be type-checked on Linux.

1. `FocusLoupeView`: the body grew (`displayed`, `availability`,
   `pointerLayers`, the fake branch). `.onChange(of: availability)` needs
   `LoupePointerAvailability: Equatable` (it is). If the type checker
   balks, split `content(size:)` into the fake and real branches.
2. `LoupeTouchSurface.dismantleUIView(_:coordinator:)` with a `Void`
   coordinator (`coordinator: ()`); if Xcode wants `Coordinator`, write
   `coordinator: Coordinator`.
3. `LoupePointerOverlay`: `TimelineView(.animation)` + `Canvas` with
   `context.fill(Path(_:), with: .color(…))`, `ForEach(Array(…enumerated()), id: \.offset)`.
4. `LoupePointerGlue`: `kAXFocusedWindowAttribute` / `kAXMainWindowAttribute`
   / `kAXSecureTextFieldSubrole` bridged as `String`; the `as!
   AXUIElement` / `as! AXValue` casts after the `CFGetTypeID` checks;
   `CGGetActiveDisplayList`'s inout count.
5. `LoupeQA.picture` (`static func … -> some View` with a `Canvas`) and
   `LoupeQA.recorder`.
6. `wirePointer`: the `@MainActor (PointAtRequest) async -> Void` closure
   capturing `session` and calling the `TrackpadSender` actor.

## Follow-ups

- A tap in a plain Terminal shell does nothing useful (no mouse
  reporting); the arrow joystick is the tool there. Could show a hint for
  terminals.
- The loupe's look-around is per open; it isn't remembered.
- `FocusLoupe.recommendedMirrorWidth` (sharper loupe) is still unwired
  (OT-12 follow-up); more relevant now that people aim taps at it.

Lane: READY TO MERGE
