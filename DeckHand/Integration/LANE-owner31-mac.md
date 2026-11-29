# Lane owner31-mac: build 31 bug 3, bug 6, and app search from the dock

Branch `claude/pixelhand-lane-owner31-mac`, from
`origin/claude/pixelhand-integration` at `19f3a22`. It fixes two bugs from the
owner's hands-on test of build 31 (`STATUS.md`, "Owner testing (build 31)")
and builds the owner's dock suggestion (`DECISIONS.md`, 2026-11-29).

| Item | Priority | State | Main files |
| --- | --- | --- | --- |
| Bug 3: Universal Control counts as the front app | P2 | Fixed (needs a Mac and iPad check) | Core `System/FrontAppTargeting.swift` (new), `Input/TextSyncReconciler.swift`; Mac `TransientSystemUI+Mac.swift` (new), `ActiveAppMonitor.swift`, `FocusTextSync.swift`, `FocusTextObserver.swift`, `FocusTracker.swift`, `FocusReader.swift`, `ContextObserver.swift`, `RunningAppMonitor.swift`; iOS `Control/ControlSessionModel.swift` (one case), `Control/ControlSessionModel+MacSystem.swift`, `Keyboard/LiveTextSync.swift`, `Keyboard/TypingTarget.swift` |
| Bug 6: the Send sheet closes on rotation | P2 | Fixed (needs an iPad check) | Core `Transfer/SendSheetDraft.swift` (new); iOS `Transfer/TransferSheetPresenter.swift` (new), `Transfer/TransferHeaderButton.swift`, `Transfer/TransferSheet.swift`, `Shell/PixelHandShell.swift` (one line) |
| Feature: app search from the dock | owner suggestion | Built (needs an iPad and iPhone check) | Core `Apps/AppSearch.swift` (new); iOS `Shell/AppSearchSheet.swift` (new), `Shell/AppDock.swift`, `Shell/PixelHandShell.swift` |

**No protocol bump.** Nothing on the wire changed: the Mac still reports
every front app, and remotes decide from the bundle ID. Protocol stays 17.

Docs: `Product/Design/07-Polish-Spec.md` §8 (the presentation note) and the
new §12 (app search).

Tests: `swift test --package-path DeckHand/Core` passes, **1495 / 1495**
(273 suites; 37 new in `Owner31MacTests.swift`).
`DeckHand/Scripts/linux-typecheck/run.sh` passes (it checks the changed
`FocusTracker.swift`, `FocusTextSync.swift` and `LiveTextSync.swift`; one
stub added for `FocusReader.frontTransient()`).

## Bug 3 · Universal Control counts as the front app

**Cause.** When the Mac's pointer crosses to the iPad, macOS brings the
Universal Control process (`com.apple.universalcontrol`, executable
`UniversalControl`) to the front. `ActiveAppMonitor` reported it like any
app, and the iPad took it as the target:
- `activeAppName` and `TypingTarget.frontApp` became "Universal Control"
  (the dock's front dot, the deck page and the Return check: "Send Return
  to Universal Control?");
- the Mac's text sync followed it: `FocusTextObserver` re-pointed its
  observer at Universal Control, the next reading said `noField` under a
  new field token, and the iPad's Live field dropped to blind. When the
  pointer came back, the new token made the field adopt the Mac's text
  again, which read as "MAC WINS".

**Fix (owner-approved).** While the pointer is on another device, keep the
last real app as the target, pause sync and say why. Resume when a real
app is back. Nothing blocks, delays or re-activates anything on the Mac, so
Universal Control keeps working untouched.

- **Core `FrontAppTarget`** owns the rule. A front-app report is one of:
  - `adopt(app)`: a real app becomes the target and any pause ends;
  - `pause(TransientSystemUI)`: keep the target, sync waits;
  - `ignore`: Pixel Hand's own Mac app (VQ-063, previously
    `ContextStripPlan.acceptsFrontApp`). It keeps the target and leaves
    the pause as it is.
