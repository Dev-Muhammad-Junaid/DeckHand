# Lane: perf (performance pass, Part A: code)

Branch `claude/pixelhand-lane-perf`, from `claude/pixelhand-integration`
(build 35 queued, protocol 19). Brief: `BRIEF-lane-perf.md`, Part A of
`BRIEF-performance.md`. **Protocol unchanged (19).** No UI test changes.

## What this lane leaves the Mac session (Part B)

- **Budgets:** `PerfBudget.all` (Core, `Performance/PerfBudget.swift`) holds
  every number in the brief's Part B table, with the percentile, `≤` or `<`,
  how to measure it and the signposts that bracket it. `isMet(by:)` gives
  the verdict for STATUS.md's "Performance (build N)" table.
- **Signposts:** subsystem **`PixelHandPerf`**, category `PointsOfInterest`,
  so Instruments' Points of Interest track shows them with no setup. Names
  are static (`PerfSignpost`, Core); a signpost carries at most a number,
  never text. Emitted through `Shared/PixelHandPerf.swift` (`OSSignposter`).

| Signpost | Kind | Side | Where | Measures |
| --- | --- | --- | --- | --- |
| `input.send` | interval | iPad | `TrackpadSender.sendShortcut / sendKey / typeText` | tap → bytes handed to Loom |
| `pointer.flush`, `scroll.flush` | event | iPad | `TrackpadSender.flushMouseDelta / flushScroll` | each coalesced delta sent |
| `message.handle` | interval | Mac | `ControlReceiver.consumeMessages` | decode → handler returned, every message |
| `pointer.post` | interval | Mac | `InputHandler` `.mouseDelta` | → `CGEvent` posted |
| `input.key` | interval | Mac | `InputHandler` `.keyboardShortcut / .typeText` | → posted (or queued behind typing) |
| `liveSync.roundTrip` | interval, by request | iPad | `sendTextEdit` → `textEditResult` | edit round trip |
| `liveSync.apply` | interval, by request | Mac | `FocusTextSync.edit` | received → typed, read back, answered |
| `mirror.capture` | event | Mac | SCStream sample handler | each captured frame (complete frames only: a still screen sends few) |
| `mirror.captureLatency` | event, value µs | Mac | SCStream sample handler (build 39) | the frame's display time → its arrival: the capture's own share |
| `mirror.encode` | interval | Mac | `MirrorHEVCEncoder.encode` (to VT callback), JPEG encode | encode time |
| `mirror.drop` | event, value = reason | Mac | build 39: `1` HEVC encoder full, `2` JPEG frame replaced while waiting for the main actor, `3` a remote's previous frame still on the wire | where frames are lost |
| `mirror.send` | interval | Mac | `MirrorSubscriber` JPEG and HEVC sends | bytes → sent |
| `mirror.decode` | interval | iPad | `MirrorStreamReceiver` JPEG decode | decode time |
| `mirror.display` | event | iPad | `MirrorVideoRenderer.enqueue` (HEVC), `mirrorDidDecode` (JPEG) | frame handed to display |
| `connect` | interval | iPad | `MacSwitcher.dial` | dial → connected (or failed) |
| `connect.reconnect` | interval | iPad | `connectionDropped` → `adopt` | drop → back |
| `launch.firstInteractive` | interval | both | iPad `DeckHandApp.init` → turn after first appear; Mac `applicationDidFinishLaunching` → next turn | launch |
| `deck.render` | interval | iPad | `DeckSurface.pageContent` (shelved keys) | Deck page planning |
| `palette.search` | interval | iPad | `PaletteModel.results(query:document:…)` | ⌘K catalog + results per keystroke |
| `apps.search` | interval | iPad | `AppSearchSheet.sections` | app search per keystroke |

Cross-device latencies (key → Mac event, pointer → Mac event, mirror
glass-to-glass) need System Trace on both devices, or the iPad interval
start and the Mac interval end lined up by wall clock; the signposts give
each side's share. The iPad's launch interval starts at `App.init`, so add
the pre-main time from the App Launch template.

## Measurement notes (updated by lane b39-sync)

**Recording the Mac's signposts.** `PointsOfInterest` signposts fire only
while a tracer is attached, so a plain `log stream` on the Mac records
none. Build 38's `xctrace record --attach … ` stopped with SIGINT hung at
"Stopping recording…" past its own limit and lost the whole trace. Use a
time limit alone and let xctrace stop by itself; never send SIGINT or
kill it:

