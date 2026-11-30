# Lane: build 33 walk bugs, Type panel (b34-typepanel)

Branch `claude/pixelhand-lane-b34-typepanel`, from `claude/pixelhand-integration`
at `e6a4c1b` ("Add build 34 fix briefs"). Brief: `BRIEF-b34-typepanel.md`.
Protocol unchanged (**17**), fixtures not re-recorded. No Mac, `project.yml`,
Info.plist or Loom change. The new Core files and the new test file are
picked up by the package.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| B (P2): a tap at the start of the Live field lands on the second line (`test30`) | Fixed (needs a simulator walk) | **Cause.** `showSynced` called UIKit's `scrollRangeToVisible` for the Mac's caret. When `test30` opens Live, TextEdit's caret is at the end of the scratch document. That document wraps to more lines than the field shows (the iPhone's docked field is about 154 pt wide and 88 pt tall, so 3 lines show and the sentence takes about 4). So the field scrolled one line up. Nothing scrolled it back after the caret moved up: the build 31 "fits → top" fix in `layoutSubviews` only runs when the whole text fits. The walk's tap at the field's visible start (2, 14 pt) then hit line 2, "typing…". **Fix.** New Core `TextSyncFieldScroll`: the synced field shows its text from the top and scrolls only as far as the caret's line needs, by whole lines (no line half under the top edge). The field applies it (`settleSyncedScroll`) when the Mac's text or caret is shown, after each local caret move and typed change (on the next run loop, after UIKit's own caret scroll), when its size or text height changes, and at the end of a space-bar drag. It never applies it while the person scrolls or drags the space bar. `contentInsetAdjustmentBehavior = .never`, so no safe-area inset sits above the first line. **In `test30`:** the opening tap puts the caret on a visible line, the field goes back to the top, and the tap at the start lands at offset 0. Blind Live and Compose keep the old rule. The exact-content check in `test30` is unchanged. | Core `Input/TextSyncFieldScroll.swift` (new); iOS `Keyboard/LiveTypingField.swift` |
| E: Accept ⇥ display (iPad, `test29`) | Fixed in the app, with one cause unconfirmed; walk wait raised | **What I found.** The reconciler's after-keys path is sound, except for one bug. `localSelection` marked the raw flight `caretMoved` on *any* selection callback, including UIKit repeating the caret it already had. With that flag set, the Mac state that showed the Tab's text was held, not shown, until `rawQuiet` / `rawTimeout`. After a joystick arrow, the old caret was even sent back to the Mac, undoing the arrow. Now it counts only a changed selection. The new tests fail without the fix. **Second, likely in the walk:** `showSynced` dropped the Mac's text with no retry whenever the view had marked text the reconciler didn't know of. The reconciler holds states during a real composition, so this can only be other marked text. iOS inline (grey) predictions are the probable source: with a hardware keyboard, after "accept". Such a state was lost until the next one. Now it's kept (`deferredShow`) and shown as soon as the marked text is gone. Synced Live also turns inline predictions off (`inlinePredictionType = .no`): their grey text is not on the Mac, and the grey text Accept takes is the Mac app's own suggestion. The QuickType bar stays on (owner decision 2), so **please confirm with the owner.** **Walk.** `test29` now waits for SYNC (the typed text answered) before tapping Accept and waits up to 8 s, not 3. Its failure message gives the status, and it checks the Tab follows "accept". I can't tell from Linux which of these the iPad hit. If `test29` still fails, its message tells "late" (the status still Sending) from "never" (SYNC). | Core `Input/TextSyncReconciler.swift` (`localSelection`); iOS `Keyboard/LiveTypingField.swift`; `PixelHandUITests` `test29` |
| Gap from build33-fixes: no Live │ Compose switch without a header | Fixed | With no header (iPhone landscape with the keyboard up), the field's row now has a compact toggle (`ph.type.mode.toggle`). It is one accent capsule naming the mode (like the header switch's selected segment); a tap switches to the other mode. Core `TypePanelLayout.fieldRowColumns` places the row's controls in columns. When the field is two rows tall (the default), the toggle stacks under the grip, so the text loses no width (still three 44 pt columns: grip + toggle, target, close). In a one-row field it gets its own column. The view builds the row from those columns. VoiceOver: label "Mode", value "Live" / "Compose", hint "Switches to Compose. …". | Core `Input/TypePanelFieldRow.swift` (new); iOS `Keyboard/TypePanel.swift` (`fieldColumn`, `CompactModeSwitch`) |

## Linux results

- `swift test --package-path DeckHand/Core`: **1691 tests in 308 suites
  passed** (was 1675 in 305). The 16 new tests are in `B34TypePanelTests.swift`:
  - "B: the synced Live field shows its text from the top" (7);
  - "E: what keys did on the Mac shows in the synced field" (5), which fail
    on the old `localSelection`;
  - "No header: the field's row has a compact Live │ Compose toggle" (4).
- `DeckHand/Scripts/linux-typecheck/run.sh DeckHandiOS/Keyboard/LiveTextSync.swift`:
  **Build complete**.
