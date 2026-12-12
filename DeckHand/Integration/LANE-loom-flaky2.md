# Lane: loom-flaky2 (Loom test flakes found in build 39)

Branch `claude/pixelhand-lane-loom-flaky2`, from `claude/pixelhand-integration`.
Source: "Mac build results (build 39), part 1" in `STATUS.md`.

**Protocol unchanged (19).** No app, Core or UI test changes. **No Loom source
changes**: both failures are test timing assumptions, not Loom bugs. Only two
Loom test files changed. Loom stays product-agnostic: no product names in the
code, comments, test names or commit message.

## Per-ID table

| ID | Status | Note | Files |
| --- | --- | --- | --- |
| F1 `LoomOverlayProbeServerTests.swift:16` `.timeout` | Fixed (test) | A fixed 2 s wall-clock budget on a probe whose server side hops to the main actor | `Tests/LoomTests/LoomOverlayProbeServerTests.swift` |
| F2 `LoomOrderedUnreliableSendQueueTests.swift:407/:411` payloads ≠ expected | Fixed (test) | Sleep-based ordering: "sleep 15 ms, expect no more sends" against a 50 ms burst timer. Reproduced on Linux; see Proof | `Tests/LoomTests/LoomOrderedUnreliableSendQueueTests.swift` |
| F3 Neighbours with the same pattern | Fixed (test) | Listed below | same two files |

## F1: overlay probe `.timeout`

**Cause: a test timing assumption.** The client's `.timeout` is
`LoomOverlayProbeClient.probe(timeout: .seconds(2))`. That budget covers the
loopback connect, the server's `Task` hop onto its actor, the frame read, and
the payload provider. The payload provider in `LoomNode.startOverlayProbeServer`
runs `await MainActor.run { self.publishedAdvertisement }`. The full package
runs suites in parallel, and many of them are `@MainActor` and make Keychain
identities on the main actor. Under the UI-walk load in runs 3 and 5, that
hop plus scheduling delays can exceed 2 s. The server was ready before the
probe (`start()` awaits `.ready`), so nothing is lost; it's only slow.

Not a Loom bug: production callers pass their own `probeTimeout`, and
reading the main-actor-isolated advertisement on the main actor is correct.
(A lock-protected snapshot would make probes faster under main-actor load. That's
an optional future change, not a fix, so I left it out of scope.)

**Fix (tests only):**
- The probe bound is now `probeTimeout = 20 s`, with a doc comment giving the
  reason. The tests check what the probe returns, not how fast it is; a
  healthy probe still returns in milliseconds.
- `reserveRandomPort()` picked a random port from 20000–60000 without
  checking that it was free (and wrapped that in a pointless task group). It's
  gone; both tests use the file's existing `reserveAvailableTCPPort` (an
  OS-assigned free port), excluding the default probe port.
- All three tests use `LoomIdentityManager.inMemory()` instead of a fresh
  Keychain identity. That's one less main-actor Keychain call per test, and
  no Keychain items left behind.
- Suite trait `.timeLimit(.minutes(1))`.
- Neighbour: "Failed overlay probe startup tears down the TCP advertiser"
  polled for the port to close with a 1 s bound. It still polls every 25 ms,
  but the bound is now 10 s, because listener cancellation is delivered on a
  global queue.

## F2: realtime display burst shaping

**Cause: a test timing assumption.** The test waited (by polling every 10 ms)
for the first 2 sends, slept 15 ms, then expected *exactly* 2. The burst timer
fires 50 ms after the 2nd send. If the test task wakes more than about 35 ms
late, which happens on a loaded machine, sends 3–4 (or all 5) are already
out. Line 407 fails, then line 411 fails the same way. That's exactly run 4's
failure.

**The source is correct.** I traced `drainBurstDelay`,
`recordBurstShapedSend` and `runBurstDrain`: once a burst reaches its cap at
send *k*, the next send is never earlier than `s_k + interval`. A burst only
restarts early after an idle gap of at least `interval`. So with a cap of
N = 2, any 3 consecutive send starts span at least one interval. That is the
property the test now checks.

**Fix (test only):** wait for all 5 sends, then assert on the recorder's send
times that `t[i] − t[i−2] ≥ interval − 20 ms` for every i. The 20 ms covers
preemption between the queue's own timestamp and the recorder's. The interval
is now 100 ms, so that tolerance stays small relative to it. The test runs in
about 0.2 s.

**Neighbours with the same pattern, fixed:**
- Four "…protected…" / "…sibling…inside protected overflow budget" tests
  slept 50 ms before `#expect(dropped.isEmpty)`. Under load that check could
  pass without testing anything. They now use `drainQueuedWork(on:)`, a
  barrier block on the queue's own `DispatchQueue`. Admission and queue-limit
  decisions happen inside the enqueue blocks, so after the barrier the
  negative check is meaningful. No sleep.
- The two deadline-pacing tests used a frame deadline of `+0.120 s`. If
  sending started more than about 110 ms late, the slack fell below the
  useful-gap floor and pacing switched off, so the gap check would fail. The
  gap is capped at 8 ms, so I widened the deadline to `+1.0 s` (commented).
  Pacing is the same; only the tolerance changed.
