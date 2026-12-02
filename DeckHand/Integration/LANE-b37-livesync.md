# Lane b37-livesync: live sync and the Type panel (build 36 walk bugs)

Branch `claude/pixelhand-lane-b37-livesync`, from `claude/pixelhand-integration`
at `536ea04`. Protocol unchanged (19). UI test range: test66–test68 (test66 used).

## Summary

| ID | Status | Note | Files |
|---|---|---|---|
| 1. Mac → iPad sync (`test28`, P2) | **Partly** | No change since build 33 alters how the Mac reads TextEdit or how the iPad applies a state with nothing local, so the build 36 failure isn't explained by a code diff alone (see "Item 1" below). Fixed what could hold the Mac's text back: the reconciler kept `composing` set when marked text vanished with no text change, and held every Mac state until the next text change; the text observer lost its app-activation observer from the second Live session on. Both have Core tests that fail without the fix. Added logs on both sides, and the walk now says whether TextEdit was in front and hands the QA script a ready file. | Core `TextSyncReconciler.swift`, `TextSyncObserverPlan.swift`; `DeckHandMac/FocusTextObserver.swift`, `FocusTextSync.swift`; `DeckHandiOS/Keyboard/LiveTextSync.swift`; `test28` |
| 2. Bug B, tap at the field's start (`test30`, P2) | **Fixed** | Cause: the field opened scrolled to the Mac's caret. The walk's document wraps to five lines in a 154 pt field (iPhone, or an iPad panel left at its narrowest), and the 88 pt field shows three lines. With the Mac's caret at the end, b34's plan scrolled down to show the caret's line. The visible start was then line 2, so a tap there landed after "Pixel Hand QA ". Now a field the Mac's text has just been shown in shows from the top. It follows the caret once the caret is the person's (a tap, typing, the space bar, keys, the joystick) or once the Mac's text changes. Checked and not the cause: `textContainerInset` (10 pt), `contentInsetAdjustmentBehavior = .never`, the placeholder (a `UILabel`, not interactive, pinned to the frame guide), the caret mark (a `CAShapeLayer`, takes no touches). `test30`'s exact-content check is unchanged. New walk: `test66`. | Core `TextSyncFieldScroll.swift` (`TextSyncScrollFollow`, `line(atViewY:)`); `LiveTextSync.swift`, `LiveTypingField.swift`; `test66` |
| 3. `test29`, iPad "No text field" | **Fixed (walk)** | "No text field" is the badge's value: the Mac reported `noField` when Live opened. The field's ID hasn't changed (`ph.type.field`), and the walk already waits for the Mac's state before it types. So the Mac had no focused text field: TextEdit wasn't key, or another app was in front (on the iPhone run it was Claude). The walk now waits up to 15 s on "No text field". It reads the Type panel's target chip ("Typing into …") and fails with "TextEdit isn't in front on the Mac: the target chip says …", so setup reads as setup. | `openSyncedLiveField` |
| 4. `test22`, iPhone resize and the loupe | **Partly** | **Resize:** the iPhone panel uses the same corner handles and the same height rules as the iPad. Portrait resizes (312 pt, up to the room or 424). Landscape can't be taller: with the keyboard or the dock up, the room above them is about the panel's height (build 36: 208 → 208 pt). The handle now says so ("…, at most N tall"), and the walk skips the taller drag when the panel already fills the room. **Loupe:** when it can't sit clear of the panel (iPhone landscape), it covered the panel's top: the target chip, which closes it, and Close. Now it overlaps the panel's body below that band (the header, or without one the field's row), at most 96 pt tall. | Core `TypePanelGeometry.swift` (`loupeFrame(controlsHeight:)`), `TypePanelLayout.swift` (`controlsBandHeight`); `TypePanel.swift`; `test22` |

## Item 1 in detail (`test28`)

I read every change since build 33 (`git log 12c69d3..HEAD`) to the Mac's
`Focus*`, the iPad's `Keyboard/`, Core `Input/` and `System/TextSyncPolicy`,
and the perf lane's Mac changes:

