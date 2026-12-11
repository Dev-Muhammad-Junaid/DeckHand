# Lane b39-sync: iPad bug B, the mirror's frame rate and CPU, Loom flakes (build 38 findings)

Branch `claude/pixelhand-lane-b39-sync`, from `claude/pixelhand-integration`
at `404feef` (build 38 results, parts 1 and 2). **Protocol unchanged (19)**,
no fixtures re-recorded, no new UI test functions (`test30` and `test66`
changed). The tab bar and shell code (`b39-shell`) are untouched.

Nothing here ran on a simulator or a Mac (Linux only). Where a cause is
marked "likely", it comes from the code and the build 37/38 walk results,
not a device. The default-level logs below are there so the Mac run can
confirm or refute each one.

## 1. P1: bug B on the iPad (fourth attempt)

### The whole path, traced

1. **The tap.** `LiveTypingTextView` is a `UITextView`. UIKit's own text
   interaction maps the tap point (content coordinates, so the scroll
   offset is included) to a text position with `closestPosition(to:)` and
   sets `selectedRange`. Build 38's tap watch (`TextSyncTapPlacement`)
   runs 50 ms later and corrects only a caret UIKit didn't move, or put
   on another line than the one tapped.
2. **The selection change.** `textViewDidChangeSelection` →
   `LiveTextSync.localSelection` → `TextSyncReconciler.localSelection`.
   With the text unchanged, the reconciler's `pump` sends a `textSelect`
   (absolute range, the Mac's revision) through the one ordered outbox.
3. **Typing.** The next text change goes out as an anchored `TextEdit`:
   the **difference between the Mac's text and the field's text**
   (`TextEdit.between`). Its position comes from where the text changed in
   the field, not from any caret. So wherever "pixel hand" lands on the
   Mac, it landed in the iPad field first. Build 38's `test30` confirms it:
   the field itself read `…lands here.\npixel hand`.
4. **The Mac.** `FocusTextSync.applyEdit` reads the field, checks the
   edit's context, sets `kAXSelectedTextRange` to the edit's range and
   confirms it with a read (`placeSelection`), then types. `AXValue` is
   never set (DECISIONS.md). The Mac types where the iPad's text says.

So the bug is entirely on the iPad: **the field's caret was in the wrong
place when the typing started.** Two things could put it there.

### Root cause (likely): the field was scrolled to the Mac's caret when the tap came

The evidence is in where the text landed, which matches the field's visual
lines exactly:

- **Build 37, `test30` (iPad):** `Pixel Hand QA scratch: Xtyping from pixel handthe UI walk…`.
  - "pixel hand" went in before "the UI walk", the start of the document's second visual line (line 1 is `Pixel Hand QA scratch: typing from `).
  - After that insert, line 1 rewraps to `Pixel Hand QA scratch: ` and line 2 starts with "typing from pixel hand…". The second tap's "X" went in exactly there.
  - Both taps hit the start of the **second** visual line: the field was scrolled down one line each time.
- **Build 38, `test66` (iPad portrait):** "X" landed before "Live field". The walk's sentence ends `…, so the Live field has more lines than it shows at once.`, and the Mac's caret is at its end. Scrolled to show that caret, the field's top line is the one that starts with "Live field".
- **Build 38, `test30` (iPad portrait):** "pixel hand" landed after the final `\n`. With the Mac's caret on the empty last line and the field scrolled to it, the tap at the visible start is on that last line.

In every case UIKit's tap did what it should for what was **on screen**:
the caret went to the start of the line under the finger. That is also
why the build 38 tap watch didn't help: UIKit's caret was on the tapped
line, so the watch had nothing to correct.

**Why the field was scrolled.** b37's rule (`TextSyncScrollFollow`):
a field the Mac's text was just shown in shows from the top until the
person moves the caret. The view applied it in only three places: when the
Mac's text was shown, one main-queue hop after taking the keyboard, and in
`layoutSubviews` **only when the field's size or text height changed**.
UIKit scrolls a first responder to its caret by itself after that (once
the keyboard is up, and when the keyboard's frame changes), and nothing
put the field back.

**What differs on the iPad** (each candidate the brief named):

| Candidate | Finding |
|---|---|
| Hardware or floating keyboard | **Most likely the difference.** On the iPhone the software keyboard comes up and the panel shrinks to the room above it: a size change, so `layoutSubviews` re-settled the field to the top after UIKit's caret scroll. On the iPad (hardware keyboard connected in the simulator, or the floating keyboard) the panel keeps the size the person gave it. Nothing changes size after UIKit's scroll, so nothing re-settled. The key path itself is not the cause: `pressesBegan` takes only arrows, Esc, Tab, Home/End, Page keys and ⌘/⌃ chords; letters go to UIKit as text, at the caret. |
| `UITextInteraction` on iPad | Not the cause. The tap mapped correctly to the visible line every time. |
| A different view hierarchy | There's one `TypePanel` and one `LiveTypingField` for both devices (`TypePanel.swift:1627`). What differs is the panel's sizing: a fixed, person-sized floating card on the iPad, against a panel resized to the keyboard on the iPhone. That's the row above. |
| The selection overwritten by a Mac echo ("MAC WINS") | **A real second path, now closed.** The reconciler ignored the Mac's states that still showed its old caret for only `selectGrace` (0.5 s). The walks tap, wait a second, then type. A Mac state with the old caret in that second (a `textSelect` the Mac dropped or answered late) put the field's caret back on the Mac's, and the typing went there. That's the end of the document in `test30`. |
| The Mac's caret clobbering a local tap within the reconcile window | The same path as the row above, and fixed by the same rule. |

### Fixes

1. **The field is held to its plan in every layout pass** (`LiveTypingField.layoutSubviews` → `pinSyncedScroll`; Core `TextSyncScrollPin`).
   - A scroll is a layout pass. So while the field must show from the top (not following the caret), any scroll UIKit makes by itself is put back at once.
   - It never fights the person: not while a finger is on the field or it's decelerating, and not after a hand scroll (a watched pan) until the next show, caret move or edit.
   - A field following the caret is left to UIKit (the selection handles' auto-scroll needs that).
   - Each time it puts the field back, it logs `Live caret: field scrolled to N without the person; back to 0`. That's the direct evidence for this cause.
2. **A caret placed here wins until the Mac acknowledges it** (Core `TextSyncSelectionOwnership`, used by `TextSyncReconciler` in place of the 0.5 s grace).
   - **The Mac shows the placed selection:** acknowledged.
   - **The Mac shows its own caret from before the tap:** ignored, however late it comes. Waiting costs nothing, because an edit carries its own range and raw keys send the field's caret first.
   - **The Mac shows a third selection:** ignored for 0.5 s (arrow-key placement passes through other carets). After that it counts as the Mac's own move (a click there), and the field follows.
   - **The Mac's text changes, an edit goes out, or the field resets:** the ownership ends.
   - A tap back on the Mac's caret before the first tap was acknowledged now sends that selection too. Before, the Mac would have ended on the first tap's caret while the field showed its own.
3. **Diagnostics the Mac can read** (default level, category `input`, offsets, lengths, lines and points only, never text; Core `TextSyncCaretTrace`):
   - iPad `Live caret: touch at X,Y (content) offset O plan P top|follows sel S+L`, logged when the finger goes down. `offset ≠ plan` with `top` is the scroll bug, caught in the act.
   - iPad `Live caret: local sel S+L (waiting for the Mac)`: the field's selection, as the reconciler took it.
   - iPad `Live caret: sent textSelect field F rev R range S+L`.
   - iPad `Live caret: tap at T (line N) UIKit S+L (line M) → kept | placed at T`.
   - iPad `Live caret: Mac rev R sel S+L → acknowledged | kept the local caret (not acknowledged yet) | Mac moved it: field caret …`.
   - iPad `Live caret: field scrolled to N without the person; back to 0`.
   - Mac `Focus caret: select at S+L applied, read S+L | not placed`, and `Focus caret: edit #N at S+L applied, read S+L`: the selection the Mac set and read back before typing.
   - Mac `Focus caret: textSelect … dropped (field F, readable …, length …)`.

### What a good `test30` tap looks like in the logs

```
Live caret: touch at 2,14 (content) offset 0 plan 0 top sel 61+0
Live caret: local sel 0+0 (waiting for the Mac)
Live caret: sent textSelect field 12 rev 3 range 0+0
Live caret: tap at 0 (line 0) UIKit 0+0 (line 0) → kept
Focus caret: select at 0+0 applied, read 0+0                    ← Mac
Live caret: Mac rev 4 sel 0+0 → acknowledged
Focus caret: edit #1 at 0+0 applied, read 0+0                   ← Mac
```

### Walks

`test30` and `test66` now run **portrait, then landscape**, each pass
asserting the exact result. `PH_QA_LIVE_SYNC_ORIENTATIONS` (`portrait`,
`landscape`, or both, the default) picks the orientations, and the walk
ends in portrait.
- A failure says where the typed text landed ("it landed at the end (61)", "at 23 of 61") and points at the `Live caret:` lines.
- Snapshots are tagged `-portrait` / `-landscape`.
- `PH_QA_LIVE_SYNC_OUT` holds the **last** pass's expected document, so compare it with TextEdit after the walk.

## 2. P2: the mirror's frame rate and the Mac's CPU

### The limiter: the JPEG path dropped every frame captured during a main-actor hop

The JPEG encoder set `busy` before the encode and cleared it only after a
`Task { @MainActor }` had handed the frame to the remotes
(`source.finishFrame()`). ScreenCaptureKit calls the sample handler on one
serial queue, and the encode runs inside it, so `busy` could only ever be
set when a frame arrived **because of that main-actor hop**.
- At 30 fps a frame comes every 33 ms. An encode of 11–22 ms (build 37's `mirror.encode` p95) plus a hop of a few ms on a loaded main actor (the 60 Hz cursor loop, walks, live sync) often runs past 33 ms. The next frame is dropped, and every other frame is 15 fps.
- The median of that 15/30 mix is the 20 fps measured, with a p90 of 30.

**Fix** (`MirrorStreamService`, Core `MirrorFrameHandoff`):
- The encoder is free once its encode ends.
- An encoded frame waits for the main actor in a one-frame slot, and a newer frame replaces it there (counted as dropped). A slow main actor now costs frames at the hand-off, never the capture, and never memory or latency.
- One `DispatchQueue.main.async` is scheduled per hand-off, not one `Task` per frame.
- A Core test models the build 38 timing: 18 ms encode, 20 ms hop, 30 fps. The old path delivers 45 of 90 frames; the slot delivers all 90.

### The CPU: the simulator always asked for JPEG

The iPad asked for HEVC only when `VTIsHardwareDecodeSupported(HEVC)`,
which is false in the iOS Simulator, though the simulator decodes HEVC
through the Mac's VideoToolbox. Build 37's trace shows JPEG decode on the
iPad, which fits. JPEG costs the Mac a GPU read-back plus a CPU JPEG encode
per frame, and that's most of the 34–36 %. HEVC is the Mac's hardware
encoder: real time, no reordering, `PrioritizeEncodingSpeedOverQuality`,
fed NV12 straight from ScreenCaptureKit.
- **Fix:** `MirrorHEVCSupport.decodeAvailable(hardwareDecode:isSimulator:)`. The simulator now asks for HEVC.
- A decode failure still falls back to JPEG for the session (`MirrorVideoWatchdog`).
- The iPad logs `Mirror: asking for hevc|jpeg at N fps, W px (asked …; HEVC decode true|false)` at the default level (category `connection`).

### Checked and not the limiter

- **`minimumFrameInterval`:** build 38's 10 % slack is right (30 fps → 30 ms).
- **Queue depth:** 3, fine.
- **Pixel format:** NV12 for HEVC, BGRA for JPEG.
- **Source scaling:** the capture is GPU-scaled to the width the iPad asks for (its view's tier, at most 1920), not native Retina.
- **Away policy:** loopback is never away (build 38).
- **PiP pause:** only while PiP is paused (1 fps).
- **HEVC back-pressure:** `maxPendingEncodes = 2`, plus the remote's own back-pressure. Neither drops at 30 fps on loopback with a hardware encoder.
- **A still screen:** ScreenCaptureKit sends only changed frames, so a static desktop "delivers" a few fps however well everything runs. Build 38's 807 s of frames mixed still and moving periods; measure with something moving (see below).

### Signposts

- New: `mirror.captureLatency`, an event whose value is the display time → handler arrival in µs. It's the capture's own share, separate from `mirror.encode`.
- New: `mirror.drop`, an event whose value is the reason: 1 HEVC encoder full, 2 JPEG frame replaced at the hand-off, 3 a remote's previous frame still on the wire.
- The budgets' "how to measure" text says to use them.
- `LANE-perf.md` has new measurement notes:
  - `xctrace record --attach PID --time-limit 90s`, with no SIGINT: let it exit by itself;
  - a moving screen;
  - CPU sampled with only the mirror running;
  - which codec was used.

## 3. P2: Loom test flakes

### "Accepted transfers time out and close their sink": `missingTransferState`, 2 of 5 full runs

**Production has the race too.** `acceptIncomingTransfer` armed the
active-transfer deadline before its own awaits: `sink.truncate`, the resume
re-hash and sending the accept. With the test's 75 ms deadline under load,
the deadline expired while `accept(using:)` was still running.
`expireIncomingActiveTransfer` removed the state, and `accept(using:)`
threw `missingTransferState` for a transfer the caller had just accepted.
The default deadline is 24 h, so production would need a long resume
re-hash to hit it, but a configured short deadline hits it the same way.

**Fix** (`Sources/Loom/Public/Transfers/LoomTransferEngine.swift`):
- The deadline is armed once the accept is registered and sent (`armIncomingActiveTransferDeadline`). The helper is synchronous, so its check and assignment can't be split by another actor turn, and it never arms a transfer that already ended.
- The receive loop always re-reads the live state, so nothing writes back a copy without the deadline.

**New regression test:** a sink whose `truncate` takes 250 ms, against a 50 ms deadline. `accept(using:)` must succeed, then the transfer must time out and close the sink. It fails on every run with the old ordering. The original test is now deterministic too.

**The outgoing side** arms its deadline before `openStream` on purpose: it guards a hung open. A transfer removed there only produces a diagnostic, and no caller sees the error. Unchanged.

### Dedup "A new incoming session replaces a genuinely-dead existing connection": `connectionFailed(closed, "Connection closed by peer.")` after 10.5 s, 1 of 200

- `connectionFailed(closed, "Connection closed by peer.")` comes from a framed **receive** that got EOF. So the initiator had sent its hello and was waiting for the receiver's when the receiver closed.
- The receiver closes when its 10 s pre-authentication deadline expires. 10.5 s is that deadline plus setup.
- The receiver's first pre-auth step signs its hello on the main actor with `identityManager`.
- The suite's `makeIdentityManager` made a **new Keychain identity for every loopback pair**, under a unique service per call that was never deleted. Its key was created inside that signing step, so inside the deadline.
- On a loaded Mac, in a 200-run loop that adds several Keychain items per run, one key creation outlasted 10 s. Build 38's loop also took 32 s per dedup run instead of 1–2 s, which fits a slow Keychain.

**Fix (test-only):**
- The suite's identities are in memory (`LoomIdentityManager.inMemory()`).
- Each key is created before the handshake starts (`currentIdentity()`).
- The tests are about the store's dedup, not key storage. Nothing in the store changed.

Other LoomKit suites still make Keychain identities in their loopback helpers (`LoomConnectionLifecycleTests`, `LoomKitIntegrationTests`). They carry the same, smaller, risk; I left them as they are.

Loom stays product-agnostic. Suggested commit subjects:
- `Arm accepted transfer deadlines after the accept`;
- `Use in-memory identities in the incoming dedup tests`.

## Linux results

- `swift test --package-path DeckHand/Core`: **1999 / 1999 pass** (375 suites; was 1971 / 370).
  - New `B39SyncTests.swift`: 28 tests in 5 suites. They cover:
    - ownership: tap then type; tap, then an echo, then type; a late echo past the old grace; a Mac click; Mac text; offset 0 twice; tap at the end; a deep window;
    - wrapped lines: the build 37/38 landings reproduced from the scroll offset, the top plan, the pin, the tap watch;
    - the trace (never text);
    - the mirror hand-off model;
    - the codec choice;
    - capture latency;
    - the signposts.
- `DeckHand/Scripts/linux-typecheck/run.sh`: **Build complete**. Also with `DeckHandiOS/Keyboard/LiveTextSync.swift` added. The stub `Logger` gained `notice`.
- `swiftc -parse` passes on every changed file: the app files, the UI tests, the Loom source and both Loom test files.
- **Loom:** it doesn't build on Linux (`Security` and `Network` are missing), so the Loom changes are parse-checked only. The Mac must run the loop below.

## Walks and measurements the Mac should run

The Mac must be unlocked and awake, with a scratch TextEdit document in front and clicked into, and nothing else taking the front.

### Logs: stream both before the live sync walks

```sh
# iPad simulator (default level is enough; nothing here is info-only)
xcrun simctl spawn booted log stream --level default \
  --predicate 'subsystem == "com.widgetsflow.pixelhand" AND category == "input" AND eventMessage CONTAINS "caret"' \
  | tee ~/Developer/DeckHand-review-notes/b39-ipad-caret.log
# Mac
log stream --level default \
  --predicate 'subsystem == "com.widgetsflow.pixelhand" AND category == "input" AND eventMessage CONTAINS "Focus caret"' \
  | tee ~/Developer/DeckHand-review-notes/b39-mac-caret.log
```

### Walks

1. **`test30`**, iPad Pro 11": `PH_QA_LIVE_SYNC=1`, `PH_QA_LIVE_SYNC_OUT`. One run covers portrait and landscape. Compare TextEdit with the OUT file afterwards (the landscape pass's expected text).
   - On a failure, keep the two logs.
   - `offset ≠ plan` on a `touch` line, or no `field scrolled … back to 0` line where you'd expect one, says the pin didn't run.
   - `kept the local caret` followed by typing elsewhere would say the ownership rule failed.
2. **`test66`**, iPad Pro 11", portrait and landscape (one run). Reset the scratch document afterwards; it adds the sentence once per orientation.
3. **`test30` and `test66` on the iPhone** once it's re-paired (both orientations, the same run). The iPhone passed in build 37; this checks nothing regressed.
4. **`test28`** with `PH_QA_LIVE_SYNC_READY`. The Mac's text must still show; the ownership rule only holds the caret while the Mac's text is unchanged.
5. **`test29`**, `PH_QA_LIVE_SYNC=1`, on the iPad, and three times on the iPhone if available. Raw keys must still send the field's caret first.
6. **`test22`, `test61`, `test53`.** The field's layout pass changed, so check the panel's resize and the loupe's taps.
7. **`test31` last** (`LiveTypingField` changed).

### Mirror-only perf run

1. Quit the walks. Open the Screen on the iPad Pro 11" simulator, mirroring the main display.
2. Put something **moving** on it for the whole run: a video playing full-screen, or a screen saver preview.
3. Confirm the iPad's log says `Mirror: asking for hevc at 30 fps`.
4. Record with `xctrace record --template Logging --attach "$PID" --time-limit 90s` and let it exit by itself (`LANE-perf.md`, "Measurement notes"). At the same time, sample the Mac app's CPU with `ps -o %cpu=` every second for 60 s.
5. **Expected:**
   - `mirror.capture` about 30 per second;
   - the iPad's `mirror.display` about 30 per second (a steady 30 on loopback);
   - few `mirror.drop` events;
   - Mac CPU **under 25 %** with HEVC.
6. Then turn **HEVC off** in Settings › Screen and repeat. That's the JPEG path:
   - the delivered rate should now hold near 30;
   - JPEG at 30 fps may still be over the CPU budget. Report the number: JPEG is the fallback, not the default.
7. Report `mirror.captureLatency` (p50/p95) and `mirror.encode` (p50/p95) separately.

### Loom loop

The `LANE-loom-flaky.md` "Mac command", run under load as before. Expected:
- dedup 200/200;
- LoomKit 50/50;
- full package 5/5, with the transfer-engine suite's new test among them.

## Compile risks, most likely first

1. **`LiveTypingField.swift`:**
   - `settleSyncedScroll(byLayout:)` with a default argument, called from `layoutSubviews` and `settleSyncedScrollSoon`;
   - `plannedSyncedOffset() -> Double?`;
   - `panGestureRecognizer.addTarget(self, action: #selector(scrollPanWatched(_:)))` on an `@objc private` method, in `init` after `super.init`;
   - `DeckHandLog.input.notice` with `\(self.contentOffset.y)` inside a `Double(...)` call.
2. **`MirrorStreamService.swift`:**
   - `MirrorFrameOutput`'s new init label `onJPEGReady:` (`@escaping @Sendable (MirrorFrameOutput) -> Void`), used as the first trailing closure;
   - the generic `MirrorFrameHandoff<MirrorEncodedFrame>` stored in an `@unchecked Sendable` class;
   - `fileprivate func deliverJPEG(from:)` called inside `MainActor.assumeIsolated`;
   - `CMClockGetTime(CMClockGetHostTimeClock()).seconds`;
   - `subscriber.sendFrame(…)`'s `@discardableResult Bool` is now used.
3. **`LiveTextSync.swift`:** `reconciler.ownsLocalSelection` and `Logger.notice`. The Linux type check covers this file.
4. **`FocusTextSync.swift`:** `placedRead?.state.selection` (an `Observed?`), and `state.field.id` in a log. The type check covers this file.
5. **`MirrorVideoRenderer.swift`:** `#if targetEnvironment(simulator)` inside a computed property.
6. **`ControlSessionModel+Network.swift`:** `shape.codec.rawValue` / `shape.maxWidth` in `notice`.
7. **`MirrorHEVCEncoder.swift`:** `PixelHandPerf.event(_:value:)` from the encode path (any thread; `OSSignposter` is thread-safe).
8. **Loom:**
   - `armIncomingActiveTransferDeadline(id:)` is a synchronous actor method that creates a `Task { [weak self] in … await self?.expireIncomingActiveTransfer(id:) }`, as before;
   - the test's `CloseRecordingTransferSink(truncateDelay:)` init;
   - `LoomIdentityManager.inMemory()` and `currentIdentity()` called from a `@MainActor` helper.
9. **`PixelHandUITests.swift`:**
   - `forEachLiveSyncOrientation(_ pass: (String) -> Void)`, a non-escaping closure called inside `XCTContext.runActivity`'s block;
   - `UIDeviceOrientation` tuples.

## Out-of-lane edits

All kept minimal:
- **`Scripts/linux-typecheck/Stubs.swift`:** `Logger.notice`.
- **`Core/…/Performance/PerfSignpost.swift`, `PerfBudget.swift`:** two new signposts, and the budgets' "how to measure" text.
- **`DeckHandiOS/Control/ControlSessionModel+Network.swift`** (network lane): one log line in `sendMirrorStart`.
- **`DeckHandiOS/Mirror/MirrorVideoRenderer.swift`** (mirror): `hevcDecodeAvailable`.
- **`DeckHandMac/MirrorStreamService.swift`, `Mirror/MirrorHEVCEncoder.swift`** (mirror): the JPEG hand-off, and the signposts.
- **`Integration/LANE-perf.md`:** the signpost table and the new "Measurement notes" section.
- **Loom:** `LoomTransferEngine.swift`, `LoomTransferEngineTests.swift`, `LoomStoreIncomingDedupTests.swift`. Product-agnostic, with no product names in code, comments or commits.

Lane: READY TO MERGE