- `swiftc -parse` passes on `LiveTypingField.swift`, `TypePanel.swift` and
  `PixelHandUITests.swift`. The UI tests' braces balance (561 / 561), and
  their 53 test names are unique.
- Loom: not touched, not run.

## Re-check steps

Live sync walks need `PH_QA_LIVE_SYNC=1` and the TextEdit scratch document
in front on the Mac, with the owner's OK.

**iPad Pro 11" simulator.** Do each step in portrait, in landscape, and in
a Stage Manager window dragged down to iPhone width:

1. **B.** Open Live on TextEdit's scratch document. Make it wrap to more
   lines than the field shows: in the narrow window, or with a sentence
   added.
   - The field shows the first line at the top; nothing is cut at the top
     edge.
   - Tap mid-text: the caret goes there and the field settles at the top.
   - Tap the field's top-left and type "X": it lands at the very start, on
     both devices.
   - Put the Mac's caret at the end (click there on the Mac): the field
     scrolls just enough to show the last line, by a whole line.
   - Scroll the field by hand: it stays where you put it until the next
     change.
   - Run `test30`: it must pass its exact-content check.
2. **E.** In TextEdit, type in Live, then tap ⇥ ACCEPT: the tab shows in
   the field within a second. Press the joystick ←: the field's caret moves
   one character and stays there; it doesn't jump back after 0.6 s. With a
   hardware keyboard there are no grey inline predictions in synced Live,
   and the suggestion bar still shows. Run `test29`.
3. **Toggle.** The iPad always has room for a header, so there's no toggle
   (and `test53` checks there isn't one beside the header's switch).

**iPhone 17 Pro simulator, landscape**, with I/O › Keyboard › Connect
Hardware Keyboard **off**, so the on-screen keyboard shows:

4. Open the Type panel: no header. The field's row shows the grip, a
   "Live" capsule under it, the app chip and close.
   - Tap "Live": it reads "Compose", and +⏎ and Send replace Accept and
     Paste.
   - Tap again: "Live" and ⇥ ACCEPT are back.
   - Run `test53`, and `test50` (its `ensureLiveMode()` now uses the
     toggle when there's no header).

**Mac:** nothing changed.

## PixelHandUITests changes

- `test29`: waits for SYNC before Accept, waits 8 s (was 3), names the
  status on failure, and checks "accept" + Tab in the field.
- `test30`: unchanged; its exact-content check is kept.
- New `test53_HeaderlessModeToggle`. It needs the on-screen keyboard; with
  a header it checks the toggle isn't shown and records SKIPPED.
- Helpers: `ensureLiveMode()` and `typePanelModeName()` also read the
  compact toggle (used by `test22`, `test34`, `test50`).
- New ID: `ph.type.mode.toggle`. The existing `ph.type.mode.live` /
  `.compose` (header) and the other `ph.type.*` IDs are unchanged.
- `test54` and `test55` are unused.

## Compile risks (most likely first)

None of the UIKit or SwiftUI changes are type-checked on Linux (only
parsed).

1. **`TypePanel.fieldColumn`:**
   - `let columns = …; let leading = Array(columns.dropLast().enumerated()); return HStack { ForEach(leading, id: \.offset) { item in … } … }`.
     If `ForEach` over the tuple array won't type-check, use
     `ForEach(0..<max(0, columns.count - 1), id: \.self) { fieldRowColumn(columns[$0]) }`.
   - The `@ViewBuilder` `fieldRowControl` `switch` returns four different
     view types.
2. **`LiveTypingTextView.layoutSubviews`:** `scrollPlannedFor?.bounds != sizes.bounds`
   compares an optional `CGSize` and an optional tuple member with
   non-optionals. Behaviour risk: `settleSyncedScroll()` calls `setContentOffset`
   and `sizeThatFits` from `layoutSubviews`. The sizes are recorded first,
   so it shouldn't loop. If it ever does, call it from `showSynced` and the
   delegate methods only.
3. **`inlinePredictionType = synced ? .no : .default`** in `syncStateChanged`.
   It's iOS 17+, already used unguarded in `applySecureTraits`.
4. **`CompactModeSwitch`:** `mode = mode.other` on a `@Binding` (Core's new
   `TypeMode.other`).
5. `caretRect(for:)`, `selectedTextRange?.end` and `contentInsetAdjustmentBehavior = .never`
   are standard UIKit.

## Out-of-lane edits

- `PixelHandUITests.swift`: the shared helpers `ensureLiveMode()` and
  `typePanelModeName()` (build33-fixes) learned the compact toggle. This
  is only an addition: with a header they behave as before.
- Nothing else outside `DeckHandiOS/Keyboard/**`, Core `Input/**` and the
  named tests.

## Notes for the coordinator

- **Owner decision to confirm:** synced Live now has no *inline* (grey)
  predictions. The suggestion bar is still on.
- If `test29` still fails on the iPad after this, the Mac's Tab → textState
  latency is next. `FocusTextSync.inOrder` waits behind any running edit
  job. Its `DeckHandLog` lines with revisions would show whether a state
  went out after the Tab.

Lane: READY TO MERGE