- **Core `TransientSystemUI`**, the list, matched by bundle ID
  (case-insensitive). With no bundle ID, or an Apple one that isn't on the
  list, it falls back to the process or display name, folded to letters,
  so a renamed bundle ID in a later macOS is still caught. A third-party
  bundle ID is always a real app.

  | Case | Bundle IDs | Names | Reason shown |
  | --- | --- | --- | --- |
  | Universal Control | `com.apple.universalcontrol` | UniversalControl | "Your Mac's pointer is on another device" |
  | Control Center | `com.apple.controlcenter` | ControlCenter | "Control Center is open on the Mac" |
  | Notification Center | `com.apple.notificationcenterui` | NotificationCenter | "Notification Center is open on the Mac" |
  | Spotlight | `com.apple.Spotlight` | Spotlight | "Spotlight is open on the Mac" |
  | Dock (Mission Control, App Exposé, Launchpad) | `com.apple.dock` | Dock | "Mission Control is open on the Mac" |
  | Screenshot UI (⇧⌘5 toolbar, thumbnail) | `com.apple.screencaptureui`, `com.apple.screenshot.launcher` | screencaptureui, Screenshot | "The screenshot tool is open on the Mac" |

  These are deliberately **not** on the list: `loginwindow`,
  `SecurityAgent` and `coreautha` (people type passwords there; they stay
  targets and are the secure-entry lane's), Finder, System Settings and
  every other regular app. A test pins this down.
- **iPad:** the `apps.activeAppUpdate` case in `ControlSessionModel` goes
  through `frontAppTarget.frontAppChanged`. Only `adopt` changes
  `activeAppName`, `activeBundleID` and `TypingTarget.frontApp`, so the
  dock, deck and Return check keep the real app. `frontAppPauseChanged()`
  (in `+MacSystem`) passes the pause to the Live field and to
  `TypingTarget.pauseReason`.
- **The Live field's pause** (Core `TextSyncReconciler.pause(reason:)` /
  `resume(now:)`):
  - While paused, the Mac's states are held and nothing goes out: no
    edits, selections or queued keys. The field keeps its text and takes
    typing; with Universal Control, the Mac's own keyboard types into the
    iPad's field.
  - At resume, what was typed meanwhile goes out as one edit. It is merged
    with any change the Mac made, as the existing merge rules do. The Mac
    wins when the two touch, or when the Mac's field changed. Keys pressed
    during the pause follow, in order.
  - A blind field stays blind: its keys still go at once, since the Mac
    decides.
- **The Mac** keeps reporting transient UI, because the iPad needs to see
  it to pause. Its own features hold, though:
  - `FocusTextSync` reads and sends nothing while transient UI is in
    front, so no `noField` reaches the iPad. An edit that races in is
    refused (`fieldChanged`) and never typed. A selection or caret move is
    dropped.
  - `FocusTextObserver` keeps observing the last real app.
  - `ActiveAppMonitor` calls `FocusTextSync.frontAppChanged()` on every
    activation, which reads again once a real app is back. That covers
    coming back to the same app, which the observer can't see.
  - `FocusTracker`: the loupe keeps the last real field.
  - `ContextObserver`: dialog and field chips keep the last real app.
  - `RunningAppMonitor` doesn't list transient UI.
  - `ActiveAppMonitor` remembers the last real app. A remote that
    connects, or a Mac that unlocks, while Universal Control is up gets
    that app first, then the transient report, so it has a target and is
    paused.
  - Keys and typed text from the iPad's trackpad and keyboard are **not**
    blocked, which avoids interfering with Universal Control.

**Reporting the pause (for `owner31-typepanel`).** No Type panel view was
touched. The existing status model carries the pause:
- `LiveTextSync.reasonLine` is the pause reason while paused. The panel
  already shows it, through `SyncBadgeView(reason:)` and the field's
  placeholder.
