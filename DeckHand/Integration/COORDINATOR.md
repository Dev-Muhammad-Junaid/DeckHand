# Coordinator state (read and update on every coordinator tick)

> **Owner: the next Mac pass needs your Mac.** Builds 27 and 28 still owe the walks that type and click on the Mac, the protocol 16 checks and the final QA pass. When you can spare the Mac, unlock it, keep a scratch TextEdit document in front, keep the iPad unlocked on Wi-Fi, and let the Mac build loop run them.

> **Build 37 tested (2026-12-08):** Mac build green (Core 1889, app 8). The targeted walks, the visual guide (57 findings: 3 P1, 35 P2; `VISUAL-GUIDE-build37.md`) and perf Part B on the simulator are done. Three fix lanes (`b38-shell`, `b38-surfaces` and `b38-sync`) merged at `e5b15fc`. **Build 38 is queued**, and no lanes are running. Still owed on the real iPad over Wi-Fi: key and pointer latency, 30 fps mirror, reconnect, Energy Log, cold launch, 10-minute Leaks. **Plan to finish (owner, DECISIONS.md 2026-11-30 `60be328`; max 3 lanes at once):**
1. ~~Build 34 results →~~ merge live-sync-web and live-sync-loupe → **build 35** (done 2026-12-01; supersedes 34). Its "Mac should do" includes the **visual guide pass** (`BRIEF-visual-guide.md`: screenshots, the gallery Artifact, `VISUAL-GUIDE-build35.md`).
2. (started 2026-12-01) Once build 35 is merged and green on Linux: start the `perf` lane (`BRIEF-performance.md` Part A) and the `design-audit` lane (the code side of `BRIEF-visual-guide.md`), both from integration.
3. Merge perf and design-audit, then fix lanes for the VG, DA and perf findings → **build 36**. Its "Mac should do" adds `BRIEF-performance.md` Part B (Instruments against the budgets) and a re-check of the VG P1/P2 findings.
4. When build 36 is green with no P1/P2: the owner's final real-iPad testing, then release prep and the website update (not before).

> **Mac builds:** 15, 16, 18 and 19 built (19 with 5 bugs, fixed in build 21). The primary session or the owner's Mac session runs Mac builds.

## Needs the owner

