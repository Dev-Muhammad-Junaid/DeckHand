# Lane b38-sync: live sync, mirror rate and Loom test timing (build 37 findings)

Branch `claude/pixelhand-lane-b38-sync`, from `claude/pixelhand-integration`
at `dba754a`. Brief: `BRIEF-b38-sync.md`. **Protocol unchanged (19)**, no
fixtures re-recorded. UI test range test80–test83: none used (no new walks;
the named walks were changed instead).

None of this ran on a simulator or a Mac from this lane (Linux only). Where a
cause is marked "likely", it comes from the code and the build 37 notes, not
from a device. The re-check steps say how to confirm each one.

The visual guide's 57 findings are all in `b38-shell`'s or `b38-surfaces`'
areas (the Type panel rows VG-035…038 are the panel's chrome, not sync), so
this lane has no VG rows.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1. Bug B on iPad: a tap at the Live field's start doesn't move the caret (`test30`, `test66`) | Fixed (safety net; cause likely in UIKit's tap on iPad) | **What the walks show.** The edit goes out as the difference between the Mac's text and the field's (`TextSyncReconciler.sendEdit`), so "pixel hand" landing at the old caret means **the iPad field's own caret** was still there when it was typed. The tap didn't move it, or something moved it back. **Ruled out.** The hardware-keyboard path: `pressesBegan` takes only arrows, Esc, Tab, Home/End, Page keys and ⌘/⌃ chords; letters go to UIKit as text. The reconciler snapping back: a `textSelect` the Mac places is confirmed by its next state (`pendingSelect`), and a Mac state with the old caret only wins after 0.5 s with the Mac's text unchanged. The iPhone passes on the same reconciler. **Fix.** The field no longer depends on UIKit's tap alone. A watch-only tap recogniser (simultaneous, cancels and delays nothing) records the selection at touch-down. 50 ms after the tap, it compares the caret with the tapped spot, using Core's `TextSyncTapPlacement`: (a) if UIKit left the caret where it was and the tap was elsewhere, the caret goes to the tap; (b) if UIKit put it on another line than the one tapped (the first wrapped line), it also goes to the tap. A selection (double tap, handles), or a caret UIKit moved on the tapped line (a word end, the iPhone path), stands. The correction goes through `textViewDidChangeSelection`, so the Mac's caret follows, and it logs `Live text: tap at N (line L); UIKit left the caret at M …, placed it` (offsets only). | Core `Input/TextSyncTapPlacement.swift` (new); iOS `Keyboard/LiveTypingField.swift` |
| 2. `test29` on iPhone: never back to SYNC ("Typing blind"), no Tab | Fixed (real race found; the iPhone trigger is likely) | **Real path, both devices.** `watchFocus(on:wantsText:)` went out as a separate `Task` per change (`updateFocusWatch`). LiveTextSync's own outbox exists because such tasks can overtake each other (build 29 bug 9). Suppose Live leaves the screen and comes straight back: the panel's view disappears and appears in a layout pass (on iPhone, the keyboard's bar changing height as text is typed is the likely trigger), or Live → Compose → Live. Then "on" can reach the Mac before "off". The Mac then stops sending text while the field waits for it: **BLIND until Live is closed and reopened**. That is the walk's message. Separately, "off" reset the field at once: BLIND, and the unanswered "accept" edit was dropped, so no Tab could follow it. **Fix.** (a) `watchFocus` messages go out through one ordered chain (`focusWatchChain`). (b) Core's new `LiveTextWatchGate`: "not wanted" takes effect only after 0.4 s with nothing wanting Live again. A blip keeps the Mac's watch and the field's synced state, with nothing lost and no BLIND flash. **Walk.** It waits 10 s (was 5) for SYNC after typing. A failure now names the badge's reason, the field's text and the Mac's front app (`macFrontNote`), so setup (TextEdit not in front) reads as setup. | Core `Input/LiveTextWatchGate.swift` (new); iOS `Control/ControlSessionModel.swift`, `Control/ControlSessionModel+MacSystem.swift`; `test29` |
| 3. Perf P2: live-sync round trip p95 ≈ 130 ms (budget 120); Mac `liveSync.apply` p50 90 ms | Fixed (needs the Mac to re-measure) | **Where the 90 ms went.** Most of it was fixed waits, not reads. (1) Before checking each edit, the Mac read until two reads **25 ms apart** agreed, even when it had posted nothing since the field last settled. (2) After typing, it polled for the text **every 25 ms**. Typing lands in a few ms, so the first poll was mostly waiting. (3) It then read the field **again** to answer, right after the read that saw the typing land. **Fix** (Core `TextSyncReadPacing`, applied in `FocusTextSync`): (1) `InputInjector` now counts every key, chord and click it posts (`textInputPostSerial`, `lastTextInputPostAt`). When nothing was posted since the field last settled (a stable read, or typing seen landing), or the last post is over 200 ms old, **one read** is enough. Otherwise it reads until stable as before (keys from `inOrder`, arrows from caret placement). (2) Landed polls come at 3, 5, 8 and 12 ms, then every 25 ms, for at least the same 500 ms in all. (3) The read that saw the typing land is the state the answer follows. It's the one already published to every watcher; if a racing read published a newer one, the Mac reads again. **Guarantees kept:** nothing is typed while posted keys may still be landing; caret placement is still confirmed by a read; the `textState` still goes out before the `textEditResult`. **Expected:** about 35–50 ms off a typical edit (a 25 ms wait, roughly 15–20 ms of landed polling, and one read). **Signposts:** `liveSync.apply` is unchanged. `liveSync.read` (declared but never emitted) now wraps every Accessibility read, so the Mac can see reads per edit. | Core `Input/TextSyncReadPacing.swift` (new); Mac `FocusTextSync.swift`, `InputInjector.swift` |
| 4. Perf P2: the mirror ran at 15 fps | Fixed (all three possible causes handled; the Mac logs say which it was) | **Not the setting's default:** it was 20 fps (`.standard`), never 15. A 15 fps request needed the user (or a remembered Mac) to have picked it, or the **away policy**. **Away on loopback:** loopback is never "away" by link, but a slow smoothed round trip is. The smoothed value *starts at the first sample*, and the first ping goes out at connect while the app is busy launching. One slow pong at or above 120 ms latched "away" (15 fps), and it took about 8 pings (16 s) to leave. **Most likely of all: refresh rounding on the Mac.** `SCStreamConfiguration.minimumFrameInterval` was exactly 1/fps. Frames come on the display's refresh (16.7 ms at 60 Hz), so at 20 fps the third refresh (50.0 ms) lands a hair under 1/20 s about half the time, and the capture waits for the fourth: **66.7 ms, 15 fps**. That is the trace's 67 ms interval exactly. **Fixes:** (a) the default is **30 fps**. The old 20 fps default is raised once on each device, in Settings and in every remembered Mac's mirror memory; any other choice (15, or 30) is kept. (b) The capture interval has 10 % slack (`MirrorCapturePacing`: 30 fps → 30 ms, 20 → 45 ms), so the refresh at 1/fps is kept and never the one before it, at 60 Hz and 120 Hz. (c) `AwayQualityPolicy`: loopback is never away (a long round trip there is CPU load, and fewer frames don't help), and a slow round trip counts only after 3 samples. **Budget:** the Mac's mirror CPU was 12.3 % average (23 % max) at 15 fps against 25 %. At 30 fps the capture and encode roughly double, so the max may cross 25 % under walk load. Measure it (see the re-check steps); if it does, set `MirrorFrameRateDefault.fps` back to 20, and the pacing fix still gives 20 delivered instead of 15. | Core `Mirror/MirrorFramePacing.swift` (new), `Network/AwayQualityPolicy.swift`; Mac `MirrorStreamService.swift`; iOS `DeckHandSettings.swift`, `Macs/MacSwitcher.swift`, `Settings/DeckHandSettings+Mirror.swift` (comment) |
| 5. Loom test timing (`LoomStoreOverlayTests.swift:17`, `LoomTransferEngineTests.swift:448`) | Fixed (test-only) | **Overlay:** `store.start()` and the merged-snapshot wait used 5 s bounds. Both now use the suites' shared step bound, `loomKitTestStepTimeout` (20 s), and stay inside the suite's 1-minute limit. **Transfer engine:** `pendingDataStreamTimeout` was 50 ms, and the helper polled every 10 ms for at most 1 s. Under load, the unmatched stream could arrive and expire between polls (or arrive after 1 s), so `== 1` was never seen. The stream now stays pending for 2 s (still far below the 10 s default, so the test still proves expiry), and `waitUntil` waits up to 10 s (it only matters when a test fails). No source changes, and no product names in code, comments or the commit (`Widen two timing-sensitive test waits for loaded hosts`). | `Tests/LoomKitTests/LoomStoreOverlayTests.swift`, `Tests/LoomTests/LoomTransferEngineTests.swift` |
| 6. QA: `test19` leaves Mission Control open | Fixed (walk) | After tapping Run, the walk sets a `defer` that calls the new `closeMacMissionControl()`. It opens the Type panel and taps `ph.type.key.escape`. If that key isn't hittable, it focuses the field and sends a hardware Escape, which Live forwards. Then it closes the panel. If the panel can't open, it fails, saying Mission Control may still be open. The QA script's own Escape before each Mac group can stay. | `test19`; new helper `closeMacMissionControl` |

P3s: none in this lane's scope.

## Linux results

- `swift test --package-path DeckHand/Core`: **1916 / 1916 pass** (356 suites; was 1889 / 351).
  - New `B38SyncTests.swift`, 27 tests in 5 suites: frame-rate default and migration, capture pacing (including "exactly 1/fps at 60 Hz delivers 15 fps", the build 37 trace), away on loopback and at the start, read pacing, the watch gate, and tap placement.
  - `RemoteAccessTests` changes:
    - "A long round trip is away…" gets one warm-up sample, because the policy now needs 3 samples.
    - "A slow round trip on a tunnel…" feeds 3 slow samples.
  - Swift Testing only; `PixelHandCore.TextRange` is written in full; no memberwise initialisers of app types are called.
- `DeckHand/Scripts/linux-typecheck/run.sh`: **Build complete**. `FocusTextSync.swift` is in its default list. The stub `InputInjector` gained `textInputPostSerial` and `lastTextInputPostAt`.
- `swiftc -parse` passes on every changed app file: `InputInjector`, `MirrorStreamService`, `LiveTypingField`, `ControlSessionModel`, `ControlSessionModel+MacSystem`, `DeckHandSettings`, `MacSwitcher`, `DeckHandSettings+Mirror`. It also passes on the two Loom test files and `PixelHandUITests.swift`.
- UI tests: braces balance (734 / 734); no new test functions.
- The Loom package needs Apple's Network framework, so it doesn't build on Linux. The two Loom test edits were parse-checked only. The Mac should run the loop below.

## Re-check steps

### iPad Pro 11" simulator: portrait, landscape, and a Stage Manager window dragged down to iPhone width

Use TextEdit in front on the Mac with a scratch document long enough to wrap past the field's lines.

1. **Bug B (item 1).**
   1. Open Live and tap the field's middle. Then tap at the field's very start (top-left, on the first line) and type "X". It lands first on the Mac and in the field.
   2. Tap mid-word on the first line. The caret goes to that word's end, as iOS does; this is UIKit's own placement, and it stands.
   3. Double-tap a word: it's selected, and the selection isn't collapsed.
   4. In the iPad log (category `input`), a line `Live text: tap at 0 (line 0); UIKit left the caret at …` means the safety net did the work. Its absence means UIKit placed the caret itself.
2. **Item 2.**
   1. Open Live, type a word, and switch Live → Compose → Live quickly (under half a second). The badge stays SYNC (no BLIND flash) and the word is on the Mac.
   2. Close the panel and wait a second. The Mac's context log says `Focus text: sync stopped`.
   3. Open it again: SYNC within a moment.
3. **Mirror (item 4).**
   1. Open the Screen on a fresh install: Settings › Screen › Frame rate reads **30 fps**.
   2. On an install that had 20 fps, after the update it reads 30. One that had 15 keeps 15.
   3. On the Mac, `log stream --predicate 'subsystem == "com.widgetsflow.pixelhand"'` shows `Mirror stream started (30 fps, …)`.
   4. The iPad's connection log shows no `Mirror quality: away` on loopback.

### iPhone 17 Pro

- The same as items 1–2. Item 2 is the one that failed here: type "accept" in Live and watch the badge. It may go SENDING, then must come back to SYNC.

### Mac

1. **Item 3.** Record with `xctrace record --template Logging --attach <Mac app>` during `test29`/`test30` (as in Part B).
   - `liveSync.apply` p50 should drop from about 90 ms to roughly 40–55 ms.
   - `liveSync.read` shows the reads per edit: typically 2–3, against 4–5 before.
   - `liveSync.roundTrip` p95 should be under 120 ms.
2. **Item 4.** Mirror walks at 30 fps:
   - capture interval about 33 ms (`mirror.capture` events);
   - the Mac's mirror CPU average and max: budget < 25 % of one core.
   - If the max is over budget, report it: the default can go back to 20 (one constant), and pacing still delivers 20, not 15.
   - To tell which cause it was in build 37, look for `Mirror stream started (20 fps` with a 67 ms interval (refresh rounding) against `Mirror quality: away` on the iPad (away cap).
3. **Item 5.** The `LANE-loom-flaky.md` "Mac command" loop, with simulator walks running at the same time (loaded CPU). Expected: dedup 200 / 200, LoomKit 50 / 50, full package 5 / 5.

## Walks the Mac should run

Mac unlocked and awake. TextEdit in front with a scratch document clicked into, and nothing else taking the front. Both devices unless noted.

1. **`test19`** (it now closes Mission Control itself). Run **`test28` right after it** to prove the next Mac walk types into TextEdit, not Mission Control. Skip the script's Escape for this one pair.
2. **`test29`**, `PH_QA_LIVE_SYNC=1`. On the **iPhone, three times in a row** (it was flaky or real there), and once on the iPad.
3. **`test30`**, `PH_QA_LIVE_SYNC=1` and `PH_QA_LIVE_SYNC_OUT`; compare with TextEdit. iPad portrait and landscape, and the iPhone.
4. **`test66`**, `PH_QA_LIVE_SYNC=1`; reset the scratch document after it. Same devices as `test30`.
5. **`test28`** with `PH_QA_LIVE_SYNC_READY` (regression: the watch gate and the read pacing).
6. **`test22`, `test61`, `test53`**: the field gained a tap recogniser, so check the loupe's taps and the panel's resize still work.
7. **Mirror:** any walk that opens the Screen (`test06` or `test14`), with the Part B CPU sampling.
8. **`test31` last** (secure entry: `LiveTypingField` changed).

## PixelHandUITests changes

- **`test19`:** a `defer { closeMacMissionControl() }` after Run.
- **New helper `closeMacMissionControl()`:** uses `ph.type.key.escape` if it's hittable, else `ph.type.field` with a hardware Escape; then `ph.type.close`.
- **`test29`:** waits up to 10 s for SYNC after typing (was 5 s). The failure message adds the badge's value (the reason), the field's text and `macFrontNote()`. A `tab-accept-not-synced` snapshot is taken on failure.
- **IDs:** no new or changed IDs. Every `ph.<area>.<name>` stays as it was.
- `swiftc -parse` passes; braces balance; no new test names.

## Compile risks, most likely first

1. **`LiveTypingField.swift`:**
   - the tap watch: `UITapGestureRecognizer()` set up in `init` after `super.init`, and `addTarget(self, action: #selector(tapWatched(_:)))` on an `@objc private` method;
   - the new `LiveFieldTapWatchDelegate: NSObject, UIGestureRecognizerDelegate` and its `fileprivate` call back into the view;
   - `offset(from:to:)` and `closestPosition(to:)`;
   - a `Logger` interpolation with `privacy: .public` (`import os` added);
   - an explicit call to `textViewDidChangeSelection(self)`.
2. **`FocusTextSync.swift`:**
   - `ContinuousClock.now - $0` gives a `Duration`;
   - `waitUntilLanded` now returns `FocusedTextState?`, and the `let after: FocusedTextState` is assigned on both branches;
   - `PixelHandPerf.begin(.macLiveSyncRead, id:)`.
   - The Linux typecheck covers this file against stubs.
3. **`ControlSessionModel+MacSystem.swift`:**
   - a `Task { @MainActor [weak self] in … }` with `try? await Task.sleep(for: .seconds(Double))`;
   - a `switch` over `LiveTextWatchGate.Effect` with `continue` inside a `for`;
   - `focusWatchChain` capturing `previous`.
4. **`MirrorStreamService.swift`:** `CMTime(value: Int64, timescale: Int32)` from a tuple, in a `private static func`.
5. **`InputInjector.swift`:** `textInputPostSerial &+= 1`; `ContinuousClock.Instant?` stored on a `@MainActor` class.
6. **`DeckHandSettings.swift` / `MacSwitcher.swift`:** a `var stored` book mutated before `book` is assigned in `init` (no `self` use before init ends).

## Out-of-lane edits

All minimal:
- **`DeckHandiOS/DeckHandSettings.swift`** (settings storage): the frame-rate default and its one-time raise. Item 4 needs it. No Settings UI changed.
- **`DeckHandiOS/Settings/DeckHandSettings+Mirror.swift`:** one doc comment line (the default).
- **`DeckHandiOS/Macs/MacSwitcher.swift`** (multi-Mac): the one-time raise of remembered Macs' frame rate in `init`.
- **`DeckHandiOS/Keyboard/LiveTypingField.swift`:** the Live field, shared with the Type panel (`b38-surfaces`). Only the synced-Live tap watch was added; nothing in the panel's layout or chrome changed.
- **`DeckHand/Scripts/linux-typecheck/Stubs.swift`:** two stub properties on `InputInjector`.

Lane: READY TO MERGE