- `LiveTextSync.isPaused` is new. While paused, the badge reads `.blind`
  (the field isn't following the Mac). `SyncBadge` deliberately has **no
  new case**: `TypePanel.swift` switches over it exhaustively, and a new
  case would break that file.
- For the header chip ("TextEdit · ● Sync"), show a "Paused" word when
  `liveSync.isPaused`. The reason is in `reasonLine`, and also, outside
  Live, in `TypingTarget.shared.pauseReason` and
  `session.frontAppPauseReason`.

**Not in this lane.** Bug 3's second half is not fixed here: the "Send
Return to …?" check also fires while unlocking (`loginwindow`). It belongs
to the secure-entry lane (Return goes straight through while the lock
banner is up; `DECISIONS.md`).

**Tests** (`Owner31MacTests.swift`):
- `TransientSystemUITests` (7): bundle IDs in any case; names with no
  bundle ID; every listed case; an Apple bundle falls back to the name
  while a third-party one wins; password and lock-screen processes are
  never transient; reasons.
- `FrontAppTargetTests` (6): the Universal Control round trip; coming back
  to another app; chained transient UI; the host app ignored; transient
  first; no bundle ID.
- `LiveSyncPauseTests` (9): held states, nothing sent, the reason shown;
  resume sends the typing as one edit; merge with a Mac change; conflict →
  MAC WINS; a new field drops the pause's typing; a quiet resume; keys
  queued during the pause; a blind pause; a second pause keeps the base.

**Mac and iPad checks** (TextEdit on the Mac, the iPad beside it with
Universal Control on):
1. Open Live in TextEdit (SYNC), then move the Mac's pointer onto the
   iPad. The header and dock still say TextEdit. The Live field keeps its
   text, its line says "Your Mac's pointer is on another device", and no
   MAC WINS appears.
2. With the pointer still on the iPad, type into the Live field with the
   Mac's keyboard. Nothing is typed in TextEdit yet. Bring the pointer
   back: the text lands in TextEdit where it was typed, and the badge goes
   back to SYNC.
3. Press Return in Live while the pointer is on the iPad. It asks "Send
   Return to TextEdit?", never "Universal Control".
4. Move the pointer onto the iPad and back several times, quickly. Then
   check: Universal Control works normally, TextEdit's text is intact, and
   the Mac log has no "Focus text: …" edit refusals beyond any that raced.
5. Open Spotlight (⌘Space), Control Center, Notification Center, Mission
   Control and the ⇧⌘5 toolbar in turn. The target stays the last app,
   and the line names each one. When each closes, sync resumes.
6. Connect the iPad while the pointer is already on it. The header shows
   the last real app and the pause line.
7. Console: `log stream --predicate 'subsystem == "com.widgetsflow.pixelhand"'`
   shows no text.

## Bug 6 · The Send sheet closes on rotation

**Cause.** `TransferHeaderButton` presented the sheet (iPhone) and the
cover (iPad) from its own `@State`. `ShellHeader` shows that button in one
of two places, chosen by its width: inline (`fit == .full`), or hidden in
the header's background behind More when the circles fold. Each
arrangement (`tabbedLayout`, `sideBySideLayout`, `columnsLayout`, …) also
builds the header in its own place in `PixelHandShell`. Turning the iPad
changes the arrangement and the header's fit, so SwiftUI destroyed the
presenting button, and the cover or sheet went with it, along with the
sheet's tab and typed text (both `@State` in the sheet's views).

**Fix.**
- `TransferSheetPresenter` (iOS, `@Observable`, shared) owns the
  presentation and the draft:
  - Core `SendSheetDraft` holds whether it's open, the tab, and the typed
    text. Opening picks Inbox when something there is unseen; asking again
    while open changes nothing; closing starts the next open afresh.
  - The presenter itself also holds the staged items and the last send,
    for the beam.
- `.transferSheetPresentation()` sits on `PixelHandShell`'s root, which
  every arrangement shares (one line). It presents the sheet or cover,
  and shows the incoming prompt and notice alerts while the sheet is
  closed. It closes the sheet if the shell itself goes away (a disconnect
  or a Mac switch), so the sheet never comes back by itself.