```sh
# The Mac app only (the simulator's app is also called "Pixel Hand").
PID=$(pgrep -f "/Applications/Pixel Hand.app/Contents/MacOS/Pixel Hand")
xcrun xctrace record --template 'Logging' --attach "$PID" \
  --time-limit 90s --output ~/Developer/DeckHand-review-notes/perf/mirror-$(date +%H%M).trace
# Wait for it to exit by itself (it prints the trace path). Then:
xcrun xctrace export --input <trace> --xpath \
  '/trace-toc/run[@number="1"]/data/table[@schema="os-signpost"]' > signposts.xml
```

Start the recording first, then the walk or the mirror, so the limit
covers what you measure. If xctrace still doesn't exit within a minute
of its limit, note it and fall back to `log stream` on the iPad plus the
Mac's `diagnostics.mirrorStats` (`capturedFPS`, `sentFPS`,
`droppedFrames`, `encodeMilliseconds`), which the iPad logs once a second.

**Mirror frame rate.** ScreenCaptureKit delivers a frame only when the
screen changed, so a still desktop "delivers" a few fps however well the
pipeline runs. Measure the rate with something moving on the mirrored
display for the whole window (a 60 fps animation: a video playing, or
`open -a "Screen Saver"` previews), and report `mirror.capture` per second
(the capture), the iPad's `mirror.display` per second (delivered) and
`mirror.drop` by reason.

**Mac CPU for the mirror budget.** Sample only while the mirror runs
alone: no walks typing, no live sync. `ps -o %cpu= -p $PID` every second
for 60 s with the mirror on and the screen moving, and once more with the
mirror off. Build 38's 34–36 % included the walks' own work.

**Which codec.** The iPad logs `Mirror: asking for hevc|jpeg at N fps …
(HEVC decode true|false)` at the default level (category `connection`).
From build 39 the simulator asks for HEVC; a decode failure still falls
back to JPEG (`Mirror: HEVC isn't recovering, falling back to JPEG`).

## Per-ID table

