# Lane: loom-flaky (intermittent hang in the Loom test suite)

Branch `claude/pixelhand-lane-loom-flaky`, from `claude/pixelhand-integration`.
Source: "Mac build results (build 36)" in `STATUS.md`. On the first run,
`swift test --scratch-path .build-local` hung in `LoomKitTests` on "A live
connection is kept and the duplicate dropped even well outside any 3s window
(fragile-window regression)". The run timed out at 15 minutes with 420 of 480
tests passed. The rerun passed it in 5.0 s.

**Protocol unchanged (19).** No app or UI test changes. Platforms: Loom only
(macOS, iOS, visionOS behaviour of `LoomKit`).

## Cause

### Why a hang and not a failure

At build 36 (`fee91c8`) the test **already had `.timeLimit(.minutes(1))`**,
yet it ran for 15 minutes. Swift Testing's time limit cancels the test's task
and then **waits for it to return**. A task-group "timeout" does the same,
because leaving a group awaits every child. So the limit only works if every
wait in the test responds to cancellation. This test's waits didn't:

| Wait | Problem |
| --- | --- |
| `DedupAsyncBox.take()`: listener ready, accept (also `AsyncBox` / `AsyncPairBox` / `CallbackBox` in the lifecycle and integration suites) | Bare `withCheckedContinuation`. No cancellation handler, no deadline. If `NWListener` went `.failed`/`.cancelled`, or the loopback client never connected, nothing ever resumed it. |
| `withTimeout` helpers in `LoomKitTests` and `LoomTests` (task-group race) | When the sleep wins, the group still awaits the stuck child, so the "timeout" never returns. |
| `store.stop()` → `LoomConnectionHandle.disconnect()` | The goodbye frame (`openStream` / `send` / `close`) had no deadline. A stalled transport held `disconnect()`, and with it `stop()`, open forever. |

So a signal missed under load (the full suite runs suites in parallel; the
comment in the test notes earlier hangs on a 3-core runner) became a
15-minute hang instead of a 1-minute failure. The Mac log only shows that the
test started, so it can't say *which* of those waits stuck. The fix bounds
all of them, and each timeout now names the step that overran.

The 4 s wall-clock `Task.sleep` (the "outside the 3 s window" part) wasn't the
hang itself, but it made the test slow and timing-dependent. It's gone (see
below).

### A real race in the store (production)

While checking the code under test, I found a real race. It's separate from
the hang. `LoomStore.acceptIncomingSession(_:)` decides "is there already a
live connection for this peer?" and then registers. Between the two it
suspends: `resolveConnectedPeer`, `liveConnection`, and
`replaceExistingConnection`, which awaits `handle.disconnect()` across
several actor hops. Each incoming session is accepted in its own `Task`
(`onSession` in `performStart`). So the case this dedup exists for, a dial
racing its transports so that two sessions from one peer arrive together,
can interleave. If the peer's previous, dead link is still registered, both
arrivals pass the liveness check. Then either both register, or the later
one tears down the connection the earlier one just registered. That is the
reconnect churn the dedup was written to stop. `handleHostIncomingConnection`
has the same shape.

## Fix

### Production (`Sources/LoomKit`)

- **`LoomStore`: incoming sessions are admitted one at a time.**
  `enqueueIncomingAdmission(_:)` chains each admission behind the previous
  one, so check-then-register is atomic with respect to other incoming
  sessions. `acceptIncomingSession` and `handleHostIncomingConnection` both
  go through it. The dedup rule itself (liveness, not a time window) is
  unchanged.
- **`LoomStore`: injectable monotonic clock.** A new
  `now: @Sendable () -> ContinuousClock.Instant` init parameter (default
  `ContinuousClock.now`) stamps `registeredAt` and computes uptime for the
  retry policy. Behaviour is unchanged by default; tests move time without
  sleeping.
- **`LoomConnectionHandle.disconnect()`: goodbye delivery bounded to 2 s**
  (`goodbyeDeliveryTimeout`), using Loom's existing
  `withLoomThrowingTimeout`, which returns on its deadline even when the work
  ignores cancellation. The session is cancelled afterwards either way, so
  `disconnect()` (and `LoomStore.stop()`) always returns. Normal path
  unchanged. The doc comment says so.

### Tests