- The diagnostics test's deadline went from `+0.250 s` to `+5.0 s`. Those
  packets must be sent, not expire.
- "Ordered submitter expires stale…": the fixed 60 ms sleep is now
  `waitUntilUptime(passes: expiryDeadline)`, which uses the submitter's own clock.
- "Ordered submitter preserves protected…": the 20 ms sleep is removed.
  `LoomOrderedAsyncSubmitter.enqueue` admits or drops under its lock before
  returning, so the check is immediately valid.
- `waitForCounter` / `waitForRecordedPayloads` / `waitForDroppedPayloads`
  bounds go from 2 s to 10 s (`conditionTimeout`). They return as soon as the
  condition holds, so passing runs aren't slower.
- Left alone on purpose: the expiry tests with 25 ms deadlines *want* expiry,
  and load only makes that more certain. Their 500 ms sibling deadlines still
  resolve inside the 10 s wait either way.

## Proof

### Linux

Loom doesn't build on Linux (`Network`, `Security`, `Darwin`).
- `swiftc -parse` (Swift 6.2) passes on both changed files.
- **Harness.** A standalone package compiled
  `LoomOrderedUnreliableSendQueue.swift` and
  `LoomQueuedUnreliableSendOptions.swift` **copied verbatim**, plus
  `LoomQueuedUnreliableSendProfile`/`Limits` extracted verbatim from
  `LoomAuthenticatedSession.swift` and a two-line logger stub. Its test file
  held the **old** and **new** burst tests, also copied verbatim (helpers too).
  Each run was a separate process.

| Load | Old test | New test |
| --- | --- | --- |
| none | 20/20 pass | 20/20 pass |
| 12 busy loops, 4 cores, same priority | 100/100 pass | 100/100 pass |
| 16 busy loops, test at `nice 19` (starved) | **75 failures**; loop stopped early because each failing run waits out the 10 s bound (pass count not recorded) | **100/100 pass** (separate rerun) |

Under starvation the old test fails exactly as build 39 run 4 did (`saw
[5 payloads]` where 2 were expected); the new one doesn't.

The overlay probe test needs `NWListener`/`NWConnection`, so it couldn't run
here. It needs the Mac loop below.

### Mac command (run on the build Mac, under load: start a UI walk first)

From the repository root. `perl` gives each run a hard cap (macOS has no
`timeout`).

```bash
swift build --build-tests --scratch-path .build-local

# 1. The two suites, 50 times.
pass=0; for i in $(seq 1 50); do
  if perl -e 'alarm shift; exec @ARGV' 300 \
       swift test --skip-build --scratch-path .build-local \
       --filter 'LoomOverlayProbeServerTests|LoomOrderedUnreliableSendQueueTests' \
       > /tmp/loom-flaky2-$i.log 2>&1
  then pass=$((pass+1)); else echo "HANG/FAIL on run $i: /tmp/loom-flaky2-$i.log"; fi
done; echo "two suites: $pass/50 passed"

# 2. The whole package, 5 times (parallel, as in build 39).
pass=0; for i in $(seq 1 5); do
  if perl -e 'alarm shift; exec @ARGV' 900 \
       swift test --skip-build --scratch-path .build-local > /tmp/loom-full-$i.log 2>&1
  then pass=$((pass+1)); else echo "HANG/FAIL on run $i: /tmp/loom-full-$i.log"; fi
done; echo "full: $pass/5 passed"
```

Expected: 50/50 and 5/5, with the same test count per full run as build 39
(378 Swift Testing tests; no tests added or removed).
- If F1 still times out, the probe took more than 20 s, which isn't
  scheduling noise. Keep the log, and rerun that suite alone with
  `LOOM_LOG=transport` set to get the server's transport logs (the probe's
  own failure line is debug level).
- If F2 fails, the message lists the send times. A pair closer than
  `interval − 20 ms` would be a real shaping bug; file it.

## Re-check steps

Loom only, on the Mac: the command above. No iPad or iPhone steps; nothing
in the app changed.

## PixelHandUITests changes

None.

## Compile risks (most likely first)

1. `LoomOrderedUnreliableSendQueueTests`: default arguments
   `timeout: Duration = LoomOrderedUnreliableSendQueueTests.conditionTimeout`
   refer to a `private static` member from `private` methods. They have the
   same access level, so this should be fine.
2. `drainQueuedWork(on:)`: `withCheckedContinuation` with an explicit
   `CheckedContinuation<Void, Never>` type, resumed from `DispatchQueue.async`
   (Swift 6 sendability of the continuation is fine; it's `Sendable`).
3. `#require(sendTimes.count == payloads.count)` inside the burst test, and the
   string-interpolated `#expect` comment.
4. `LoomOverlayProbeServerTests`: `.timeLimit(.minutes(1))` as a suite trait
   (already used the same way in LoomKit suites), `Self.probeTimeout` from
   `@MainActor` test methods (a `Sendable` `Duration` static).

## Out-of-lane edits

None.

Lane: READY TO MERGE