- `TransferHeaderButton` only calls `presenter.open()`; More › Send and
  Inbox still goes through it.
- `TransferSheet` and `SendPanel` read the tab, typed text, staged items
  and beam from the presenter instead of `@State`. So a rotation, and also
  switching Send → Inbox → Send, keeps them. That fixes a smaller
  pre-existing loss: Inbox used to clear the typed text.
- The iPad card already follows the container (`SendSheetLayout.floatingFrame`
  from a `GeometryReader`), so it re-centres on the new window size.

**Tests.** `SendSheetDraftTests` (Core: open, re-open while open, close).
UI walk **`test32_SendSheetSurvivesRotation`**:
1. Portrait: open Send (from the header, or More when folded) and type in
   the field.
2. Turn to landscape: the sheet is still there with the text.
3. Switch to Inbox and turn back to portrait: still open and still on
   Inbox. On iPad, the card is still centred within 2 pt.
4. Done closes it.

**iPad checks:**
1. Open Send in portrait, type a link, pick a photo, and turn to
   landscape. The card stays and re-centres, with its text and tray.
2. Turn back. The same holds on Inbox.
3. In landscape, open Send from the header circle. In portrait (where the
   circles may fold), open it from More. Both work, and a turn keeps
   either one up.
4. With the sheet closed, an incoming transfer prompt still shows on the
   main screen.
5. iPhone: the sheet turns with the phone and keeps its detent.

## Feature · App search from the dock

**What.** The dock's app row ends with a search button (`ph.dock.search`,
the find glyph in a 36 pt `fill` circle, 44 pt target). It sits outside
the scrolling row, so it never scrolls away. It opens `AppSearchSheet`, a
compact sheet over the Mac's installed apps. These come from the existing
`apps.appListResponse` catalog, with the transparent icons from OT-1. The
sheet has:
- a dot-matrix title and Done;
- the Ask-shaped search field, focused on open; Return opens the first
  result;
- with no query, the sections **Recent** (opened from here, at most 8),
  **Suggested** (running on the Mac, not the front app, at most 8) and
  **All apps**;
- with a query, a ranked grid of results;
- 44 pt icons with no plate, a mint dot on running apps, and names in two
  lines at most.

Tapping an app sends `apps.launchApp`, the dock's own path, records it in
Recent and closes the sheet. Spec: `07-Polish-Spec.md` §12.

**Presented from the shell's root**, like the Send sheet now, not from the
dock, which each arrangement builds in its own place. So it survives a
turn with its query. iPhone: Medium and Large detents. iPad: the form sheet
(iOS 18 `presentationSizing(.form)`; on 17.4 the system default form).

**Ranking (Core `AppSearchIndex`).** The index is built once per app list.
Names are folded: lowercased, accents and width removed. A name splits into
words at spaces, punctuation and case changes ("FaceTime" → face, time;
"1Password" → 1, password). Match kinds, best first:
1. exact
2. prefix
3. word start
4. initials ("vsc" → Visual Studio Code)
5. contains
6. fuzzy: the letters in order; word starts and runs score higher, gaps
   lower
7. bundle ID (three characters or more)

Ties go to recent apps, then running apps, then shorter names, then
alphabetical order.

**Speed.** One linear pass over about 500 short, already-folded strings
per keystroke, with no allocation per app except for matches. The test
runs 120 searches over 516 apps in a debug build with a 2 s bound, and
they take far less.

**Pinning to the dock is a follow-up.** The dock model (`AppDockPlan`)
shows only the Mac's running apps and has no custom slots. Pinning needs a
per-Mac pinned list in `AppDockPlan.entries` and a "Keep in Dock" menu
item in the sheet and the dock. The classic `StreamDeckGridView`'s
`pinnedIDs` could seed it.

**Tests:**
- `AppSearchTests` (10): word splitting; the kind order (exact > prefix >
  word start > contains); initials; fuzzy closeness; folding; the bundle
  ID; recency ties; empty query and limit; a clean index; 516 apps.