- **Release prep (before submission):**
  - `https://pixelhand.app/mac` returns 404. It must serve the Mac download.
  - ~~App Review contact~~ set 2026-12-12 (copied from the owner's other apps).
  - ~~Paid Applications agreement~~ Active (checked 2026-12-12).
- **Keep the Mac unlocked and awake for walks.** The visual guide and perf Part B are done (build 37).
- **Real-iPad perf on Wi-Fi** (tracked for your final testing pass, after the last green build): key and pointer latency, 30 fps mirror, reconnect after a blip, Energy Log, cold launch with pre-main, and 10 minutes of use with Leaks.
- **Grant Screen Recording** to the Mac build session's terminal or Claude app (System Settings → Privacy & Security → Screen Recording), so visual guide part 2 can capture the Mac app's own UI.

- **Developer portal:** nothing needed. Automatic signing registered the App Group and the widget and share App IDs (builds 15 and 16).

- **App Store Connect:** done 2026-11-20 (see
  `DeckHand/AppStore/AppStoreConnectStatus.md`): app is Free; "Pixel Hand
  Pro" group with yearly ($19.99) and monthly ($2.99), 2-week trial, Family
  Sharing, 16-day grace period; URLs set; App Privacy published. Left for
  later: paywall review screenshot per subscription (needs a build with the
  paywall), App Review notes' demo video, Paid Applications agreement
  (with Apple), CloudKit schema deploy before release.

The owner approved the full program (see `DECISIONS.md`). A scheduled cloud
task starts a fresh coordinator session every 2 hours; it has no memory, so
this file is the memory. Update it, commit, and push on every tick that
changes anything. Keep at most 3 lane sessions running at once (the owner's
weekly usage limit is close).

## Active sessions

| Work | Session | Branch | Done when |
| --- | --- | --- | --- |
| Coordinator (cloud, self-waking via `send_later`) | session_01H5HwAUp6YcDNLee7GQSMJp | claude/pixelhand-integration | programme complete |
| Primary (cloud, owner-facing: the owner sends changes here) | "★ Pixel Hand · PRIMARY" | claude/pixelhand-integration | programme complete |
| Mac build loop (owner's Mac, Claude Desktop session "DeckHand MAC build loop", `/loop` every 30 min; the only Mac build loop since 2026-11-25) | local_d0e9b529 | claude/pixelhand-integration (worktree `pixelhand-build`) | builds when `STATUS.md` last line is `Status: READY FOR MAC BUILD (build N)` |
| App Store Connect round 2 (owner's Mac, `DeckHand/AppStore/BRIEF-asc-round2.md`) | owner's local session | — | the owner finishes the steps in App Store Connect. No TestFlight or App Review upload until release prep |












## Queue (start in order, max 3 running)

**Sill phase complete; roadmap + redesign phase started 2026-11-19.**
Design: Option A "Dock & Canvas", tickets in `DeckHand/Product/Design/05-Implementation-Plan.md`.

Next, in order (max 3 running, counting fix sessions):
1. Running: UX-004, UX-005/008 + Settings, UX-006/016/009. Next: UX-007
   arrangements (if UX shell didn't finish it), UX-010 onboarding + picker,
   UX-011 paywall, UX-012 Mac panel, UX-017 transitions, UX-018
   loading/empty/focus, UX-019 icon/launch/menu-bar hand, UX-013 a11y,
   UX-014 copy + shim removal.
2. UX-020 Deck 2 UI (D2/D3); the model and shell are both merged now.
3. App Intents / widgets / Control Center.
4. Multi-Mac (UX-030), sharing between paired devices (UX-031).
5. AI on-device first (UX-021, UX-022).
6. iPhone Duo two-pane (UX-040), PiP live screen (UX-041).

Lanes start only after Foundation is merged. Each lane: own branch from
`claude/pixelhand-integration`, follows `LANES.md` file ownership,
re-implements from Sill's behaviour (no copied code), runs PixelHandCore
tests on Linux, writes `DeckHand/Integration/LANE-<name>.md` ending
`Lane: READY TO MERGE`, no PR.

## Merge log

- 2026-11-17: build1 fixes merged (`dd7479b`); build 2 queued (`202984a`).
- 2026-11-18: build 2 green on the Mac (89 app tests). Foundation merged
  (`3789fab`); build 3 queued. Design strategy done
  (`claude/pixelhand-design-strategy`, board https://claude.ai/artifact/Aa8KTJubKeqahy3cmSjRTm).
  The scheduled fresh-session coordinator couldn't push (no repo source) and
  was deleted; coordination moved to a cloud coordinator session.
- 2026-11-18 23:32 UTC: coordinator tick 1. No lane ready; build 3 awaiting the
  Mac. Started lanes Network, Mac system control, Mirror (3/3 slots).
- 2026-11-19 ~11:50 UTC: tick 2. Merged Network (`9328dfe`, protocol 3), Mac
  system control (`9149e2a`, renumbered to 4) and Mirror (`10a79e3`,
  renumbered to 5; lock gate updated for `mirror.moveCursor` and
  `diagnostics`). Core 222 tests and the Linux type check are green. Build 4
  queued (`2464a70`); it replaces build 3, which was never built. Started
  Mirror 2, iOS interaction and Pairing. Swift 6.2 is installed at
  `/opt/swift-dl` in this container.
- 2026-11-19 ~13:30 UTC: tick 3. Merged Mirror 2 (`5347488`, protocol 6),
  iOS interaction (`affbde8`, renumbered to 7) and Pairing (`6341278`,
  renumbered to 8). Added `NSCameraUsageDescription` (iOS, for QR), and
  `ControlReceiver` now withholds typed text, clipboard text and pairing codes
  from the log. Core 368 tests and the Linux type check are green. Build 5
  queued (`cfa4b0f`), replacing 4. No Mac results yet. Started Mirror window,
  Network VPN and Store.
- 2026-11-19 ~17:10 UTC: tick 4 (delayed: the account hit its usage limit
  ~14:05; it reset by ~17:00). Merged Mirror window (`f3689c7`, protocol 9,
  clean). Core 389 tests and the type check are green. Build 6 queued
  (`a05e0a7`), replacing 5. Network VPN and Store had failed at the limit
  with nothing pushed; told both to resume. Started Audio (S17). No Mac
  results yet.
- 2026-11-19 ~18:50 UTC: tick 5. Merged Network VPN (protocol 10, clean;
  Loom changes stay product-agnostic), Audio (renumbered to 11) and Store
  (`project.yml` StoreKit config applied). Core 497 tests and the type check
  are green. Build 7 queued: the whole Sill phase. Roadmap waits for a green
  Mac build; ticks are now every 180 min.
- 2026-11-19 21:47 UTC: tick 6. Nothing new. Build 7 is still waiting. The
  recorded Mac loop session is archived, so no Mac will build until the owner
  starts a new Mac session with the `/loop` line at the top.
- 2026-11-19 ~22:55 UTC: the primary session reported build 7 green on the
  Mac (`2d14aff`, 5 compile fixes; 2 bugs that are Simulator-only or a flaky
  test) and passed the redesign gate. It started the build 7 fix session and
  recorded App Store Connect done (`7404f08`). The owner is testing by hand;
  ticks are every 60 min while work runs. Merged the design-strategy docs
  (`d38f34e`). Started Design foundation and Deck 2 model (3 running,
  counting the fix session).
- 2026-11-19 ~23:30 UTC: primary session merged build7-fixes, design-foundation
  and deck2-model (all marked READY TO MERGE) and queued build 8. No lane
  sessions running now; start the next redesign/roadmap lanes.
- 2026-11-19 ~23:50 UTC: the primary session merged build7-fixes,
  design-foundation and deck2-model and queued build 8 (`72de5cb`, protocol
  12). On its request, started the screens the owner touches: UX Pointer, UX
  shell (dock, strip, header, Settings) and UX Screen.
- 2026-11-23 18:55 UTC: the coordinator tick queued for 2026-11-20 00:55 was
  delivered almost 4 days late. All three UX lanes had failed at about
  2026-11-19 23:54 (most likely the usage limit), one commit each. I sent
  each one a message to resume from its last push. Build 8 still has no Mac
  results.
- 2026-11-23 ~19:00 UTC: UX Pointer finished; merged it clean (protocol 12,
  Core 571 tests, type check clean) and queued build 9. Its follow-ups:
  UX Screen should anchor the floating tile clear of the click strip;
  UX shell should move the keyboard button into the app dock.
  Started UX onboarding (UX-010, UX-011) in the free slot.
- 2026-11-23 ~19:00 UTC: merged UX Screen (UX-006, UX-016; protocol 12;
  Core 586 tests; type check clean) and queued build 10. UX-009 and the
  floating tile vs Pointer click strip overlap went to a new UX capture
  lane. Running: UX shell, UX onboarding, UX capture.
- 2026-11-23 ~19:05 UTC: merged the UX Screen tile fix (`23f9cbe`) and UX
  shell (UX-005, UX-008, Settings; Core 603 tests; type check clean; lock
  banner kept). Queued build 11. UX-007 arrangements are next.
  Started UX arrangements (UX-007). Next in line: UX-020 Deck 2 UI, then UX-012 Mac panel, UX-017/018/019, UX-013, UX-014.
- 2026-11-23 ~19:25 UTC: merged UX capture (UX-009 and a keep-out based
  tile placement, which replaces Screen's fixed band because it also covers
  the keyboard button and pad resizes). Core 622 tests; type check clean.
  Queued build 12.
  Started UX Deck 2 UI (UX-020). Running: UX onboarding, UX arrangements, UX Deck 2.
- 2026-11-24 ~00:00 UTC: the 19:55 tick reached the coordinator only at
  23:52. All three lanes had finished by about 19:45. Merged UX onboarding,
  UX arrangements and Deck 2 UI. Fixed the conflict in the shell's deck slot:
  it now shows DeckSurface with the inset applied. Core 661 tests pass; the
  type check is clean. Queued build 13. Next: UX-017 transitions with
  UX-018 loading/empty/focus, UX-012 Mac panel with UX-019 icon/menu-bar
  hand, UX-021 suggest a deck (on-device AI), then UX-013 a11y, UX-014 copy
  and shim removal, App Intents/widgets, multi-Mac, sharing, Duo, PiP.
  Started UX motion, UX Mac and UX suggest.
- 2026-11-24 ~01:00 UTC: merged UX motion, UX Mac and UX suggest, all
  clean. Applied UX Mac's `UILaunchScreen` plist keys. Core 702 tests and
  the type check are green. Queued build 14. Next: UX-013 accessibility
  pass and UX-014 copy + shim removal, App Intents/widgets/Control Center,
  UX-022 Ask, then multi-Mac (UX-030), sharing (UX-031), Duo (UX-040) and
  PiP (UX-041).
  Started Intents, Multi-Mac and Ask. Still queued: UX-013 a11y, UX-014 copy + shim removal, sharing (UX-031), Duo (UX-040), PiP (UX-041).
- 2026-11-24 ~10:20 UTC: the 02:30 tick ran late. Merged Ask, Multi-Mac
  and Intents, all clean. Applied the widget extension target, the App
  Group capability and the entitlement. Core 781 tests pass; type check
  clean. Queued build 15. Remaining: UX-013 accessibility, UX-014 copy and
  shim removal, sharing between paired devices (UX-031), iPhone Duo panes
  (UX-040), PiP live screen (UX-041).
  Started Sharing, Duo and PiP. Last up after these: UX-013 a11y and UX-014 copy + shim removal (one lane), then the final review page.
- 2026-11-24 ~11:25 UTC: build 15 was **green on the Mac** after 6 compile
  fixes. It's installed on the owner's Mac and iPad. No owner findings yet.
  Merged Duo, PiP and Sharing, all clean. Applied the Share extension
  target and the iOS/Mac plist keys. Core 851 tests pass; type check clean.
  Queued build 16. Lanes stay paused until the owner's build-15 findings
  are in and routed to a fix session. Then the last lane (UX-013 + UX-014)
  and the review page.
- 2026-11-24 16:10 UTC: builds 15 and 16 are green on the Mac. No owner
  findings yet. The primary queued build 17 (Unlock Pro for testing). I
  lifted the pause and started the last lane, UX polish. Couldn't message
  the primary (it needs a trusted device), so this file is the update. After
  UX polish merges and a Mac build is green: the review page, then
  PROGRAMME COMPLETE.
- 2026-11-24 ~16:35 UTC: primary session merged UX polish (last queued lane)
  and queued build 18 (build 17 + UX polish). Every planned lane is merged.
  Remaining: green build 18, owner testing and fixes, release prep.
- 2026-11-24 17:15 UTC: the primary merged UX polish (`7175fb7`) and queued
  build 18 (`f8eae4d`: Unlock Pro for testing + UX polish). **Every lane is
  merged.** No lanes are running. Linux Core tests and the type check are
  green on the merged state. Waiting for "Mac build results (build 18)" and
  owner findings. If build 18 is green with no open findings, publish the
  review page and mark PROGRAMME COMPLETE.
- 2026-11-24 ~19:00 UTC: build 18 green and installed (primary session).
  The owner found many rough edges. The primary queued a visual QA run;
  waiting for `VISUAL-QA-build18.md` before starting up to three fix lanes.
- 2026-11-24 23:45 UTC: the build 18 visual QA landed: 82 findings (P1 13,
  P2 43, P3 26). Split them by area into QA fix lanes A (surfaces, 33),
  B (flows, 29, starting with VQ-001, which blocks simulator QA) and
  C (identity, 20). Each does P1 → P2 → P3 and reports per-ID status. No
  owner findings yet beyond the QA run.
- 2026-11-25 00:50 UTC: QA lanes A, B and C were ready, and I merged them:
  - A merged cleanly.
  - B conflicted in `ShellHeader`: kept A's folding More menu and B's default-capture menu.
  - C conflicted in a `MirrorPaneChromeTests` expectation: word-boundary cut plus curly apostrophe gives "JUNAID’S".

  Added `SettingsDiagnosticsSection` to Settings with a glyph header. Core has 916 tests, all passing; the type check passes. **Build 19 queued** (`6e8f18e`), with protocol 14 (8-digit codes, `pairing.refused`).
- 2026-11-25 01:10 UTC: `OWNER-REVIEW-visual-qa-build18.md` (OR-01 to OR-16) had arrived just before the QA lanes started, and they covered only part of it. Started three owner-review lanes for the rest: or-ios-chrome, or-canvas and or-mac-panel. OR-16 is parked under Needs the owner. After these merge: build 20, then the visual QA re-run, then the review page.
- 2026-11-25 ~02:05 UTC: primary session merged or-ios-chrome, or-canvas
  (resolved MacsSidebar/PixelHandShell conflicts; kept 24 pt padding) and
  or-mac-panel; queued build 20. Started the build 19 fix session
  (branch `claude/pixelhand-lane-build19-fixes`); merge it as build 21.
- 2026-11-25: owner answered OR-16 (recommendations; see DECISIONS.md).
  Primary session started lane `claude/pixelhand-lane-or16-picture-pointer`.
- 2026-11-25 02:20 UTC: the primary reported three things, all confirmed in
  the repo: it merged the three owner-review lanes (build 20, `8b1c250`),
  recorded the OR-16 answers, and started the build19-fixes and OR-16 lanes.
  I merged build19-fixes. Core has 992 tests, all passing, and the type check
  passes. **Build 21 queued** (`c993044`), replacing build 20, which was not
  built. Next: the OR-16 lane, then build 22, the visual QA re-run and the
  review page.
- 2026-11-25 02:35 UTC: OR-16 ready. Merged it (`bca7639`): the UI test
  conflicted only on numbering, so OR-16's walk is now test16. Core has 1018
  tests, all passing, and the type check passes. **Build 22 queued**,
  replacing build 21. No lanes are running. Waiting on the Mac build, then
  the visual QA re-run.
- 2026-11-25 12:00 UTC: build 22 built first time on the Mac.
  - The Mac session also fixed my OR-16 merge, which had dropped the closing
    brace of `test15` in the UI tests. That's a lesson: check brace balance
    after resolving Swift conflicts.
  - Core 1018/1018, Loom 477, DeckHandTests 8/8.
  - Passed: VQ-001, capture errors, iPad-as-Mac.
  - 3 P2 bugs: Try again during a slow first start, the AX3 pill cutting
    the name mid-word, and the AX3 lock banner overlapping the header.
  - Not checked yet, because the Mac locked partway through: OR-16 and the
    deck tile. The iPad is still on build 20.

  Started the build22-fixes lane (`BRIEF-build22-fixes.md`).
- 2026-11-25 13:05 UTC: build22-fixes ready.
  - It touched Loom: `LoomStore.start()` is single-flight, CloudKit runs
    after advertising, with DocC and tests. I checked that the Loom diff
    doesn't mention the product.
  - Merged at `0f92060`. Core has 1031 tests, all passing; the type check
    passes; the UI tests' braces balance.
  - **Build 23 queued**, with the full VQ and OR visual QA re-run. Loom
    tests must run on the Mac.
- 2026-11-25 17:10 UTC: build 23 built first time.
  - Core 1031, Loom 480 (the new start suite passes), DeckHandTests 8.
  - Visual QA re-run in two passes:
    - VQ-001…082: 51 pass, 4 fail, 27 not checked.
    - OR: 10 pass, 6 not checked.
    - 15 new findings: VQ-083…097.
  - Build 22's three bugs pass, and OR-16 passes by hand.
  - Started the qa23-fixes lane (`BRIEF-qa23-fixes.md`) for the 19 failed
    and new IDs.
- 2026-11-25 21:10 UTC: qa23-fixes ready.
  - 19 IDs: 17 fixed and 2 partly fixed (the fades).
  - No protocol or Loom change.
  - Merged at `d1aaa06`. Core has 1058 tests, all passing; the type check
    passes; the braces balance.
  - **Build 24 queued**, with the final QA pass, including the areas never
    checked: landscape and the sidebar, widgets, transfers, dark mode.
- 2026-11-26 03:15 UTC: build 24 is in progress on the Mac (compile fix `7b205ca`). Its results and the final QA haven't arrived yet. Noted under Needs the owner that the walks need the Mac.
- 2026-11-26 12:40 UTC: build 24 is green after one compile fix (memberwise
  argument order).
  - Core 1058, Loom 480, DeckHandTests 8.
  - Final QA: all 20 qa23 IDs pass; VQ 74 pass, 1 fail, 22 not checked;
    OR 12 pass, 4 not checked.
  - Newly checked: landscape, the sidebar, widgets and dark mode.
  - Open: VQ-100, 098, 099, 066 (P2) and VQ-101…103 (P3).
  - The real iPad isn't reachable (CoreDevice 4016), so transfers (OR-13)
    are still unchecked. Started the last fix lane, qa24-fixes.
- 2026-11-26 12:55 UTC: the primary reported that the owner tested build 24
  on the iPad and found OT-1…5 (now in STATUS.md). The primary started lane
  owner24 for them. I told qa24-fixes to stay out of the dock, keyboard,
  Type, Ask and handle files. Both lanes merge into one build 25.
- 2026-11-26 13:00 UTC: qa24-fixes merged (`00bc3c0`). It stayed out of the
  owner24 files. Core has 1083 tests, all passing; the type check passes;
  the braces balance. Build 25 waits for owner24, then gets queued as one
  build.
- 2026-11-26 13:45 UTC: the primary merged owner24 (`eec7022`) and queued build 25 (`c9b87da`). Confirmed in the repo. Waiting on the Mac.
- 2026-11-26 14:50 UTC: build 25 built first time.
  - Core 1133, Loom 480, DeckHandTests 8.
  - The iPad got it this time.
  - OT-1…5 pass, and VQ-066/098/099 pass.
  - Bugs: 1, the Type panel hidden behind the keyboard in portrait (P1);
    2, Ask keeping the old text (P3).
  - The owner added OT-6…8. The primary started owner25 for them.
  - I couldn't message the primary (untrusted device), so I sent both bugs
    to the owner25 session directly, because they're in its files.
  - I added the walk guard myself (`58d9204`): it checks the Mac's front
    app before typing.
- 2026-11-26 15:20 UTC: owner25 is ready (OT-6…8 plus both build 25 bugs;
  protocol 15). Merged it (`45e9e7d`). Core has 1180 tests, all passing; the
  type check passes; the UI tests parse and balance. **Build 26 queued**,
  with the final QA pass.
- 2026-11-26 16:20 UTC: the primary reported that the owner tested build 26 on the iPad (OT-9…13; confirmed in STATUS.md) and started lane owner26. The Mac's build 26 results haven't arrived; it pushed one walk fix, `a2f4adf`.
- 2026-11-26 16:55 UTC: the primary merged owner26 (`62ca293`) and queued build 27 (`e017feb`, protocol 16). Confirmed in the repo. Started the paste-control lane for the follow-up the primary asked for (`DECISIONS.md`: the Clipboard chip uses PasteButton).
- 2026-11-26 17:55 UTC: the primary merged paste-control into build 27 (`20be05f`, `66c9a53`). Waiting on the Mac.
- 2026-11-26 19:10 UTC: build 27 built and installed; only the walks that send nothing to the Mac ran (the owner was using it). 5 bugs, plus 4 open VQ items from build 26. The primary started lane build27-fixes. Added the owner note at the top.
- 2026-11-26 19:50 UTC: the primary merged build27-fixes (`b56c73c`) and queued build 28 (`d8ad7bd`). Confirmed in the repo. The owner's build 27 findings OT-14…18 are with the primary's lane owner27. Live-text-sync R&D is design only: not to merge.
- 2026-11-26 21:00 UTC: the primary folded owner27 into build 28 (`7fc7d2f`). The Mac is rebuilding (compile fix `5348ee6`). Nothing to merge here.
- 2026-11-26 21:05 UTC: the owner approved live-sync R&D. The primary merged the docs (`fb0fa77`) and recorded the decisions (`1fbd090`), and started lanes caret-joystick and live-sync. Neither branch is pushed yet. Merge order: joystick, then live-sync, then build 29.
- 2026-11-26 22:05 UTC: the primary merged caret-joystick and live-sync and queued build 29 (protocol 17). Build 28 had 8 bugs; the primary started lane build28-fixes for them. Next: merge it, then build 30.
- 2026-11-26 22:30 UTC: the primary merged build28-fixes. Build 30 gets queued after build 29's Mac results, which are in progress (live-sync compile fixes at 22:12).
- 2026-11-27 00:00 UTC: build 29 built after 2 Mac compile fixes. Core 1399, Loom 480, DeckHandTests 8. The walks that send nothing to the Mac show no new failures; the Mac walks need the owner. Renumbered the duplicate test27 (`61c69c3`). **Queued build 30.** Core has 1418 tests, all passing.
- 2026-11-27 09:25 UTC: build 29's Mac and live-sync walks ran (`bcf6c2a`). The joystick and type-on-Mac sync pass. Edit-from-iPad fails (bug 9, P1). The primary started live-sync-edits. Build 30 is still unbuilt.
- 2026-11-27 12:20 UTC: the primary folded live-sync-edits into build 30 (`99965a0`). Waiting on the Mac.
- 2026-11-28 01:50 UTC: build 30 built.
  - Core 1445 after one TextRange test fix; Loom 480; DeckHandTests 8.
  - The walks that send nothing to the Mac: 16/16 on both devices; test22–24 finally pass.
  - Mac walks: the joystick, type-on-Mac sync and Save as key pass.
  - test29/test30 fail: in iPad portrait the Type panel goes under the keyboard (P1). Nothing was garbled, but nothing was delivered either.
  - Started build30-fixes (`BRIEF-build30-fixes.md`).
- 2026-11-28 02:55 UTC: build30-fixes ready. Merged at `57f6418`; Core has 1458 tests, all passing; the type check passes; the UI tests parse and balance. **Build 31 queued.**
- 2026-11-29 19:15 UTC: build 31 built and installed.
  - The owner tested on the real iPad and passed most of the A–E checklist: live sync in TextEdit and Notes, Mac wins on conflicts, the password field, the loupe, the joystick.
  - 11 bugs (`cff138d`); the P1 is the Mac's password shown in plain text.
  - The primary started lanes secure-entry, owner31-mac and owner31-typepanel.
- 2026-11-29 20:22 UTC: all three lanes were READY TO MERGE. Merged in the primary's order:
  - secure-entry `be74c86`; owner31-mac `d190b99`; owner31-typepanel `a9d6d65`.
  - Conflicts were resolved with secure entry first: the field keeps the caret at the end and sends no blind plan.
  - UI tests renumbered test31–34.
  - Core 1550/1550 passes; the type check passes; the UI tests parse and balance.
  - **Build 32 queued.**
- 2026-11-29 22:30 UTC (owner's 30 Nov): the owner approved the deck rethink (DECISIONS.md; `Product/Design/08-Deck-Rethink.md`; page https://claude.ai/artifact/PN8hPaS1TcmnhgUt6aP23g). Started wave 1: polish33, smart-shortcuts, shell-edges (`d680552` briefs). Wave 2 (actions-palette, deck-now) starts when smart-shortcuts merges.
- 2026-11-29 23:35 UTC: wave 1 all READY. Following the primary: integration keeps build 32 as queued. Merged smart-shortcuts, shell-edges and polish33 on a local staging branch (one `ContextChip.swift` conflict resolved by keeping both: `DeckKeySpeech.value(...)` and `identifier`). Core 1605/1605 passes; the type check passes; the UI tests parse, balance, and have no duplicate names. Staging isn't pushed (pushing a new branch needs the owner's permission). Wave 2 started from integration plus the three lane branches (briefs `751e488`, docs only).
- 2026-11-30 00:40 UTC: actions-palette (`e8cfde0`) and deck-now (`7f49b08`) are READY. Merged both on local staging:
  - The UI tests conflicted (the hunks split a function). I applied deck-now's diff onto actions-palette's file instead; it parses and balances, test43–49 are unique.
  - I added `showDeckPages()` to `test44`, because the Deck now opens on Now.
  - Core 1666/1666 passes; the type check passes. Protocol is still 17.
  - Follow-up for a later lane: the Scroll up/down Deck key isn't wired to polish33's `DeckScrollRepeater` (that needs a new Action kind).
  - Build 32 still has no Mac results.
- 2026-11-30 06:40 UTC: the Mac pushed build 32 compile fixes (`a8c3ac6`…`0078f7d`), but no results yet. Merged them into local staging (`411aeae`) cleanly; Core 1666/1666 passes and the type check passes.
- 2026-11-30 19:10 UTC: build 32 BUILT with 0 bugs (`be4800f`; walks and owner re-check pending).
  - Merged the five deck-rethink lanes into integration from local staging (`52d7760`), in this order: smart-shortcuts, shell-edges, polish33, actions-palette, deck-now. The conflict resolutions and the Mac's build 32 compile fixes are included.
  - Core 1666/1666 passes; the type check passes; the UI tests parse and balance.
  - **Build 33 queued.**
- 2026-11-30 20:45 UTC: build 33 BUILT (`12c69d3`; two Mac compile fixes, `1032f12` and `968003d`); all tests pass.
  - The build 32 simulator walks found a P2 regression: the iPhone Live panel has no Accept (`test22`). They also found a P3: a second device gets no "Mac in use" message.
  - Started build33-fixes (brief `a2b4aa5`), which also wires the Scroll up/down keys.
  - Walks and the owner re-check are still pending.
- 2026-11-30 21:55 UTC: the build 33 walks are in (`771895c`).
  - Secure entry verified on both simulators.
  - Bugs: B (P2), C, D, E, plus shell/Deck items to check; many failures are walks still using the old tab IDs.
  - Merged build33-fixes (`8d67dc4`); Core 1675/1675 passes; the type check passes; the UI tests parse and balance with unique names.
  - Started b34-typepanel and b34-deck (briefs `e6a4c1b`).
  - Build 34 will be queued once both are READY.
- 2026-11-30 23:05 UTC: b34-typepanel (`03f35d3`) and b34-deck (`fa133a6`) are READY; merged at `2db014b` and `5918ef0`.
  - The UI test conflict: I applied b34-deck's diff, then inserted its `test56`–`test59` block after `test53`. It parses and balances, the names are unique, and the helpers are defined once.
  - Core 1704/1704 passes; the type check passes.
  - **Build 34 queued.**
- 2026-11-30 23:10 UTC: the primary started live-sync-web (phase 2) and live-sync-loupe (phase 3), both from build 34. They're in the table; they batch into build 35 after build 34's Mac results.
- 2026-11-30 23:40 UTC: the owner set the finishing order (DECISIONS.md `60be328`): build 35 (live sync phases 2 and 3, plus the visual guide pass on the Mac); then the perf and design-audit lanes; then fixes → build 36 (Instruments against the budgets); then the owner's final testing, release prep and the website. Recorded in the top note.
- 2026-12-01 02:15 UTC: live-sync-web and live-sync-loupe are both READY. Build 34 still has no Mac results.
  - Pre-merged both on local staging (`17a4bcf`).
  - Both bumped the protocol to 18. Renumbered: web = 18, loupe = **19**. Updated the `PixelHandProtocol` history and `PROTOCOL.md` (loupe row 19; the input/system domain rows combined), and set `expectedCaseCount` = 67 (64 + 2 + 1).
  - Fixtures re-recorded at v19 (`PH_RECORD_FIXTURES=1`). `run.sh` gets both files.
  - UI tests: applied the loupe diff; the loupe walk renamed to `test61_LoupeTapAndDrag` (web keeps `test60`).
  - The web lane's version test now accepts ≥ 18. `TextRange` is qualified in `LiveSyncWebTests`.
  - Core 1798/1798 passes; the type check passes; the UI tests parse and balance.
- 2026-12-01 17:00 UTC: still no build 34 results (about 18 h). Logged under Needs the owner. Build 35 is still green on local staging.
- 2026-12-01 20:47 UTC: following the primary's change of plan (the Mac never picked up build 34):
  - Merged live-sync-web and live-sync-loupe into integration from staging (`6c4c58c`), with protocol 18/19, the fixtures at v19 and `test60`/`test61`.
  - Core 1798/1798 passes; the type check passes; the UI tests parse and balance.
  - **Build 35 queued, superseding 34** (`1372435`). Its "Mac should do" has build 34's checks, live sync phases 2 and 3, and the visual guide pass.
  - Started the perf (`BRIEF-lane-perf.md`) and design-audit (`BRIEF-lane-design-audit.md`) lanes.
- 2026-12-01 21:00 UTC: design-audit READY. Merged at `d579e79` and folded into build 35 (mechanical tokens and 58 IDs).
  - Core 1801/1801 passes; the type check passes.
  - Its ~22 proposed P2 and 24 P3 findings went to a new `da-fixes` lane (brief `f703c90`). It settles the terminology: Screen, pointer, Forget, "Deck and Actions".
  - Running: perf and da-fixes. Build 35 is still waiting on the Mac.
- 2026-12-01 22:10 UTC: perf (`3675aab`) and da-fixes (`4f12eba`) are READY and merged.
  - The only conflict: perf had edited four classic-layout files that da-fixes deleted (DA-029). The deletion stands; no references remain.
  - Core 1858/1858 passes; the type check passes; the UI tests parse and balance.
  - The Mac still hadn't built 35, so **build 36 is queued, superseding 34 and 35**. Its Mac pass has the walks, the visual guide and perf Part B.
  - That folds plan steps 3–4 together: the VG and perf findings → fix lanes → build 37.
  - No lanes are running.
- 2026-12-02 08:10 UTC: the Mac loop is back. Build 36 BUILT with no fixes and all tests pass (Loom had one intermittent hang on the first run).
  - The walks ran against a locked Mac, so they're not representative; no bugs filed. Waiting for the owner to unlock the Mac for the rerun.
  - Follow-up (Loom, product-agnostic): give the `LoomStoreIncomingDedupTests` fragile-window test a timeout, or look at what it waits on.
- 2026-12-02 15:15 UTC: build 36 rerun with the Mac unlocked (`d57c062`).
  - Secure entry ✓. iPad 29/37 and iPhone 28/37 on the walks that send nothing to the Mac.
  - Bugs: B still open (P2), the `test28` Mac→iPad sync regression, the iPhone tab bar hit test, and iPad pill/handle → sidebar.
  - Started `b37-livesync` and `b37-shell` (briefs `536ea04`).
  - Owner rule from build 37: targeted walks; list them in each "Build N queued".
- 2026-12-02 16:20 UTC: b37-livesync (`3c730c3`) and b37-shell (`6abe145`) are READY; merged at `451f644` with no conflicts.
  - Core 1889/1889 passes; the type check passes; the UI tests parse and balance with unique names.
  - **Build 37 queued** with the targeted walk list.
  - `test28` is only partly explained; the new logs should show the cause on the Mac run.
- 2026-12-06 18:50 UTC: the primary started `loom-flaky` (the build 36 Loom test hang). It merges into build 37 if the Mac still hasn't started 37. Build 37 has waited 4 days for the Mac.
- 2026-12-06 19:40 UTC: loom-flaky is READY; merged into build 37 at `0dae0dd` (the Mac hadn't started 37). The Loom diff has no product names and the public API is unchanged. Core and the type check are green. The STATUS build 37 entry asks for the Loom loop command.
- 2026-12-08 07:45 UTC: the Mac side pushed `08bdde5` (a LoomKit test-wait overload so the loom-flaky dedup tests compile). This is a sign that build 37 is in progress on the Mac. Test-only Loom change, with no product names. Waiting for the "Mac build results (build 37)" section.
- 2026-12-08 11:15 UTC: build 37 results are in (`e186a16`, `ec9ec14`). The Mac build is green. The walks fixed `test28` (Mac → iPad sync), bug B on iPhone, and the Settings walks. Still failing: the iPhone tab bar hit test, More search, the iPad landscape handle and `header.more`, iPad bug B, and `test29` on iPhone. The visual guide has 57 findings (3 P1). Perf has two P2s (live-sync round trip p95 about 130 ms, mirror at 15 fps). The Loom loop has no hangs, but two waits are tight. Briefs: `BRIEF-b38-shell.md`, `BRIEF-b38-surfaces.md` and `BRIEF-b38-sync.md`.
- 2026-12-08 12:30 UTC: all three b38 lanes were READY and merged at `e5b15fc`. There was one conflict in `ContextStrip.swift`, the Free plan chip: kept shell's lock style (VG-021) and surfaces' "Deck keys · Pro" title (VG-017). The UI tests parse, braces balance, and there are no duplicate tests. The Loom diff is test-only, with no product names. Core passes 1962 tests and the type check is green. **Build 38 queued.**
- 2026-12-09 16:45 UTC: the primary asked for a visual guide part 2 to cover the iPad across the board. Gaps: Split View and Stage Manager, a hardware keyboard, Reduce Motion, the 13" and mini paired, widgets and Control Center, multiple Macs, and the Mac app UI. Added as step 7 of build 38's "Mac should do" (the Mac hasn't started 38). Screen Recording added to Needs the owner. The real-iPad perf items are tracked for the owner's final pass.
- 2026-12-09 16:46 UTC: the primary started the `store-listing` lane (App Store Connect round 2, `277eb6b`). The ASC steps run on the owner's Mac. Both are in the running table.
- 2026-12-09 17:50 UTC: store-listing was READY and merged at `deb7420`, cleanly. The Loom diff is empty, Core passes 1971 tests, the type check is green, and the UI test files parse with no duplicates. Added to build 38 (the Mac hasn't started it) as step 8, the store demo checks.
- 2026-12-11 19:05 UTC: build 38 results are in (`d80f65f`, `404feef`). Status: BUILT, 5 bugs (2 P1: the iPhone tab bar and iPad bug B), plus 6 walk fixes. The VG retake and part 2 were not done. App Store Connect round 2 is recorded (`52256c0`). The primary started `b39-shell`, `b39-sync` and `b39-store`. Build 39's "Mac should do":
  1. One simulator at a time (disk is short).
  2. The lanes' walks: iPad first, then the iPhone.
  3. The landscape halves of `test30` and `test66`.
  4. A mirror-only perf run.
  5. The VG spot retake.
  6. VG part 2: re-pair the mini and 13", one at a time.
  7. Re-capture the store screenshots with the new script.

  MAC-BUILD.md now gives the App Store Connect session its own DerivedData path. Three release-prep items are added to Needs the owner.
- 2026-12-11 20:10 UTC: b39-shell, b39-sync and b39-store were READY and merged at `f81bc1e`, cleanly. The b39-sync Loom source change (`LoomTransferEngine`, a private race fix with no product names) was reviewed and accepted; the Mac Loom loop must confirm it. Core passes 2003 tests and the type check is green. **Build 39 queued.** Also synced with the primary's ASC commits (`41d4a7a`: the review contact and the paid agreement are done). Needs the owner already reflects that; only the `/mac` 404 is left.
- 2026-12-11 23:12 UTC: build 39 part 1 (`a846745`, plus compile fixes `abf05f8` and `8a05feb`). The build is green: Core 2003, app 8. The iPad no-Mac walks pass 7/7. The Loom transfer-engine fix is confirmed, but the full package passed 2/5 with new flakes (the overlay probe timeout and the realtime queue bursts). Started `loom-flaky2` (`BRIEF-loom-flaky2.md`). The Mac continues with the Mac walks, the iPhone, perf, VG and the store re-capture, pending the owner's OK.
- 2026-12-12 00:10 UTC: loom-flaky2 READY and merged (tests only, no Loom source, no product names; both flakes were timing assumptions in the tests). Build 39 had already started on the Mac, so this is **held for build 40**. The Mac loop to run is in `LANE-loom-flaky2.md`: two suites ×50, full package ×5, under load. Build 39's STATUS line is unchanged.
