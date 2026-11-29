# Lane: owner build 31, Type panel (owner31-typepanel)

Branch `claude/pixelhand-lane-owner31-typepanel`, from
`claude/pixelhand-integration` at `19f3a22` ("Record the owner's build 31
decisions"). It fixes the Type panel findings in `STATUS.md` "Owner
testing (build 31)": bugs 2, 4, 5, 7, 8, 9, 10, 11 and the numpad-field
suggestion. Bugs 1 (secure entry), 3 (Universal Control) and 6 (Send sheet
rotation) are not in this lane.

No protocol change (still 17). No Mac, `project.yml`, Info.plist or Loom
change. The new Core files and test file are picked up by the package.

**Secure entry.** `claude/pixelhand-lane-secure-entry` is fixing password
handling at the same time. This lane changes no secure-entry trait
(`isSecureTextEntry`, autocorrect, spell check, predictions, keyboard
learning) and no secure classification. The header chip only *reads* the
classification: it shows "Secure" when `LiveTextSync.readability ==
.secure` (`TypePanel.statusChip`, the `isSecure:` argument of
`TypeStatusChip.make`). If the secure lane adds its own signal (the lock
screen, unknown-while-locked), OR it into that one argument.

| # | Finding | Status | Fix | Files |
|---|---|---|---|---|
| 2 | Status over the field, first line clipped, placeholder overflow (P2) | Fixed (needs an iPad check) | Status in the header chip as a dot and a word, tap-to-explain popover and pointer tooltip; nothing over the field; one-line placeholder cut at the field's edge; fitting text starts at the top | Core `Input/TypeStatusChip.swift` (new); iOS `Keyboard/TypePanel.swift`, `Keyboard/LiveTypingField.swift`, `Keyboard/LiveTextSync.swift` |
| 4 | Compose with a hardware keyboard has no Send (P2) | Fixed | `(.keysOnly, .compose)` keeps +⏎ and Send | Core `Input/TypePanelLayout.swift` |
| 5 | Caret in blind mode; Mac's caret and selection in sync (P2) | Fixed (needs an iPad check) | Blind: `BlindCaretBuffer` (the field's caret follows arrows, joystick, ⌫, the numpad and taps; edits replayed relative to the Mac's caret); space-bar drag → arrows (`FloatingCaretStepper`). Sync: the Mac's caret and selection are drawn in the field when UIKit doesn't (`SyncedCaretMark`) | Core `Input/BlindCaretBuffer.swift` (new); iOS `Keyboard/LiveTypingField.swift`, `Keyboard/TypePanel.swift` |
| 7 | Latched and locked modifiers look the same (P3) | Fixed | Once: tinted with an accent outline. Locked: filled, small lock glyph | Core `ModifierChipLook`; iOS `TypePanel.swift` (`KeyCap`) |
| 8 | "Too long to send…" sticks in the chip (P3) | Fixed | A toast for 3.5 s, above the panel (below when it's at the top); the chip always names the app. The sync's note uses the same toast | Core `TypePanelToast`; iOS `TypePanel.swift`, `Clipboard/RemoteClipboard.swift` |
| 9 | Loupe covers the header and the mirror's status; lag (P3) | Fixed (needs an iPad check) | Keep-clear rects for the shell header and the mirror's status line; the loupe flips below or squeezes; caret steps pan at once (no 0.2 s ease) | Core `TypePanelGeometry.loupeFrame(panel:keepClear:)`, `FocusLoupe.easesPan`; iOS `Mirror/MirrorTileKeepOut.swift`, `Shell/PixelHandShell.swift`, `Mirror/MirrorPane.swift`, `Keyboard/FocusLoupeView.swift`, `Keyboard/TypePanel.swift` (host) |
| 10 | "Com…" and the placeholder under +⏎ (P3) | Fixed | Mode switch segments fixed size, layout priority; short Compose placeholder under 236 pt ("Type, then Send"); placeholder width-bound | Core `TypeMode.placeholder(fieldWidth:)`; iOS `TypePanel.swift` (`ModeSwitch`), `LiveTypingField.swift` |
| 11 | Shortcut hints without a hardware keyboard (P3) | Fixed | `\.showsShortcutHints` from `TypePanelModel.hardwareKeyboardAttached` (GameController's `GCKeyboard`); ⌘K and chip chords hidden without one; ⌘K stays registered, its button an icon-only `Label` titled "Ask" so the ⌘ menu keeps its name | Core `ShortcutHints`; iOS `DesignSystem/ContextChip.swift`, `Shell/MacsSidebar.swift`, `Shell/PixelHandShell.swift` |
| S | Numpad in a sync app: a one-line field | Done | `TypePanelLayout(liveLine:)`: a full-width one-line field row above the numpad in synced Live | Core `TypePanelLayout.swift`; iOS `TypePanel.swift` (host) |

## 2 · The status in the header chip

- **Chip.** `[icon] TextEdit 🔍 · ● Sync`: the app part is the zoom
  button as before (`ph.type.target`); the status part is its own button
  (`ph.type.sync`). Dot colours: mint (Sync), the glow (Sending), amber
  (Mac wins, the word amber too), dim ink (Blind), accent (Secure). The
  word is fixed size; the app's name truncates first. On a narrow panel
  (two-row header) row 1 shows `[icon] 🔍 ● Sync` and the name stays on
  row 2 beside Live │ Compose. Compose and the classic layout show no
  status.
- **Explain.** A tap opens a popover (`ph.type.sync.explain`) with
  `TypeStatusChip.explanation`: for Blind, the Mac's reason first ("Web
  text is off for Claude. Keys still go to Claude; the field shows only
  what you type here."). `.help` gives the same to a pointer.
- **Spoken.** The status button's label is still the badge's spoken label
  ("In sync with the Mac"), so the live-sync walks keep working; its value
  is the reason when blind or secure.
- **The field.** The SYNC / BLIND badge overlay and the note overlay are
  gone. The placeholder is neutral (`TypeMode.placeholder(fieldWidth:)`,
  never the blind reason), one line, bound to the frame layout guide with
  a trailing constraint (it had only leading and top constraints, so it
  ran as wide as its text until a resize re-laid it). `layoutSubviews`
  puts text that fits back at the top (the clipped first line).

## 4 · Send with a hardware keyboard

`TypePanelLayout.Spec.actions` gives `(.keysOnly, .compose)` the same
`[.sendReturn, .send]` as the on-screen case. Two old tests that asserted
"no action column" now assert +⏎ and Send (`TypePanelLayoutTests.hardware`,
`Build28FixTests` hardware test). The field keeps at least its minimum
width at every width and height (new test).

## 5 · The caret

**Blind Live** (`BlindCaretBuffer`, replaces the field's `committed`
string):
- The buffer is the text typed here since the field last started fresh,
  plus the Mac's caret (and a ⇧ selection) in it, in characters.
- Every chord the panel sends in blind Live goes through
  `LiveFieldRelay` to the field (`TypePanel.sendKeys` / `sendText`):
  ← → move the caret, ⇧← ⇧→ select, ⌫ ⌦ delete, the numpad's text
  inserts. A move the field can't follow (out of the text, ↑ ↓, ⌥ / ⌘
  arrows, Home, End, pages, Tab, Return, Escape, any letter chord) empties
  the field: the next thing typed lands at the Mac's caret, wherever that
  went. Nothing is replayed at a guessed place.
- Typing, autocorrect, dictation and taps go through `plan(to:selection:)`:
  arrows to the end of the changed run, a `TypingEdit` (Backspaces, text),
  arrows back to the field's caret; typing over a ⇧ selection sends just
  the text (or one ⌫). Of two ways to split the shared ends it picks fewer
  presses, then fewer deletions, then the caret-biased one. A seeded
  200-round fuzz replays every plan on a model of a macOS field.
- The steps go out in order in one task (`onBlindSteps`, replacing
  `onEdit`), behind the Return guard when an edit types a newline.
- ⌫ with the caret at the field's start (not only when it's empty) still
  deletes on the Mac.
- **Space-bar drag:** `beginFloatingCursor` / `updateFloatingCursor` /
  `endFloatingCursor` are overridden in blind Live only (synced Live and
  Compose call `super`). `FloatingCaretStepper` sends one ← → per 0.55 ×
  the font size sideways and one ↑ ↓ per line height, at most 24 per
  update, through `onKey` (so the field follows). UIKit's own caret is
  ignored during the drag and the buffer's is put back after it.

**Synced Live:** the reconciler already shows a ⇧-joystick selection
(`settleRaw` / `adoptMac`; new test `SyncedCaretMarkTests.joystickSelection`
checks it end to end). What was missing on screen is UIKit drawing it: a
text view draws its caret and selection only while it has the keyboard,
and with the joystick driving (or the numpad line, or the keyboard
dismissed) it didn't. `refreshCaretMark` draws the Mac's caret (2 pt
accent) or selection (accent 28 %) in a `CAShapeLayer` whenever the field
is synced and not first responder (`SyncedCaretMark`), refreshed on every
`showSynced`, focus change and layout.

## 7 · Modifiers

`ModifierChipLook`: off plain; once `.tint` plus a 1.5 pt accent outline
(`KeyCap.isOutlined`); locked `.lit` (filled) plus `PixelGlyphs.lock`
top-trailing (`KeyCap.isLocked`, which used to draw a ring that read like
the lit state). Spoken values unchanged ("Held for the next key",
"Locked").

## 8 · Toast

`RemoteClipboard.pasteStatusSerial` goes up whenever `pasteStatus` is set
(the same words twice still toast). The panel shows `TypePanelToast` for
3.5 s, as a capsule 8 pt above its top, or below it when the panel is
within 56 pt of the container's top (`toastBelow`, from the host). The
sync's note ("The Mac couldn't move its caret there…") shows in the same
place, amber, for the reconciler's 4 s (`ph.type.syncNote`, as before).

## 9 · Loupe

- New keep-out parts `.shellHeader` (the shell's header, `PixelHandShell.header`)
  and `.mirrorStatus` (the mirror pane's status strip), reported with
  `.loupeKeepClear(_:owner:)`, and read by the Type panel host with
  `MirrorTileKeepOut.frames(_:for:)`. The floating tile's `plan(for:)`
  doesn't read them (its rules are unchanged; with only these parts
  reported it gets the same empty plan as before).
- `loupeFrame(panel:keepClear:)`: above the panel when that's clear, else
  below, else squeezed (≥ 96 pt) between the panel and the nearest
  obstacle on either side; only when nothing is clear the old rule.
- Lag: the loupe eased every crop change by 0.2 s on top of the mirror's
  delay. Now only a jump elsewhere eases (`FocusLoupe.easesPan`); caret
  steps jump. The picture itself still comes from the mirror.

## 10 · Compose in a narrow panel

`ModeSwitch` segments are `.fixedSize()` with 10 pt sides (were 12), the
switch `.fixedSize()` and `layoutPriority(2)` against the chip / name.
Compose's placeholder shortens to "Type, then Send" when the field's text
area is under 236 pt; the placeholder label is width-bound and truncates
anyway.

## 11 · Shortcut hints

`PixelHandShell` sets `\.showsShortcutHints` from
`TypePanelModel.hardwareKeyboardAttached` (`GCKeyboard.coalesced`, which
also reports the Mac's keyboard under Universal Control). `ContextChip`
drops its chord and `AskShortcutButton` its "⌘K" without one. The
`.keyboardShortcut` stays, so ⌘K works and is in the ⌘ menu.

## Suggestion · the numpad's line

`TypePanelLayout(liveLine:)` (the host passes `session.liveText?.isSynced`):
with the numpad on in synced Live, a one-line field row the full inner
width sits above the arrows and the numpad (no Accept or Paste there).
Blind Live is unchanged (arrows and numpad only). The field doesn't take
the keyboard (numpad tab), so the Mac's caret is drawn by the caret mark.

## Tests (Linux)

- `swift test --package-path DeckHand/Core`: **1496 / 1496 pass** (275
  suites); 38 new in `Owner31TypePanelTests.swift` (8 suites), 2 updated
  (bug 4).
- `DeckHand/Scripts/linux-typecheck/run.sh`: **Build complete**, also with
  `DeckHandiOS/Keyboard/LiveTextSync.swift` added.
- `swiftc -parse` clean: `TypePanel.swift`, `LiveTypingField.swift`,
  `LiveTextSync.swift`, `FocusLoupeView.swift`, `MirrorTileKeepOut.swift`,
  `MirrorPane.swift`, `PixelHandShell.swift`, `MacsSidebar.swift`,
  `ContextChip.swift`, `RemoteClipboard.swift`, `PixelHandUITests.swift`.
- Loom: not touched, not run.

## UI walks

- `openSyncedLiveField`: the status (`ph.type.sync`) doesn't overlap the
  field and sits above it.
- `test30`: unchanged checks; `ph.type.syncNote` is now the toast.
- New `test34_TypePanelOwnerBuild31`: status clear of the field and its
  explain popover (bug 2); modifier once → locked → off with snapshots
  (bug 7); Compose has Send and +⏎ (bug 4; the simulator types from the
  Mac's keyboard, i.e. a hardware keyboard); the narrowest Compose panel:
  tab at least 70 pt wide, the field ends before +⏎ (bug 10); panel
  dragged to the top, loupe below it and clear of `ph.header.macPill`,
  `ph.header.more`, `ph.header.capture` (bug 9).
- New identifiers: `ph.type.sync.explain`, `ph.type.toast`.
  `ph.type.sync` moved from the field to the header chip (same label).

## iPad checks (iPad Air 11" M3, Mac with TextEdit and Claude)

1. **Bug 2.** Live in TextEdit: the chip reads "TextEdit · ● Sync", the
   field's text starts at the top, nothing over it. Claude: "Claude · ●
   Blind"; tap the status: the popover says "Web text is off for Claude…".
   Safari password field: "Secure". Type fast: Sending flashes; type on
   both: Mac wins (amber). Placeholder fits from the first show (no resize
   needed), portrait and landscape.
2. **Bug 4.** Hardware keyboard attached, Compose: +⏎ and SEND show; SEND
   sends, Return still sends.
3. **Bug 5, blind (Claude).** Type "hello world", tap ← three times: the
   field's caret moves to "wo|rld" and so does Claude's. Type "X": both
   read "hello woXrld". Space-bar drag left and right: Claude's caret
   moves character by character, the field's too while inside the text;
   drag past the start: the field empties, keep typing: the text lands at
   Claude's caret. Drag up/down: ↑ ↓ on the Mac. Joystick: the same.
   Tap in the middle of the field's text: Claude's caret goes there.
   Autocorrect a word mid-text: Claude shows the correction. ⇧ + ← ×3 then
   type: the selection is replaced on both.
4. **Bug 5, sync (TextEdit).** Hide the keyboard (or turn the numpad on),
   ⇧ + joystick: the selection shows in the field (accent tint), and the
   caret as a bar when nothing is selected. With the keyboard up, UIKit's
   own selection shows (no double tint).
5. **Bug 7.** Tap ⌘ once: tinted with an outline; twice: filled with a
   lock; three times: off.
6. **Bug 8.** Paste something over 64 KB: a toast above the panel, gone
   after about 3.5 s; the chip still names the app. Panel at the top: the
   toast shows under it.
7. **Bug 9.** Drag the panel to the top, tap the chip's magnifier: the
   loupe opens below the panel, the header (Mac name, buttons) and the
   mirror's status line stay visible. Panel low: the loupe above it as
   before. Move the caret: the picture follows without the trailing ease.
8. **Bug 10.** Narrowest panel (360 pt), Compose: "Live │ Compose" whole,
   placeholder "Type, then Send" ends before +⏎.
9. **Bug 11.** No keyboard: no "⌘K" in the header, no ⌘X / ⌘C on the
   chips. Attach a keyboard (or Universal Control from the Mac): both
   show; hold ⌘: "Ask ⌘K" is listed.
10. **Numpad line.** TextEdit, Live, numpad on: a one-line field shows the
    text around the caret; type digits on the numpad: they appear there.
    Claude (blind): no line, as before.

## Compile risks (most likely first)

None of the UIKit or SwiftUI changes are type-checked on Linux (only
parsed).

1. **`LiveTypingTextView` floating cursor overrides:**
   `override func beginFloatingCursor(at:)`, `updateFloatingCursor(at:)`,
   `endFloatingCursor()` with `super` calls. They're `UITextInput`
   optional methods that UIKit mirrors into `UITextView`; if the compiler
   says they don't override anything, drop `override` and the `super`
   calls are then the problem: replace them with nothing for synced Live
   (UIKit's own floating cursor would then be lost there, so prefer
   keeping `override`). Behaviour risk: if UIKit still moves the caret
   during a blind drag, the `floatingBlind` guard puts the buffer's back.
2. **`refreshCaretMark`**: `tintColor ?? .systemBlue` on an IUO (a warning
   at most), `selectionRects(for:).map(\.rect)`, called from
   `layoutSubviews` (if it ever loops layout, call it from
   `textViewDidChangeSelection` / `showSynced` only).
3. **`TypePanel`**: `.overlay(alignment: toastBelow ? .bottom : .top)` with
   `.alignmentGuide(toastBelow ? .bottom : .top) { d in … }` (ternaries of
   `Alignment` / `VerticalAlignment`); `.popover(isPresented:arrowEdge:)`
   with `.presentationCompactAdaptation(.popover)`; `@ViewBuilder` on
   `appPart` with a local `let label`; nested ternary for `KeyCap.Style`.
4. **`NSRange(start..<end, in: text)`** and `String.Index(utf16Offset:in:)`
   in `characterSelection`.
5. **`MacsSidebar.AskShortcutButton`**: `Label { Text("Ask") } icon: { PHGlyph… }
   .labelStyle(.iconOnly)` inside the button's `HStack`.
6. **`MirrorTileKeepOut`**: the new `NoKeepOutOwner` placeholder and
   `loupeKeepClear(_:owner:)` (an `AnyObject?` → `AnyObject` default).

## Merge notes

- **Secure-entry lane:** both lanes touch `LiveTypingField.swift`. This
  lane's hunks are the header comment, the representable's callbacks
  (`onBlindSteps`, `relay`), the class's stored properties, the
  placeholder constraints in `init` (right after the existing trait lines,
  which are untouched), `setMode`/`becameBlind` (`blind.reset()`), the new
  layout, caret-mark, blind-caret and floating-cursor sections, the blind
  branches of `textViewDidChange` / `textViewDidChangeSelection` and the
  `deleteBackward` condition. `syncStateChanged()` (where the keyboard
  traits are set) is untouched; if the secure lane rewrote the trait lines
  in `init`, take theirs and re-apply the placeholder block after them.
- `LiveTextSync.swift`: one new observable (`readability`), set in
  `receive(_ state:)` and cleared in `reset()`.
- `TypePanel.swift`: `SyncBadgeView` is no longer used by the panel (kept).

## Out-of-lane edits

- `Mirror/MirrorTileKeepOut.swift` (two new parts, `frames(_:for:)`,
  `loupeKeepClear`), `Mirror/MirrorPane.swift` (one modifier),
  `Shell/PixelHandShell.swift` (one modifier on the header, one
  environment value), `Shell/MacsSidebar.swift` (`AskShortcutButton`),
  `DesignSystem/ContextChip.swift` (chord), `Clipboard/RemoteClipboard.swift`
  (serial).
- `Core/Tests/PixelHandCoreTests/TypePanelLayoutTests.swift` and
  `Build28FixTests.swift`: one hardware-Compose expectation each (bug 4).
- `Product/Design/07-Polish-Spec.md`: §11 note and new §12.

Lane: READY TO MERGE
