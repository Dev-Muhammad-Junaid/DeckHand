# Brief: the performance pass (both apps, after build 35)

Owner request (2026-11-30): "a major focus around performance… both apps
are performance optimized and using best available practices… Mac sync and
all the other stuff is spot on." It runs after build 35 merges, so it
measures the finished feature set.

## Part A: the cloud lane `perf` (code)
1. **Instrument first:**
   - Add `os_signpost` intervals in a `PixelHandPerf` subsystem (private, no
     user text) for:
     - a key press → the Mac's event posted;
     - a pointer move → `CGEvent` posted;
     - a live-sync edit → AX applied → the echo back on the iPad;
     - a mirror frame captured → encoded → sent → decoded → displayed;
     - connect and reconnect;
     - launch to first interactive;
     - Deck render; ⌘K palette search; app search.
   - Put a tiny `PerfBudget` table in Core with the targets below, and tests
     that the budgets exist.
2. **Audit and fix the hot paths, with evidence for each change:**
   - **Input:** coalescing of pointer and scroll events (no per-event
     allocations or JSON), use of unreliable versus reliable channels in
     Loom, Nagle and `TCP_NODELAY`, the batching window, and key repeat.
   - **Live sync:** AXObserver callback cost, debounce and throttle, diff
     size (send ranges, not whole text), main-thread hops, and the cost of
     reading big documents (cap the text window).
   - **Mirror:**
     - ScreenCaptureKit config (frame rate, `minimumFrameInterval`, queue
       depth, pixel format, scaling at the source to the iPad's view size);
     - VideoToolbox (real-time, low latency rate control, keyframe interval,
       hardware encode and decode);
     - back-pressure (drop frames, never queue);
     - pause when hidden, in PiP-only mode or when the app is backgrounded.
   - **SwiftUI on iOS:**
     - view invalidation (big `@Observable` models re-rendering the shell on
       every pointer or text tick);
     - `TimelineView` and animation cost (the live dot, `LivePixel`);
     - `.drawingGroup` or `.geometryGroup` use;
     - image decoding off the main thread (app icons, the 500-app catalog
       cached and downsampled).
   - **The Mac app:**
     - idle CPU (polling timers such as `ActiveAppMonitor`, `SpacesMonitor`,
       `PermissionsMonitor` and `RunningAppMonitor`: prefer notifications to
       polling);
     - the menu-bar panel's render cost;
     - the installed-app scan (cached, incremental).
   - **Energy:**
     - nothing runs on either side when no device is connected or the iPad
       app is backgrounded (except what PiP or Duo require);
     - Bonjour browse and advertise are scoped.
   - **Memory:** leaks and retain cycles in sessions and observers, and
     mirror buffer pools.
   - **Launch:** defer non-critical work (Sentry and StoreKit off the
     critical path, the catalog lazy).
3. **Tests:** Core micro-benchmarks for the pure hot paths (diff and
   reconcile, the fuzzy app-search ranking, the shortcut ranking, the
   protocol encode and decode) with regression thresholds that are lenient on
   CI.
4. Write `LANE-perf.md`: each finding with before and after evidence, what
   changed, and what needs Mac measurement. End with the line `Lane: READY
   TO MERGE`.

## Part B: Mac measurement (the Mac build session, on the build with the perf lane)
- Use Instruments: Time Profiler, the SwiftUI instrument, Allocations and
  Leaks, Energy Log (iPad), the System Trace for input latency, and Points of
  Interest for the signposts. Use the real iPad where possible and the
  simulator otherwise.
- **Measure, as p50 and p95 against these budgets:**

  | What | Budget |
  | --- | --- |
  | key press → Mac event, Wi-Fi | ≤ 30 ms p95 |
  | pointer move → Mac event | ≤ 20 ms p95 |
  | live-sync edit round trip | ≤ 120 ms p95 |
  | mirror glass-to-glass | ≤ 120 ms p95 at 30 fps or more |
  | Mac idle CPU (nothing connected) | < 1% |
  | Mac CPU (connected, mirror off) | < 5% |
  | Mac CPU (mirror on) | < 25% of one core |
  | iPad CPU (Pointer surface, idle) | < 3% |
  | iPad memory | < 250 MB with the mirror |
  | cold launch to interactive | < 1.5 s on the iPad |
  | reconnect after a Wi-Fi blip | < 2 s |
  | no leaks over 10 minutes of use | — |
- Record the results in STATUS.md as "Performance (build N)", with a table
  of measured against budget, and the traces summarised. Anything over
  budget becomes a P2.
