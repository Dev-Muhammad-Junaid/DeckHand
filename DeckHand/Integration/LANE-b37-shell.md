# Lane: build 36 walk bugs: shell, Deck and walks (b37-shell)

Branch `claude/pixelhand-lane-b37-shell`, from `claude/pixelhand-integration`
at `536ea04` (build 37 briefs). Brief: `BRIEF-b37-shell.md`. Protocol
unchanged (**19**), fixtures not re-recorded. Deck schema unchanged. Loom
not touched.

None of this was run on a simulator or a Mac from this lane (Linux only).
Causes marked "likely" come from the code and the build 36 walk notes,
not from a device. The re-check steps below say how to confirm each one.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1. iPhone tab bar not hittable (`test57`, `test47`, `test16`) | Fixed (likely cause) | **Ruled out.** The Type panel host draws nothing when hidden, and its keyboard-guide view has interaction off and is hidden from accessibility. The toast is at the top. The edge handles exist only in `columns`. The PiP layer is hidden from accessibility and takes no touches. The ⌘ key commands sit in a zero-size background. A labelled `.contain` container alone isn't it either: the strip is one, and its More was hittable on iPad. **Cause (likely).** Only the tabs were several buttons forming one glass's *content* inside the glass group (`phGlassGroup`). Ask, always hittable, is a single button that is its own glass's content. So a hit test at a tab could resolve to the glass, an ancestor, which XCTest doesn't count. Build 33 removing `.interactive()` didn't change that. **Fix.** The capsule's glass is now a clear shape *behind* the tabs (`.background { Capsule().phGlass… }`, no hit testing, hidden from accessibility). The tabs are plain buttons above it. The "Surfaces" label is dropped (the group keeps `.contain`; each tab still says its name and selection). It looks the same, and still morphs with Ask's glass. **Proof.** `test57`, and, if it still fails, its new diagnostic: every not-hittable tab gets a "cover" attachment listing each element whose frame holds the tab's centre, outermost first (also on every `requireTap` failure). | iOS `Shell/SurfaceTabBar.swift`; UI tests |
| 2. iPad landscape: handle and pill don't open the sidebar (`test40`, `test41`); `test59` My Macs over the pill | Fixed (cause found in code) | **Cause.** The sidebar's swipe-out (`EdgeSwipeOut`) is a *simultaneous* drag over the Mac cards, which are buttons. XCTest's `swipeLeft` on a card is short and ends on the card, so the card's button fired as well. The current Mac's card opens My Macs. The sidebar hid (so `ph.edge.left` appeared) **and** My Macs came up over the window. The next tap, on the pill (`test41`) or the handle (`test40`), only dismissed My Macs, so "no sidebar after the tap". `test59` saw it directly: "the pill was not hittable because My Macs was open over it". A person swiping the sidebar out with a short flick got the same. b34's pill and handle logic was right and is unchanged. **Fix.** New Core `PanelSwipeTapGuard`: once the panel's swipe has moved (its drag reports only past 16 pt), a tap on a control inside it is dropped, until 0.35 s after the swipe ends, whichever order the touch's end arrives in. `EdgeSwipeOut` reports the drag (`onDrag`). `MacsSidebar.pick` and the right column's segments (`RightColumnSwitch`, same pattern) check the guard. **Walks.** `test40`, `test41`, `test59` fail with a snapshot if a card swipe opened My Macs, then close it so the rest still runs. New `test71`. | Core `Design/PanelSwipeTapGuard.swift` (new); iOS `Shell/MacsSidebar.swift`, `Shell/RightColumnChrome.swift`; UI tests |
| 3. `test19` no Run after planning (iPad) | Fixed (likely cause) | **Cause (likely).** On iPad, Ask runs in the right column. The ⌘K palette sits *above* the field and grows with each letter, and the column lays out under the keyboard (the shell ignores its safe area, OT-2). After "Show Mission Control" the results had pushed the field and its Plan button (`ph.ask.submit`) under the keyboard or past the column's end. The walk's `tapIfExists` skipped the not-hittable button silently, nothing planned, and the next line failed. On iPhone the sheet is lifted by the system, so it passed. **Fix.** New Core `AskFieldReveal`. While the field has focus in the column, it stays in the part of the scroll view the keyboard leaves visible: scrolled up to that part's bottom when pushed down, down to its top when above, left alone when in view. A move is followed for 0.5 s after typing, focus or a keyboard change, so a scroll by hand later isn't fought. **Walk.** `test19` plans through the new `submitAsk`: it fails with the frames if Plan isn't in view, then plans through the palette's "Ask" row (plans only) so the walk goes on. New `test70`. | Core `Assist/AskFieldReveal.swift` (new); iOS `Surfaces/AskSheet.swift`; UI tests |
| 4. `test46` "Add step is there" (iPad) | Fixed (app and walk agree) | **Cause.** b34's C fix puts an Action's steps first, under the label and "Ask before running". Add step comes *after* the steps. The inspector is a `Form`, which builds no row below the fold, and the iPad's form sheet ends about where Add step starts. So the first step was there (b34's promise) and Add step didn't exist yet. **App.** The inspector is page-sized on iPadOS 18+ (`presentationSizing(.page)`, iPhone unchanged), which gives a two-step Action room for Add step on open. **Walk.** It checks what the app promises, in that order: the first step is in view on open (fail if not); it records whether Add step was in view on open; then it scrolls the Form (up to 5 swipes) until Add step is there and hittable (fail if not). | iOS `Deck/KeyInspectorSheet.swift`; UI tests |
| 5a. `test58` More "past the strip's end" | Fixed (walk) | The app was right (the screenshot showed More pinned). The walk compared More with the *last* `ph.strip.chip`. The chips scrolled past the row's visible end are laid out beyond More (the scroll content runs on under the fade). That is where x 1548 (iPad) and 714 (iPhone) come from. Now only chips on screen and hittable are compared. The walk asserts More's centre is in the window and that More ends the strip (its maxX within 40 pt of the strip's). It uses the `ph.chip.more` that is on screen (`visibleMore()`). | UI tests |
| 5b. `test37` "No More chip" (iPhone landscape) | Fixed (walk, likely) | Landscape is `test37`'s first look, right after connecting and turning. More needs the front app's details (`frontApp` comes from the installed-apps list), which can come after its chips, and the walk waited only 3 s. Now it waits 8 s for an on-screen More. If there are no app chips (the strip's idle line) it records SKIPPED. If there are app chips and still no More, it fails with the strip's label, the chip count and every More frame. No app change: in the rail's column the strip pins More whenever there's a front app (`ContextStrip.pinsMore`). | UI tests |
| 6a. Settings walks (`test09`, `test12`, `test35`, `test49`) | Fixed (walk + IDs) | `openSettings()` now finds the menu's own item: new IDs `ph.header.settings` and `ph.header.disconnect` on the More menu's items, else a "Settings" button that is on screen and hittable (`menuItem`). It used to pick the hidden ⌘, command (frame {inf, inf}). A missing item now fails the walk instead of returning quietly. | iOS `Shell/ShellHeader.swift`; UI tests |
| 6b. `test04` iPad: Disconnect's activation point invalid | Fixed (walk) | The walk no longer taps through the More menu. It checks the Settings and Disconnect items by ID, then closes the menu with a coordinate tap on the ⋯ button that opened it (the open menu takes that tap to close; nothing under it is touched). It falls back to the old top-centre tap only if the menu is still up, and asserts it's still connected. New `test69` covers the menu on both devices and orientations. | UI tests |

## Linux results

- `swift test --package-path DeckHand/Core`: **1875 tests in 347 suites
  passed**. New in `Build37ShellTests.swift`: "A swipe that closes a panel
  isn't a tap (build 36, test59)" (9 tests) and "Ask's field stays in view in
  the column (build 36, test19)" (8 tests). Swift Testing only; no
  `TextRange` use; no memberwise initialisers called.
- `DeckHand/Scripts/linux-typecheck/run.sh` (default list): **Build complete**.
- `swiftc -parse` passes on `SurfaceTabBar.swift`, `MacsSidebar.swift`,
  `RightColumnChrome.swift`, `ShellHeader.swift`, `AskSheet.swift`,
  `KeyInspectorSheet.swift` and `PixelHandUITests.swift`. The UI tests'
  braces balance (703 / 703) and their test names are unique.

## Re-check steps

On the iPad Pro 11" simulator: portrait, landscape, and a Stage Manager
window dragged down to iPhone width (where it applies). Then the iPhone 17
Pro.

1. **iPhone tabs (item 1).** Run `test57`; then `test47`, `test16`,
   `test05`. If `test57` still fails, open the "Elements at ph.tab.… centre"
   attachment and look for the element just after the tab's ancestors.
   By eye: the tab bar looks as before (one glass capsule, Ask's circle
   beside it, the selected tab's fill), in portrait and the landscape rail.
   VoiceOver: each tab reads its name and "selected"; Full Keyboard Access
   focuses each tab. iPad: no tab bar (nothing to check); in a narrow
   Stage Manager window the iPhone-style bar shows: same checks.
2. **Sidebar swipe (item 2), iPad landscape.** Flick a Mac card a little
   toward the left edge (end on the card): the sidebar hides, **no My
   Macs**. Tap the pill: the sidebar comes back. Hide it again, tap the
   handle: it comes back. Tap the current Mac's card (no swipe): My Macs,
   as before. With Now selected in the column, flick from Pages toward
   the right edge: the column collapses, and the handle brings it back
   on **Now**. Portrait and narrow windows: no sidebar, no change. Run
   `test71`, `test40`, `test41`, `test59`.
3. **Ask field (item 3), iPad.** Portrait and landscape: open Ask in the
   column, type "open safari and show mission control" a word at a time:
   the field and its Plan button stay in view above the keyboard as the
   palette grows. Scroll the column by hand while typing pauses: it isn't
   pulled back. Plan plans. iPhone: the sheet as before. Run `test70`
   (plans only), then `test19` (needs the Mac).
4. **Action inspector (item 4), iPad.** Open a two-step Action key's
   inspector: the sheet is taller (page size), with the steps under "Ask
   before running" and, usually, Add step in view. iPhone: unchanged.
   Run `test46` (needs the Mac: it opens Safari).
5. **More (item 5).** Run `test58` and `test37` in both orientations, with
   an app in front on the Mac. More is pinned at the strip's end and opens
   the Shortcuts sheet.
6. **Menus (item 6).** Run `test69`, then `test04` (iPad) and `test09`,
   `test12`, `test35`, `test49`. By hand: the ⋯ menu lists Settings and
   Disconnect as before.

**On the Mac:** nothing changed.

## Walks the Mac should run

Targeted, both devices unless noted:

- Send nothing to the Mac: `test57`, `test47`, `test16` (iPhone), `test40`,
  `test41`, `test59`, `test71` (iPad landscape), `test70`, `test37`,
  `test58`, `test69`, `test09`, `test12`, `test35`, `test49`, `test05`.
- Act on the Mac (owner's OK; scratch TextEdit in front): `test04`,
  `test19`, `test46`.

## PixelHandUITests changes

- Helpers (new): `menuItem(_:label:)`, `isOnScreen(_:in:)`,
  `closeMenu(openedBy:item:)`, `visibleMore()`, `moreFrames()`,
  `checkSwipeOpenedNoSheet(_:)`, `submitAsk(_:)`, `reportCover(of:tag:)`.
- Shared helpers changed: `openSettings()` uses `menuItem` and fails on a
  missing item. `requireTap` attaches `reportCover` when an element is not
  hittable (an addition only).
- Tests changed: `test04` (menu), `test19` (`submitAsk`), `test37` (wait
  for an on-screen More, idle vs missing), `test40`, `test41`, `test59`
  (card swipe mustn't open My Macs), `test46` (step in view, then scroll to
  Add step), `test57` (cover diagnostic), `test58` (on-screen More, only
  visible chips compared, More ends the strip).
- New: `test69_HeaderMenuItems`, `test70_AskFieldStaysInView`,
  `test71_PanelSwipeIsNotATap`. `test72` unused.
- New IDs: `ph.header.settings`, `ph.header.disconnect` (the More menu's
  items; `ph.header` area). None removed or renamed. The tab capsule's
  "Surfaces" accessibility label is removed (it had no ID).

## Compile risks, most likely first

1. `KeyInspectorSheet.swift`: `content.presentationSizing(.page)` inside
   `if #available(iOS 18.0, *)` in a `ViewModifier` (deployment target
   17.4). If `.page` doesn't resolve, use `PagePresentationSizing.page`.
2. `RightColumnChrome.swift`: `EdgeSwipeOut`'s new stored closure
   `onDrag: ((_ translation: CGSize?) -> Void)?` (an argument label in a
   function type is allowed only as `_ name:`). The memberwise init's order
   is `side, isEnabled, announces, onDrag, onClose`, and that's how
   `edgeSwipeOut(...)` calls it.
3. `AskSheet.swift`: `scroller.scrollTo(Self.fieldAnchor, anchor: .bottom)`
   with a `String` ID on the field's `HStack` (`.id(...)` before
   `.requiresPro`), and two `onGeometryChange(for: CGRect.self)`.
4. `MacsSidebar.swift` / `RightColumnChrome.swift`: `@State` of Core's
   `PanelSwipeTapGuard` mutated from gesture closures.
5. `PixelHandUITests.swift`: `reportCover` uses `try? app.snapshot()`,
   `XCUIElementSnapshot.children` and a nested function that appends to a
   local array (Xcode 12+ API, `@MainActor` class).
6. `SurfaceTabBar.swift`: `Capsule().fill(Color.clear).phGlass(in: Capsule())`
   inside `.background { }` (`phGlass` is generic over `InsettableShape`).

## Out-of-lane edits

- None. `Surfaces/AskSheet.swift`, `Deck/KeyInspectorSheet.swift` and
  `Shell/**` are this lane's. In Core, two new files
  (`Design/PanelSwipeTapGuard.swift`, `Assist/AskFieldReveal.swift`) and
  one new test file. No existing Core file was changed.
- `PixelHandUITests.swift`: only the tests named in the brief, their
  helpers, `openSettings()` / `requireTap()` (shared; additive), and
  `test69`–`test71`.

## Notes for the coordinator

- Item 1 is the likeliest cause, not a proven one. If `test57` still fails,
  the cover attachment names what the hit test lands on; send that to the
  next lane.
- Item 2 also changes behaviour for people: a short flick that hides the
  sidebar no longer opens My Macs.

Lane: READY TO MERGE