- `AppSearchPlanTests` (4): the sections and their filtering; empty
  sections left out; one Results section; Recent recording (first, once,
  at most 8).
- UI walk **`test33_DockAppSearch`** runs in landscape, then portrait:
  1. Open the search from the dock; the field and apps show.
  2. Type "find": Finder is first.
  3. A turn keeps the sheet and the query.
  4. Tapping Finder opens it on the Mac and closes the sheet.

**iPad and iPhone checks:**
1. iPad, landscape and portrait, light and dark: the search button sits
   at the end of the dock's apps, before the hairline and keyboard
   button. With many apps it stays put while the row scrolls.
2. Open the search. The keyboard comes up with the field focused. Recent
   is empty on first use, Suggested shows the running apps, and All apps
   shows about 500 with icons and no squares. Scrolling is smooth.
3. Type "vsc", "code", "sfri" and "time". The expected app comes first
   each time (Visual Studio Code, Visual Studio Code, Safari, FaceTime).
   "zzzz" shows the no-match line.
4. Tap an app. It opens on the Mac, comes to the front, and its icon joins
   the dock. Open the search again: it is first under Recent.
5. Turn the iPad with the sheet open: it stays, with the query.
6. iPhone: half-height sheet with the keyboard; drag to Large; same
   behaviour.
7. With a hardware keyboard: Return opens the first result, and Escape
   closes the sheet.

## Compile risks (not built on a Mac here)

- **SwiftUI files not type-checked on Linux:**
  - `TransferSheetPresenter.swift`: `@Bindable` on a shared `@Observable`
    in a `ViewModifier`; `Binding`s to `fileprivate` computed properties.
  - `TransferSheet.swift`: `Bindable(presenter).draft.typedText`;
    computed `nonmutating set` proxies in place of `@State`.
  - `AppSearchSheet.swift`: `presentationSizing(.form)` behind
    `#available(iOS 18.0, *)`; `PHGlyph(glyph:pitch:)` with
    `PixelPitch.chip` as the Send sheet uses it.
  - `AppDock.swift`: the new trailing `onSearch` parameter has a default,
    so the preview's call still compiles.
  - `PixelHandShell.swift`.
- **Not type-checked on Linux:**
  - `ControlSessionModel.swift`: `if case let .adopt(app) =
    frontAppTarget.frontAppChanged(...)`, a mutating call in a pattern.
  - `ActiveAppMonitor.swift`: a `Task { @MainActor in … }` in the
    Combine sink.
- **AppKit, not type-checked:**
  - `FocusTextObserver.swift`: `follow(_:)` now ignores a `nil` front
    instead of tearing down. This is intended: `FocusTextSync.front()` is
    `nil` while transient UI is in front.
  - `NSRunningApplication.transientSystemUI` reads `executableURL`.
- **Merging with `owner31-typepanel`:** `SyncBadge` is unchanged (no new
  case). `LiveTextSync` gained `isPaused`, `setPaused(reason:)` and a
  re-applied pause in `reset()`; its `reasonLine` now comes from
  `TextSyncReconciler.statusReason` (the same value as before when not
  paused). If that lane also edits `refreshBadge()`, keep both.
- **Merging with `secure-entry`:** `FrontAppTargeting.swift` never lists
  `loginwindow` or the password agents. If that lane changes what
  `activeAppUpdate` carries while locked, the rule is unaffected.
  `ActiveAppMonitor` still withholds reports while locked.
- **Shared hot spots touched** (small, announced edits):
  - `ControlSessionModel.swift`: one stored property under
    `// MARK: Mac system`, and the `activeAppUpdate` case's body.
  - `PixelHandShell.swift`: one `@State`, the dock's `onSearch` argument,
    one `.sheet` and the `.transferSheetPresentation()` line.
  - `Scripts/linux-typecheck/Stubs.swift`: one stub line.
  - No `project.yml`, Info.plist, entitlement or protocol change; new files
    are picked up by folder.

Lane: READY TO MERGE