- **Perf:**
  - `FocusTextSync.edit` gained a signpost.
  - `ContextObserver` now attaches only while a remote is connected. It's separate from the text observer.
  - `InputInjector` caches the Accessibility check.

  None of these touches reading or sending text states.
- **live-sync-web:** `look` takes the web path only for `AXWebArea` content or Electron apps. TextEdit's `NSTextView` still takes the native path, and `TextSyncPolicy.readability` returns `.yes` for it as before.
- **b34-typepanel:**
  - `localSelection` no longer counts a repeated caret as a move while keys are out. That only matters with keys out.
  - `showSynced` puts off the Mac's text while marked text is up, and shows it at the next text or caret change. Before, it dropped it.

  Neither drops a state when nothing is local.

The safety-net poll (`FocusTracker` → `pollTick`, 4–8 reads a second) reads
the field whatever the notifications do. So, as written, a change in
TextEdit's text reaches the iPad, and a state with nothing local shows
(Core test "Nothing local: a Mac change after a tap's caret shows").

What could still hold the text back, now fixed:
1. **A composition nobody ended.** The reconciler holds the Mac's states while the field composes (marked text). Marked text that goes away with no text change never cleared `composing`, so every later Mac state was held. The next caret report now ends it, because the view reports a caret only with no marked text up. Test: "Marked text dismissed without a text change…" fails without the fix.
2. **The text observer after the first session.** `stop()` removed the app-activation observer. `start()` added it back only when it created the thread, so from the second Live session on (every walk relaunches the remote) nothing moved the `AXObserver` when the front app changed. Reads still came from the front-app report and the poll. Core's `TextSyncObserverPlan` now re-registers it on every start. Test: "Stop then start again…".

**Most likely reading of build 36:** TextEdit wasn't in front, or the marker wasn't typed while the walk waited:
- `test29` on the same run says "No text field" on the iPad and "Claude was in front" on the iPhone.
- The failure message doesn't say whether the field changed at all.

Both are now visible:
- the walk names the Mac's front app from the target chip;
- it says whether the field didn't change at all or changed without the marker;
- `PH_QA_LIVE_SYNC_READY=<path>` tells the script exactly when to type.

**If it fails again, the logs say which side** (debug level, no text, only
revisions, sizes and reasons):
- **Mac:** `Focus text: sent textState field … rev … len … window … sel …` for every state sent. Run `log stream --level debug --predicate 'subsystem == "com.widgetsflow.pixelhand" AND category == "context"'`.
- **iPad:** `Live text: textState … → shown | held: composing | held: paused | held: edit in flight | held: keys out | no change`. Run `xcrun simctl spawn booted log stream --level debug --predicate 'subsystem == "com.widgetsflow.pixelhand" AND category == "input"'`.

A Mac line after the marker with no iPad line means the state was lost in
transit. An iPad "held: …" line names what held it. No Mac line means the
Mac never saw TextEdit change.

## Linux results

- `swift test --package-path DeckHand/Core`: **1872 / 1872 pass** (349 suites).
  - That's 14 new tests in `B37LiveSyncTests.swift` (4 suites).
  - The two composition tests fail with the reconciler fix taken out (checked).
- `DeckHand/Scripts/linux-typecheck/run.sh`: passes, and also with `DeckHandiOS/Keyboard/LiveTextSync.swift DeckHandiOS/Keyboard/QAFakeWebMac.swift` added.
- `swiftc -parse PixelHandUITests.swift`: OK. Braces balance. 60 test functions, all names unique.

## Walks the Mac should run (build 37)

With the Mac free and unlocked, scratch TextEdit in front with its document
clicked into, and nothing else taking the front:

1. **`test28`**:
   - `PH_QA_LIVE_SYNC=1`, `PH_QA_LIVE_SYNC_READY=/tmp/ph-ready`;
   - the script waits for that file, then types its contents (the marker) into TextEdit;
   - stream both logs above while it runs.
