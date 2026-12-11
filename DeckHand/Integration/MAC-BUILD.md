# Mac build, test and install — instructions for the Mac session

Cloud sessions write code but can't compile Xcode projects; the owner's Mac
is the build and verification gate. The owner has given full permission to
run commands on the Mac.

## Setup
1. `git fetch origin claude/pixelhand-integration` (head `291924a` or later).
   Work in a separate clean worktree on that branch. Leave other working
   copies (`~/Developer/DeckHand-build`, `~/Developer/DeckHand-review`) alone.
2. Read `DeckHand/Integration/STATUS.md`, `DeckHand/Integration/M0-FIXES.md`,
   `DeckHand/AppStore/MacBuildChecklist.md`,
   `DeckHand/AppStore/AppStoreConnectStatus.md`,
   `DeckHand/Release/RELEASING.md` §5 and
   `DeckHand/MenuBarStatusItems-macOS26.md`.

## What's on the branch (none of it compiled yet)
- Upstream Loom 2.2.16 merge with `DeckHandHandshakeTrustProvider` (keeps the
  Mac's Allow/Deny prompt), swift-nio-ssh ≥ 0.14.1, LoomHost thread-blocking
  fix.
- Rename to Pixel Hand: `com.widgetsflow.pixelhand` (iOS),
  `com.widgetsflow.pixelhand.mac`, container
  `iCloud.com.widgetsflow.pixelhand`, Bonjour `_pixelhand._tcp`. All
  registered in the developer portal, container assigned to both IDs.
- Sentry (`SENTRY_DSN` build setting, may be empty), privacy manifests, iPad
  `try!` fix, "Please update" protocol check.
- M0 fixes: remote-input validation (scroll crash), Show Desktop, Launchpad,
  duplicate-bundle-ID crash, mirror start race, pre-approval input gate.
- Sparkle 2 in the Mac app (inert while `SPARKLE_PUBLIC_ED_KEY` is empty;
  feed `https://pixelhand.app/mac/appcast.xml`).
- Website and support page for pixelhand.app.
- Two previously skipped Loom tests un-skipped.

## Build and test
1. Check Xcode → Settings → Accounts signs in for team `DD5AWPLT2V`
   (Mega Creations LLC).
2. `xcodegen generate` in `DeckHand/`; build the Mac app and the iOS app.
3. Fix compile errors with minimal, behaviour-preserving changes. Likely
   spots: the Loom merge, `DeckHandDiagnostics` (Sentry, Swift 6),
   `AppUpdater`, `PeerCompatibility`, and the Sendable notes at the end of
   `M0-FIXES.md`. One commit per fix; pull first; push to
   `claude/pixelhand-integration`.
4. `swift test --scratch-path .build-local` at the repo root with no
   `--skip`, then the app test target. Report counts; for any failure or hang
   say whether it's new or pre-existing, and fix it if the cause is clear.
5. Check whether the iOS Simulator boots now (earlier, CoreSimulator was too
   old for Xcode). If it does, do a first end-to-end pass against the Mac
   host on this machine.

## Install
Never use ⌘R in Xcode and never run the Mac executable directly: on
macOS 26+ that permanently breaks the menu-bar item.
- Mac: signed build, launch with `open "…/Pixel Hand.app"`. Ask the owner
  before moving the old `/Applications/Deck Hand.app` aside.
- iPad: `xcrun devicectl list devices`, build with
  `-allowProvisioningUpdates`, `xcrun devicectl device install app`, launch.
  Ask before removing the old Deck Hand app.
- New bundle IDs mean permissions must be granted again: Accessibility,
  Screen Recording, Automation, Notifications, Local Network; on iPad Local
  Network and Photos. Guide the owner.

## End-to-end check with the owner
You can't see the screens: ask the owner to confirm each item and record
pass / fail / not tested.
- Discovery; Allow/Deny prompt (Deny, 45 s timeout, prompt again after
  relaunch); taps made before approval are dropped.
- Trackpad, keyboard, scroll (including a fast flick), media keys.
- Show Desktop and Launchpad.
- Shortcut chips from real menus, dialog-button chips, delivery-receipt dots.
- Mirror, including two remotes at once.
- Region capture, OCR, annotation.
- Multi-display switching and Spaces.
- Menu-bar dot-hand icon; "Check for Updates…" (inert without a key is fine).
- Light and dark mode; iPhone and iPad layouts in both orientations.
- Sentry toggle.

## Simulators on the build Mac (VQ-001)
An iOS simulator reaches the Mac app on the same machine over loopback.
Since the QA flows lane, loopback counts as this same machine, not a
remote path: an unpaired simulator gets the usual Allow prompt, and
pairing by code works. Tunnels, Tailscale addresses and cellular are
still remote (paired and pinned only). The trust log says
"is on this Mac (loopback…)" for such a connection. Pair a simulator once
(Pair a device on the Mac, Enter code on the simulator); after that it
connects without a prompt.

## QA walks: iPad landscape and picking the Mac (VQ-092, VQ-096)
- **Landscape on iPad.** With the simulator's windowing on, the app stays a
  portrait window when the device rotates, so `test02` and `test11` (and
  the Macs sidebar, OR-04/05) captured portrait. Before a QA run, turn
  windowing off on each iPad simulator: Settings › Multitasking & Gestures
  › **Full Screen Apps**. It stays set for that simulator. Or let the walks
  do it: add `TEST_RUNNER_PH_QA_FULLSCREEN=1`, and `test02` and `test11`
  first set Full Screen Apps through the Settings app (a
  `fullscreen-missing-…` snapshot says if a step wasn't found). Put the
  simulator back to Windowed Apps or Stage Manager afterwards if the next
  check needs windows (the Stage Manager items, VQ-080/081).
- **Which Mac.** With another Mac on the network, set
  `TEST_RUNNER_PH_QA_MAC_NAME="Muhammad’s MacBook Pro"` (the start of the
  name is enough). `connect()` then taps that Mac's row, and never sends
  another Mac a request. Unset, it taps the first Mac, as before.
- **Unpaired simulators (VQ-103).** `connect()` never taps a Mac whose
  picker row doesn't say "paired", so the Mac is never left with an Allow
  prompt nobody answers:
  - With `TEST_RUNNER_PH_QA_PAIRCODE_FILE=<file>`, the walk pairs by code
    from the picker's Pair sheet (choosing the Mac on its "Pair with" row
    when several are listed). Open Pair a device on the Mac first and put
    its code in the file (any text; the digits after "Pairing code" are
    used, or the file's digits). The code goes out with the request, so the
    Mac doesn't ask. Later runs connect without a code.
  - Without it, each connect walk is skipped: a `skipped-unpaired`
    snapshot and a "SKIPPED: …" activity in the result bundle say why and
    how to fix it. The Mac-free walks (`test01`, `test03`, `test11`,
    `test13`) still run.
  - `TEST_RUNNER_PH_QA_ALLOW_PROMPT=1` keeps the old behaviour (tap the row
    and wait up to 90 s for someone to click Allow).
  - In every case, a request still waiting when `connect()` gives up is
    withdrawn (the approval card's Disconnect, or the toast's Cancel), and
    a `request-withdrawn` snapshot records it.

  To pair a fresh simulator (the iPad mini in build 24) once:

  ```sh
  echo "Pairing code 3523 2608" > /tmp/ph-code.txt   # from Pair a device
  TEST_RUNNER_PH_QA_PAIRCODE_FILE=/tmp/ph-code.txt \
  TEST_RUNNER_PH_QA_MAC_NAME="Muhammad’s MacBook" \
  xcodebuild test-without-building -project DeckHand.xcodeproj -scheme DeckHandiOS \
    -destination 'platform=iOS Simulator,name=iPad mini (A17 Pro)' \
    -only-testing:PixelHandUITests/PixelHandUITests/test15_PairUnpairedSimulatorByCode
  ```

Example:

```sh
TEST_RUNNER_PH_QA_MAC_NAME="Muhammad’s MacBook" \
TEST_RUNNER_PH_QA_FULLSCREEN=1 \
TEST_RUNNER_PH_QA_OUT=/tmp/shots \
xcodebuild test-without-building -project DeckHand.xcodeproj -scheme DeckHandiOS \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
  -only-testing:PixelHandUITests/PixelHandUITests/test11_Landscape
```

## Report
Append a dated "Mac build results" section to
`DeckHand/Integration/STATUS.md`: build status, test counts, fixes pushed,
end-to-end results, open bugs. Push, then give the owner a short summary.
The coordinating cloud session ("Deckhand project status review") reads that
section and routes bugs to cloud fix sessions.

## One build worktree (owner request, 2026-11-24: Mac storage)

All editing happens in cloud sessions; the Mac only builds and installs, so
it needs exactly **one** worktree. Every Mac build session and loop uses:

    ~/Developer/DeckHand-build/.claude/worktrees/pixelhand-build

- If it exists, reuse it: `git -C <it> fetch origin claude/pixelhand-integration && git -C <it> checkout -B pixelhand-build FETCH_HEAD`.
- If it doesn't, create it once:
  `git -C ~/Developer/DeckHand-build worktree add ~/Developer/DeckHand-build/.claude/worktrees/pixelhand-build origin/claude/pixelhand-integration`.
- Don't create other worktrees for builds. If a session was started in its
  own worktree, `cd` to the one above for the build.
- Build with `-derivedDataPath ~/Developer/DeckHand-build/.derived` so all
  builds share one DerivedData folder instead of one per worktree.
- **Exception:** the App Store Connect session (its own worktree) builds with
  `-derivedDataPath ~/Developer/DeckHand-asc/.derived`, so it never shares
  DerivedData with the build loop. Two rebuilds into one folder collide.
- Keep at most one previous app copy for comparison; delete older ones.

## Build loop (run with `/loop 1h …` in the Mac build session)

Every tick:

1. `git fetch origin claude/pixelhand-integration`, then read the last line of
   `DeckHand/Integration/STATUS.md` on that branch.
2. If it isn't `Status: READY FOR MAC BUILD (build N)`, or that commit is
   already built, reply "no new build" and stop.
3. Otherwise check out the head in your clean worktree, then:
   - `xcodegen generate`, then build both apps;
   - fix compile errors minimally (one commit each, pull first);
   - run `swift test --scratch-path .build-local` with nothing skipped, the
     PixelHandCore tests if `DeckHand/Core` exists, and `DeckHandTests`;
   - install signed builds (Mac via `open`, iPad via `xcrun devicectl` if
     unlocked);
   - run the checks the "Build N queued" section asks for that you can do
     yourself or from the simulator, and list hands-on checks for the owner
     without blocking.
4. Append "Mac build results (build N)" to `STATUS.md`: build, test counts,
   fixes pushed, checks, open bugs. Set the last line to
   `Status: BUILT (build N) — green` or `— N bugs`, and push.

Never commit the apps' pins into the repo-root `Package.resolved`.

## Typing walks check the Mac's front app (build 26)
Before each step that types on the Mac (`test04`, `test18`), the walk reads
the Type panel's "Typing into …" line. It skips the step, with a
`skipped-typing-front-app-…` capture, unless the scratch app is in front.
The scratch app is `TEST_RUNNER_PH_QA_SCRATCH_APP`, and defaults to
`TextEdit`. Keep a scratch TextEdit document in front. In build 25 the front
app changed mid-run and a walk typed "hello" into another app.