| ID | Status | Note | Files |
| --- | --- | --- | --- |
| P-01 Instrumentation | Fixed | Signposts above; `PerfBudget` + `PerfSignpost` in Core with tests (unique, stable names; every metric budgeted; brief's numbers pinned). | `Core/…/Performance/PerfBudget.swift`, `PerfSignpost.swift`, `Shared/PixelHandPerf.swift`, call sites listed above |
| P-02 Mac idle: Accessibility tree watched with nothing connected | Fixed | **Before:** `ContextObserver` attached an `AXObserver` to every app brought forward and walked its tree (40–50 ms each, as logged since build 1) on every focus change for the app's whole life, connected or not. **After:** it attaches on the first connection and detaches, forgetting the snapshot, when the last one leaves. Energy and idle CPU. | `DeckHandMac/ContextObserver.swift` |
| P-03 Mac idle: status item woke twice a second for ever | Fixed | **Before:** a 2 Hz loop (10 Hz while receiving) in every state. **After:** `MenuBarHandState.nextTick` (Core): 5 s when idle or failed, 1 s connected/locked (the lock monitor's pace), the blink's 0.5 s and beam's 0.1 s only while they show, a hold's exact end; a state change restarts the wait. 10× fewer wake-ups at idle. | `Core/…/Performance/MenuBarHandTick.swift`, `DeckHandMac/StatusItemIcon.swift` |
| P-04 Mac idle: liveness sweep after the last connection | Fixed | **Before:** the 3 s sweep ran on after every connection had gone. **After:** cancelled with the last connection, restarted by the next. | `DeckHandMac/ControlReceiver.swift` |
| P-05 Mac idle: panel clocks with the panel closed | Fixed | **Before:** the popover keeps one `NSHostingController` for life, so its `Timer.publish` clocks (lock state 1 s, permissions 2 s with three TCC/notification queries, pairing countdown 1 s) fired with the panel closed; the timers were also rebuilt on every redraw, and `PermissionsMonitor` republished unchanged values (a redraw every 2 s). **After:** `MenuBarPanelPresence` (popover delegate) — one shared clock per interval, ticking only while shown, with an immediate tick on open; `PermissionsMonitor` writes only changes. | `DeckHandMac/UI/MenuBarPanelPresence.swift`, `DeckHandAppDelegate.swift`, `MacMenuBarView.swift`, `Pairing/PairingMenuSection.swift`, `PermissionsMonitor.swift` |
| P-06 Mac input: per-event system calls | Fixed | **Before:** every pointer move, scroll and click called `AXIsProcessTrusted()` (an IPC to the privacy service) and rebuilt the display-union array, at up to 120 Hz. **After:** `TimedCache` (Core): the trust answer is reused for 1 s, the union for 1 s and dropped at once on a display change. Test: 240 moves over 2 s → 2 reads. | `Core/…/Performance/TimedCache.swift`, `DeckHandMac/InputInjector.swift` |
| P-07 Mac: installed-app scan on the main actor | Fixed | **Before:** on a cache miss (first connect, every 5 min, any new app launched) the scan read ~500 bundles and drew/encoded icons on the main actor; a cold scan holds up pointer and key injection for seconds. **After:** detached at utility priority, single-flight, a scan made stale by `invalidateCache` isn't kept. Icons were already cached by path + date (incremental). | `DeckHandMac/InstalledAppScanner.swift`, `Handlers/AppsHandler.swift`, `LockGate.swift` |
| P-08 iPad: app icons decoded in view bodies | Fixed | **Before:** `UIImage(data:)` (PNG/HEIC) inside `body` of the dock, the strip's pills, the app switcher, Deck keys, the shortcuts sheet and the grid: every redraw decoded every visible icon on the main thread. **After:** `AppIconImages` decodes each once, `preparingForDisplay`, keyed by `AppIconCacheKey` (Core: bundle ID + size + hash of both ends, so a changed icon decodes again; 500 keys ≈ 1.2 ms debug). | `DeckHandiOS/Performance/AppCatalogCache.swift`, `Core/…/AppIconCacheKey.swift`, `AppDock.swift`, `QuickActionsPills.swift`, `AppSwitcherMenu.swift`, `DeckKeyButton.swift`, `AppShortcutsSheet.swift`, `StreamDeckGridView.swift` |
| P-09 iPad: 500-entry app dictionary rebuilt per access | Fixed | **Before:** the shell, the Deck (once per key view), the Now page, the Quick Actions bar and the Type panel rebuilt `byBundleID` over the whole app list on every access. **After:** `InstalledAppsLookup` builds it once per list (the same array compares equal in O(1)). | `AppCatalogCache.swift`, `Shell/PixelHandShell.swift`, `Surfaces/DeckSurface.swift`, `Deck/NowPageView.swift`, `QuickActionsBar.swift`, `Keyboard/TypePanel.swift` |
| P-10 iPad: ⌘K palette rebuilt per keystroke | Fixed | **Before:** `AskSheet.paletteResults` rebuilt the whole catalog (deck pages, library, menu commands, app lookup) and normalised every row's text on every redraw, twice on Return. Debug bench: **14.4 ms per query** over 300 rows. **After:** `PaletteSearch.Index` normalises once; `PaletteModel` caches the catalog + index until the deck, front app, menu commands, usage (to 2 decimals: it decays continuously) or app list change. **1.4 ms per query, 10–13× faster**; same rows (test). | `Core/…/Assist/PaletteSearch.swift`, `DeckHandiOS/Assist/PaletteModel.swift`, `Surfaces/AskSheet.swift` |
| P-11 Core app search: names split per keystroke | Fixed | The fuzzy pass did `Array(entry.name)` (grapheme split) for all ~500 names per query and the tie-break counted characters per comparison. Precomputed at index time. Debug bench 2.1 → 1.8 ms per query (~15 %; noisy under parallel tests). Ranking unchanged (tests). | `Core/…/Apps/AppSearch.swift` |
| P-12 Live dot cost | Fixed | **Before:** the header's live dot (always on while connected) redrew at 30 fps, each frame a new shadow blur. **After:** 20 fps calm, 30 urgent, 10/20 in Low Power Mode (`LivePixelBreath.frameInterval`); largest step between frames ≤ 3 % opacity calm, ≤ 6 % in every mode (tests, checked against sampling the breath). | `Core/…/Performance/LivePixelPace.swift`, `Shared/PixelArt.swift` |
| P-13 Energy: mirror running with the iPad in the background | Fixed | **Before:** without PiP, the Mac captured and encoded at full rate until its liveness check dropped the silent connection, 15 s. **After:** 1.5 s after the app leaves the screen, if PiP neither shows the mirror nor may start by itself, the iPad sends `mirror.stop`; back in front (or PiP taking over) it sends `mirror.start` with a fresh key frame. Existing messages, protocol unchanged. Rule in Core (`MirrorBackgroundPause`, tests). | `Core/…/Performance/MirrorBackgroundPause.swift`, `Mirror/ControlSessionModel+PiP.swift`, `Control/ControlSessionModel.swift` |
| P-14 Input transport | Won't fix (checked) | `TCP_NODELAY` is on (Loom `LoomNetworkFrameworkBackend`, `BonjourAdvertiser`). Pointer and scroll are coalesced per channel to 120 Hz (settable) into one accumulator with at most one scheduled flush per interval, so a burst of touches costs one message per tick. Messages are JSON on Loom's reliable stream: moving pointer deltas to an unreliable datagram or a binary encoding is a protocol change (protocol stays 19). Bench: a pointer delta encodes + decodes in ~20 µs debug — not the bottleneck. | — |
| P-15 Live sync | Won't fix (checked) | AX reads are paced to 30/s by `FocusTextObserver`, the poll safety net at 4–8/s, text capped at 1,000 UTF-16 units (`FocusReading.maxTextLength`); edits go as ranges. `textState` sends the whole window (≤ 1,000 units, ~60–90 µs encode + decode debug); a delta form would be a protocol change. Measure `liveSync.roundTrip` against 120 ms. | — |
| P-16 Mirror pipeline | Won't fix (checked) | Already: source scaling (`config.width/height`), `minimumFrameInterval` = 1/fps, `queueDepth` 3, `showsCursor` off (cursor sent separately), hardware HEVC with `RealTime`, no frame reordering, speed over quality, latest-frame-wins and key-frame-aware back-pressure, newest-frame mailbox on the iPad. Low-latency rate control is an H.264-only VideoToolbox spec on older macOS; left for Part B to try if glass-to-glass misses. | — |
| P-17 iPad SwiftUI invalidation | Partly | The 60 Hz cursor state is already read only by tiny leaf views (`MirrorCursorLayer`, `MirrorCursorFollower`, `MirrorPicturePointerGuardFeed`); `@Observable` tracks per property. Fixed here: P-08–P-12. Left: the shell's body still reads many session properties; measure with the SwiftUI instrument in Part B before splitting it. | — |
| P-18 Launch | Partly | Signposts added. StoreKit already starts in a task off the critical path. Sentry stays first in `App.init` on purpose (it must be up to catch a launch crash); Part B measures its share in the App Launch template. | `DeckHandApp.swift`, `DeckHandAppDelegate.swift` |
| P-19 Bonjour scope | Won't fix (checked) | The Mac must advertise to be found. The iPad browses while connected because the Mac switcher lists other Macs; iOS suspends it in the background (keep-alive paused, `KeepAliveGate`). | — |
| P-20 Memory | Needs Mac | Reviewed the session observers (`[weak self]` throughout, connection maps cleaned on disconnect, `ContextObserver` now releases its AX elements when idle). The Leaks run is Part B. | — |
| P-21 Micro-benchmarks | Fixed | `PerfBenchmarkTests`: text diff, app search (query + index), palette (cold, indexed, ratio, same rows), shortcut ranking, protocol encode/decode (pointer delta, full text state), icon keys. Best of 5 runs; limits ≈ 5–10× a debug laptop run so CI doesn't flake; `PH_PERF_STRICT=1` divides them by 4. Output lines start `BENCH`. | `Core/Tests/…/PerfBenchmarkTests.swift`, `PerfBudgetTests.swift` |

## Linux test results

- `swift test --package-path DeckHand/Core`: **1838 tests in 339 suites
  passed** (was 1798 / 330 at the start; 40 new perf tests).
- `DeckHand/Scripts/linux-typecheck/run.sh`: **Build complete**, no
  errors (stub added for `PixelHandPerf`; `InstalledAppScanner.installedApps`
  is `async` in the stub too).
- Benchmarks (debug build, Linux, during the full parallel run):

| Benchmark | Result | Limit |
| --- | --- | --- |
| textDiff.keystroke (1,000 units) | 0.30–0.53 ms | 2 ms |
| appSearch.query (10 queries × 500 apps) | 17.6–20.8 ms (was 21.1) | 100 ms |
| appSearch.index (500 apps) | 10–15 ms | 100 ms |
| palette.query.cold (8 queries × 300 rows) | 115–141 ms | 600 ms |
| palette.query.indexed (same) | 10.6–11.3 ms | 100 ms |
| palette indexed vs cold | 10.4–12.8× faster | ≥ 2× |
| shortcuts.rank (200 commands) | 3.6–4.1 ms | 40 ms |
| protocol.mouseDelta round trip | ~20 µs | 300 µs |
| protocol.textState round trip | 58–93 µs | 2 ms |
| appIcon.keys500 | 1.2–1.6 ms | 50 ms |

## Re-check steps

**iPad Pro 11" simulator** — portrait, landscape, and a Stage Manager window
dragged down to iPhone width; nothing should look different:
1. Connect to a Mac. The dock, the strip's app pills and the app switcher
   menu show the same icons as before (P-08); scrolling the dock is smooth.
2. Deck: an app page's keys show app icons; switch pages and apps (P-09).
3. Open ✦ Ask, type "lo", "new t", "fnd": rows appear as before, Return runs
   the top row; type quickly with no lag (P-10). Press a key from the
   palette, reopen: it's in Recent.
4. Open the app search: "sfri" finds Safari, "vsc" Visual Studio Code (P-11).
5. The header's live dot breathes without visible stepping, in Low Power
   Mode too (P-12); Reduce Motion holds it lit.
6. Turn the mirror on, go to the Home Screen for 5 s with PiP off in
   Settings, come back: the picture resumes within a second or two (P-13).
   With PiP on, going home keeps a live PiP picture.

**Mac:**
1. Nothing connected, panel closed: the status item is the outline hand;
   Activity Monitor shows Pixel Hand near 0 % CPU and few idle wake-ups
   (P-02–P-05). Bring a few apps forward: no "ContextObserver attaching"
   debug lines while nothing is connected.
2. Connect the iPad: the hand fills; drive the pointer: tap rays, back to
   connected 2 s after you stop; a request blinks; receiving text runs the
   beam (P-03).
3. Open the panel: lock state, permissions and the pairing code countdown
   update while it's open (P-05). Turn Accessibility off in Settings: the
   row says so within 2 s; the pointer stops within 1 s (P-06).
4. Connect with an empty cache (quit and relaunch the Mac app): the pointer
   moves smoothly while the app list loads (P-07).
5. A dialog with buttons on the Mac while connected still shows chips on
   the iPad; disconnect and reconnect, it shows again (P-02).
6. Instruments: Points of Interest shows the `PixelHandPerf` signposts.

## PixelHandUITests

No changes (no new controls; the lane's range test62–test63 is unused).

## Compile risks (most likely first)

1. `Shared/PixelHandPerf.swift`: `OSSignposter.emitEvent(_:_:)` with an
   interpolated `OSLogMessage`, `OSSignpostID(UInt64)` and
   `OSAllocatedUnfairLock` holding `Interval` (`@unchecked Sendable`).
2. `MenuBarPanelPresence.ticks`: the Combine chain
   (`map` → `switchToLatest` → `share`) and `Timer.publish(...).autoconnect().prepend(Date())`.
3. `PixelHandPerf.measure { … }` closures calling main-actor methods from
   main-actor code (`InputHandler`, `DeckSurface.pageContent`,
   `AppSearchSheet.sections`, `MirrorStreamService` JPEG encode).
4. `MirrorHEVCEncoder`: the VideoToolbox output handler now captures the
   signpost interval (it may be `@Sendable` in the SDK; `Interval` is
   `@unchecked Sendable`).
5. `InstalledAppScanner`: `nonisolated static` scan functions, a private
   `Sendable` struct nested in a `@MainActor` class, `Task.detached`.
   Runtime: `NSWorkspace.icon(forFile:)` off the main thread (documented
   thread-safe; `AppIconEncoder` already ran off main for the window list).
6. `AppIconImages`: `nonisolated(unsafe) static let` `NSCache`.
   `InstalledAppsLookup` is `@MainActor`, called from view properties only.
7. `DeckHandAppDelegate: NSPopoverDelegate` extension.

## Out-of-lane edits

Kept to one or two lines each; the design-audit lane may touch the same
view files for token substitutions (no overlap in the lines changed):
- Views, icon decode → `AppIconImages.image(for:)`: `Shell/AppDock.swift`,
  `QuickActions/QuickActionsPills.swift`, `QuickActions/AppSwitcherMenu.swift`,
  `AppShortcutsSheet.swift`, `StreamDeckGridView.swift`, `Deck/DeckKeyButton.swift`.
- Views, app lookup → `InstalledAppsLookup.byBundleID`: `Shell/PixelHandShell.swift`,
  `Surfaces/DeckSurface.swift` (also the `deck.render` signpost),
  `Deck/NowPageView.swift`, `QuickActionsBar.swift`, `Keyboard/TypePanel.swift`.
- `Surfaces/AskSheet.swift` (`paletteResults` calls the cached path),
  `Shell/AppSearchSheet.swift` (signpost).
- `Shared/PixelArt.swift` (`LivePixel`'s frame interval only).
- `DeckHandMac/MacMenuBarView.swift`, `Pairing/PairingMenuSection.swift`
  (the clocks only).
- Core `Assist/PaletteSearch.swift` and `Apps/AppSearch.swift` (search
  internals; public API only added to).

Lane: READY TO MERGE