2. **`test29`**: `PH_QA_LIVE_SYNC=1`.
3. **`test30`**: `PH_QA_LIVE_SYNC=1` and `PH_QA_LIVE_SYNC_OUT`; compare with TextEdit's text.
4. **`test66`** (new): `PH_QA_LIVE_SYNC=1`. Reset the scratch document after it.
5. **`test22`** on the iPhone 17 Pro and the iPad Pro 11", portrait and landscape.
6. **`test61`**: the loupe's tap and drag. Its frame rule changed where it must overlap the panel.
7. **`test53`**: the headerless field row, which is the loupe's controls band without a header.
8. **`test31`** last: secure entry. `LiveTypingField` changed.

## Re-check by hand

**iPad Pro 11" simulator, in portrait, landscape and a Stage Manager window dragged down to iPhone width:**
- **Wrapped document:** TextEdit holds a document long enough to wrap past three lines in the field, with the Mac's caret at its end.
  1. Open Live. The field shows the document's first line at the top.
  2. Tap the field's top-left and type "X". It lands first on the Mac.
  3. Type on and arrow down past the field's last line. The field follows the caret.
- **Mac → iPad:** with Live open and focused, type in TextEdit. The field shows it within a moment, in each size.
- **Loupe in the narrow window:**
  1. Open the loupe with the target chip.
  2. Shrink the Stage Manager window until the loupe can't fit above or below the panel. It overlaps the panel under the header, and never the chip or Close.
  3. The chip closes it.
- **Resize:** drag the corner down where there's room. The panel grows. The handle's VoiceOver value ends "at most N tall".

**iPhone 17 Pro:**
- In portrait the corner drag makes the panel taller.
- In landscape it doesn't: the panel already fills the room. The handle says so.
- With the loupe open in landscape, the chip and Close are hittable.

**Mac:** run `test28` twice in a row (two Live sessions). Between them, switch TextEdit ↔ Notes once. Live follows the switch, and the context log shows `Focus text: sent …` for each.

## PixelHandUITests changes

- **`openSyncedLiveField`** (used by `test28`–`30` and `test66`):
  - waits up to 10 s more when the badge says "No text field";
  - fails with the Mac's front app from `ph.type.target`;
  - checks the front app is `PH_QA_LIVE_SYNC_APP` (default TextEdit);
  - adds the new environment variables to its doc comment.
- **`test28`:**
  - writes the marker to `PH_QA_LIVE_SYNC_READY` before waiting;
  - its failure says whether the field changed at all;
  - checks the front app afterwards.
- **`test22`:** reads "at most N tall" from `ph.type.resize.trailing`'s value. It skips the taller assertions, with an activity, when the panel already fills the room. The loupe assertions are unchanged.
- **New `test66_LiveSyncWrappedFirstLineTap`.**
- **New helpers:** `macFrontCaption`, `macFrontNote`, `checkMacFront`, `resizeTallest`, `cardFrame`.
- **IDs:** no new IDs. Existing `ph.<area>.<name>` IDs are untouched. The resize handles' accessibility value gains ", at most N tall".

## Compile risks, most likely first

1. **`LiveTextSync.receive`:** an `if`-expression inside a `contains` closure (`if case .show = $0 { true } else { false }`), and `Logger` interpolation with `privacy:`. I added `import os` to the file.
2. **`FocusTextObserver.start/stop`:** `switch` over `TextSyncObserverPlan.Step` with the old bodies moved into cases. `plan` is a stored `var` on an `@unchecked Sendable` class, used only from the main actor (as `activationToken` already was).
3. **`TypePanel.swift`:**
   - `layout.controlsBandHeight` inside the `GeometryReader` closure (`layout` is defined at its top);
   - the new `tallest(geometry:width:)` method on `TypePanelHost`.
4. **`LiveTypingField.settleSyncedScroll`:** reads `sync?.scrollFollow.followsCaret` (an `@ObservationIgnored private(set) var`).
5. **UI tests:** `Double(Substring)` in `resizeTallest`.

## Out-of-lane edits

None. Every file is in the lane's list:
- `DeckHandiOS/Keyboard/**`;
- `DeckHandMac/Focus*`;
- Core `Input/` (`TextSync*`, `TypePanel*`);
- `test22`, `test28`, `openSyncedLiveField` (shared by `test28`–`30`) and `test66` in the UI tests.

Lane: READY TO MERGE