- **New `Tests/LoomKitTests/LoomKitTestWaits.swift`:**
  - `withLoomKitTestTimeout`, built on `withLoomThrowingTimeout`, which
    returns on the deadline no matter what.
  - `LoomKitTestMailbox`: buffered, resolves `nil` on cancel or close.
  - `LoomKitTestManualClock`.
  - `makeLoomKitLoopbackTCP()`: loopback listener + client. It fails fast if
    the listener fails, and every step has a deadline.
- **`LoomStoreIncomingDedupTests`:**
  - Suite-level `.timeLimit(.minutes(1))`.
  - Every network step, store call and snapshot read is bounded.
  - **The fragile-window test now advances the injected clock 4 s instead of
    sleeping 4 s.** It's deterministic and about 4 s faster.
  - **New regression test:** "Simultaneous reconnect sessions from the same
    peer replace a dead connection with exactly one live one". Exactly one
    connection survives; one session stays ready and the other is dropped.
- **Same hardening elsewhere:**
  - `LoomConnectionLifecycleTests`, `LoomKitIntegrationTests`: shared bounded
    loopback helper; the private boxes and the task-group `withTimeout` are
    gone.
  - `LoomStoreOverlayTests`: `withLoomKitTimeout` is now bounded.
  - Suite `.timeLimit(.minutes(1))` on the lifecycle, integration, overlay
    and start suites.
- **`LoomTests` (same pattern):**
  - `AsyncBox` (`LoomAuthenticatedSessionTests`) and `TransferAsyncBox`
    (`LoomTransferEngineTests`): `take()` now resolves `nil` after 20 s or on
    cancellation. About 20 `#require(await box.take())` call sites fail fast
    without being edited.
  - `LoomDiscoveryTests.withTimeout` and `LoomReliableChannelTests.awaitValue`
    use `withLoomThrowingTimeout`. `awaitValue` awaited `task.value` inside a
    group, which cancellation can't interrupt.
- **`LoomHostTests`:** `withTimeout` gets the same bounded change.

**Left alone, on purpose:**
- `LoomShellTests.withTimeout` has the same task-group shape. It's outside
  this lane's scope, and its file doesn't import `Loom` directly. It's worth
  the same one-line change later.
- `LoomStoreStartTests` waits on real Bonjour advertising through
  `store.start()`. It now has the suite time limit; its waits are Loom's own.
- The continuation boxes in `LoomTests` that wrap `NWConnection`
  send/receive completions resolve when the connection is cancelled or
  fails, so they aren't the unbounded kind.

## Proof

### Why not on Linux

Neither `LoomKitTests` nor `LoomTests` can build on Linux:
- `LoomKit` depends on `LoomCloudKit` (CloudKit).
- The suites use `Network` (`NWListener` / `NWConnection`).
- `Loom` itself imports `Security` unguarded
  (`LoomSessionSecurity.swift`). I tried a Swift 6.2 Linux toolchain:
  `swift build --target Loom` fails with `no such module 'Security'`.

So the affected suites need the Mac loop below.

### What ran on Linux (Swift 6.2, Swift 6 language mode)

A standalone harness package compiled the new primitives **copied verbatim
from this branch, not retyped**:
- `Sources/Loom/Internal/Utilities/LoomAsyncTimeout.swift`;
- the mailbox, manual clock and `withLoomKitTestTimeout` from
  `LoomKitTestWaits.swift`;
- the bounded `TransferAsyncBox`.

It also modelled the store's admission path, with `LoomStore`'s exact
`enqueueIncomingAdmission` body and the same suspension points. It builds
with **no warnings** under strict concurrency.

**Loop: 200 iterations, 200 passed, 0 failed.** Each iteration was a
separate `swift test` process under a 60 s cap. The slowest run took
1.16 s; all 200 took 208 s in total. Each iteration runs:

| Check | Result (every iteration) |
| --- | --- |
| Old task-group timeout with an operation that ignores cancellation | still running at 10× its own deadline, and again after cancelling it (`.timeLimit`'s move): **this is the hang** |
| `withLoomKitTestTimeout` with the same operation | returns `LoomKitTestTimeout` on its 50 ms deadline |
| Mailbox: value buffered, live, after close, after cancel (×200 inside the test) | all resolve; 500 concurrent sends delivered exactly once |
| `Mailbox.next` with nothing sent | fails within its timeout |
| Bounded `TransferAsyncBox` (×100 inside the test) | times out, honours cancellation, still delivers |
| Admission model, **no** serial chain, dead link still registered, two simultaneous arrivals (×2000) | **1734 / 2000 wrong** (two registered, or the live one killed); the race is real |
| Same, no prior connection (×2000) | 0 / 2000 wrong: registration happens before any suspension, so the race needs the reconnect case |
| Admission model **with** `LoomStore`'s serial chain (×2000) | **0 / 2000 wrong**, in every one of the 200 iterations |

This doesn't cover `NWListener`, real sessions or the real `LoomStore`.
Those need the Mac loop below.

### Mac command (run on the build Mac)

From the repository root. macOS has no `timeout`, so `perl` gives each run a
hard 3-minute cap. A hang shows up as `HANG/FAIL` with its log kept, instead
of stalling the loop.

```bash
swift build --build-tests --scratch-path .build-local

# 1. The dedup suite, 200 times (~1–2 s each now that the 4 s sleep is gone).
pass=0; for i in $(seq 1 200); do
  if perl -e 'alarm shift; exec @ARGV' 180 \
       swift test --skip-build --scratch-path .build-local \
       --filter LoomStoreIncomingDedupTests > /tmp/loom-dedup-$i.log 2>&1
  then pass=$((pass+1)); else echo "HANG/FAIL on run $i: /tmp/loom-dedup-$i.log"; fi
done; echo "dedup: $pass/200 passed"

# 2. The other hardened LoomKit suites, 50 times.
pass=0; for i in $(seq 1 50); do
  if perl -e 'alarm shift; exec @ARGV' 300 \
       swift test --skip-build --scratch-path .build-local \
       --filter 'LoomConnectionLifecycleTests|LoomKitIntegrationTests|LoomStoreOverlayTests|LoomStoreStartTests' \
       > /tmp/loomkit-$i.log 2>&1
  then pass=$((pass+1)); else echo "HANG/FAIL on run $i: /tmp/loomkit-$i.log"; fi
done; echo "loomkit: $pass/50 passed"

# 3. The whole package, 5 times, parallel as in build 36 (this is where it hung).
pass=0; for i in $(seq 1 5); do
  if perl -e 'alarm shift; exec @ARGV' 900 \
       swift test --skip-build --scratch-path .build-local > /tmp/loom-full-$i.log 2>&1
  then pass=$((pass+1)); else echo "HANG/FAIL on run $i: /tmp/loom-full-$i.log"; fi
done; echo "full: $pass/5 passed"
```

What to look for:
- **Expected:** 200/200, 50/50, 5/5 (480 + 1 new test = 481 per full run).
- **A step overruns:** the test now fails with "Timed out after 20 seconds
  waiting for <step>", which names the stuck step. File that, not a hang.
- **The process still hangs past its cap:** the main thread itself is
  blocked. Every test here is `@MainActor`, and identity creation runs
  keychain calls on the main actor; no Swift-level timeout can preempt that.
  Take `sample <pid of swiftpm-testing-helper / xctest> 10` before killing
  it, and attach the sample.

## Files

- `Sources/LoomKit/Internal/LoomStore.swift`: serial admission, injectable clock.
- `Sources/LoomKit/Public/LoomConnectionHandle.swift`: bounded goodbye; doc comment.
- `Tests/LoomKitTests/LoomKitTestWaits.swift`: new shared bounded-wait helpers.
- `Tests/LoomKitTests/LoomStoreIncomingDedupTests.swift`: injected clock, bounded waits, new race test.
- `Tests/LoomKitTests/LoomConnectionLifecycleTests.swift`, `LoomKitIntegrationTests.swift`, `LoomStoreOverlayTests.swift`, `LoomStoreStartTests.swift`: bounded waits, suite time limits.
- `Tests/LoomTests/LoomAuthenticatedSessionTests.swift`, `LoomTransferEngineTests.swift`, `LoomDiscoveryTests.swift`, `LoomReliableChannelTests.swift`: bounded waits.
- `Tests/LoomHostTests/LoomHostClientTests.swift`: bounded `withTimeout`.

Compile risk on the Mac (none of this could compile here):
- The `package`-level `withLoomThrowingTimeout` used from `LoomKit` and the
  test targets. `LoomKit` already uses `package` Loom symbols such as
  `LoomAsyncBroadcaster`.
- `.timeLimit` as a suite trait.
- The `async let` pair inside a `@Sendable` closure in the new dedup test.

Lane: READY TO MERGE
