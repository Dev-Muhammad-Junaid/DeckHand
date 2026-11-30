# Lane: build 33 walk bugs: Deck, shell and Actions (b34-deck)

Branch `claude/pixelhand-lane-b34-deck`, from `claude/pixelhand-integration`
at `e6a4c1b` (build 33 fixes merged plus the build 34 briefs). Brief:
`BRIEF-b34-deck.md`. Protocol unchanged (**17**), fixtures not re-recorded.
Deck schema unchanged. Loom not touched.

None of this was run on a simulator or a Mac from this lane (Linux only).
Causes marked "likely" are read from the code and the build 33 walk notes,
not seen on a device; the re-check steps below say how to confirm each.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1. C: iPad Action editor (`test46`) | Fixed (likely cause) | **Cause.** The inspector is one `Form`: preview, label, Ask before running, the glyph grid (40 glyphs), the colours, then Action. On iPad the sheet is a form sheet, much shorter than the iPhone's full-height sheet, so the Action section, with the steps and Add step, was below the fold. A `Form` is a lazy list: rows below the fold aren't built, so the walk found neither `ph.action.step` nor `ph.action.addStep`, and on the real iPad you had to scroll past the glyphs to find them. **Fix.** New Core `KeyInspectorLayout`: an Action key (`.sequence`) opens on its steps, right under the label and "Ask before running" (OT-8 keeps those first). Every other key keeps the build 28 order. The choice is made when the sheet opens, so changing "Does" doesn't move the section under your finger. **Walk.** `test46` now opens Pages through the new helper (it used to look for `ph.tab.deck`, missing on iPad), looks for the saved key among `ph.deck.key` only (the label also matched other buttons), falls back to Home from the page menu, and asserts the first step is hittable with no scroll. | Core `Deck/KeyInspectorLayout.swift` (new); iOS `Deck/KeyInspectorSheet.swift`; UI tests |
| 2. D: iPad ⌘K palette Return (`test43`) | Fixed (likely cause) | **Cause.** Ask's field is `TextField(…, axis: .vertical)` (it grows to 4 lines). A vertical field takes Return as a new line and doesn't call `onSubmit`. The iPad simulator types through a hardware keyboard, so Return added a line and nothing planned; the iPhone's on-screen Go key submitted. **Fix.** New Core `AskFieldReturn.resolve(old:new:)`: an edit that adds exactly one line break is a typed Return: the break comes out and the field submits (the palette's top row, or plan). Pasted lines become one line with spaces and don't submit. Return in an empty field does nothing. `submit()` ignores a second call within 0.5 s, so a keyboard that both inserts the break and fires `onSubmit` plans once. | Core `Assist/AskFieldReturn.swift` (new); iOS `Surfaces/AskSheet.swift` (out of lane, see below) |
| 3. Mac pill and left handle (iPad `test40`, `test41`) | Fixed (likely cause) | **Cause.** The pill and handle logic was right (`MacPillTap`, `EdgeHandlePlan`; new Core tests pin it for the iPad Pro 11" in landscape). But the sidebar's swipe-out (`edgeSwipeOut`, shell-edges) also put VoiceOver's "Hide the Macs sidebar" action on the whole sidebar. An accessibility action on a container makes it one element, which swallowed the Mac cards: `ph.sidebar.mac` was never found. So the walks couldn't swipe a card to hide the sidebar, the handle's "opens the sidebar" check failed on a sidebar that had opened, and the pill, with the sidebar still showing, opened My Macs (as designed for a showing sidebar). **Fix.** The sidebar's swipe keeps working but adds no action (`announces: false`); each card carries "Hide the Macs sidebar" instead, as the column's segments already did. Pill and handle behaviour is unchanged: with the sidebar hidden both open it; with it showing the pill opens My Macs (shell-edges). **Walk.** `test40` asserts the card swipe leaves the handle; `test41` fails if the sidebar never hid (it used to skip the pill check silently) and checks the pill opened the sidebar, not My Macs. New `test59`. | iOS `Shell/MacsSidebar.swift`; Core tests; UI tests |
| 4. Settings › Deck (`test49`) | Fixed (walk; rows were there) | The rows exist on both devices (`SettingsDeckSection`, unchanged). The walk swiped `app.collectionViews.firstMatch`, which can be a list behind the sheet, so Settings never scrolled: the DECK header sat at the bottom and the lazy rows under it weren't built. On iPad Learn was just in view and the loop stopped, so Clear, one row further, wasn't. **Walk.** New `scrollSettings(to:)` swipes the Settings list (`ph.settings`) until the target is hittable; `test49` scrolls to Clear, back to Learn if needed, asserts both, and finds the switch by its ID (its label also reads the subtitle, so `switches["Learn from what I use"]` never matched). | UI tests |
| 5. The strip's More (`test37`) | Fixed | **Cause.** More was the last chip of the scrolling row, behind the 48 pt trailing fade, past the edge whenever six chips (plus text editing) filled the width; one swipe didn't always bring it in. **Fix.** More is pinned after the scrolling row, always in view (standard and large bands; the huge band's Actions menu still lists it). **iPhone landscape search** most likely failed as a knock-on: More never opened the sheet, so there was nothing to search. The walk now types into the search field itself and stops cleanly when the sheet doesn't open. New `test58`. | iOS `Shell/ContextStrip.swift`; UI tests |
| 6. iPhone column swipe (`test40`) | Won't fix (by design), walk fixed | iPhone landscape is the `rail` form: its column holds the header, so it never collapses and has no handles (`RightColumnPlan`, "rail … never collapses"; layout A's handles are iPad landscape only, `EdgeHandlePlan.usesHandles`). Collapsing it would leave no header (pill, Ask, Settings). `test40` now expects that on iPhone and checks there's no right handle; Core test `iphoneRail` pins the rule. If the owner wants a collapsible iPhone column, that's a design decision first. | UI tests; Core tests |
| 7. iPhone tab bar hit area | Fixed (likely cause) | **Cause.** The overlays named in the brief are all clear: the toast is at the top, the Type panel host is empty when hidden and its keyboard reader is non-interactive and hidden from accessibility, the edge handles exist only in `columns`. The tell is that `ph.tab.ask`, in the same bar, was always hittable (`test43`, `test46` pass on iPhone through it), while every tab inside the "Surfaces" capsule was not, in portrait and in the landscape rail. The difference: the capsule around the tabs had *interactive* glass (`.glassEffect(.regular.interactive())`), which takes the touch point for itself, so XCTest's hit test landed on the capsule, not the tab; a finger still worked because the tab's button fires underneath. Ask's interactive glass is its own button's. **Fix.** The tabs' capsule uses plain glass. Each tab still shows its selected fill; only the capsule's own press shimmer is gone. New `test57` asserts every tab is hittable and selects, both orientations. **If `test57` still fails**, the next suspect is the glass container (`phGlassGroup`) around tabs and Ask. | iOS `Shell/SurfaceTabBar.swift`; UI tests |
| 8. iPad deck walks need deck-now's tabs | Fixed | One helper, `openDeckPages()`: iPhone taps `ph.tab.deck` (failing as before if it's missing or not hittable), then Pages; iPad goes straight to `ph.deck.tab.pages`, first opening a collapsed column (`ph.edge.right` or `ph.column.expand`) or leaving Ask (`ph.column.deck`). Used by `test05`, `test38`, `test39`, `test44`, `test46`. | UI tests |
| 9. `test35` session row | Fixed (walk) | `SettingsDiagnosticsSection` puts `ph.settings.diagnostics` on the whole `Section`, and a Section's modifiers reach every row, so the Session row most likely carries that ID, not its own. The walk now accepts the row's own ID, a label starting "Session", or the 8-hex id as a label, scrolls Settings with `scrollSettings`, and logs what it found (ID, label, value). App file not touched (not this lane's). | UI tests |
| 10. `test20` remembered width | Fixed | New launch argument `-qa.resetTypePanelPlace YES` (`QALaunchResets`, applied at launch) removes every `pixelhand.type.place.*` key, so the panel opens at its default width. Only the walks pass it. `test20` launches with it. | iOS `Shell/QALaunchResets.swift` (new), `DeckHandApp.swift` (one line, out of lane); UI tests |

## Linux results

- `swift test --package-path DeckHand/Core`: **1688 tests in 308 suites
  passed** (was 1675 in 305). New suites in `Build34DeckTests.swift`:
  "Return in Ask's field plans (build 33 bug D)" (8), "The key inspector
  leads with an Action's steps (build 33 bug C)" (3), "Layout A + C on the
  walk devices" (2). All tests use `Testing`; no `TextRange` use.
- `DeckHand/Scripts/linux-typecheck/run.sh DeckHandiOS/Shell/QALaunchResets.swift`:
  **Build complete** (the default list includes `Assist/*.swift`).
- `swiftc -parse` passes on `AskSheet.swift`, `ContextStrip.swift`,
  `MacsSidebar.swift`, `SurfaceTabBar.swift`, `KeyInspectorSheet.swift`,
  `DeckHandApp.swift` and `PixelHandUITests.swift`. The UI tests' braces
  balance (604 / 604), and their 56 test names are unique.

## Re-check steps

On the iPad Pro 11" simulator, each step in portrait, landscape, and a
Stage Manager window dragged down to iPhone width (where it applies), then
the iPhone 17 Pro.

1. **Action editor (C).** Ask: "make a key that opens Safari and makes a
   new tab" › Save as key › Save. Deck › Pages › Edit › tap the key: the
   inspector opens on Action, with both steps and Add step in view, under
   the label and Ask before running; the glyphs and colours follow. Edit a
   plain shortcut key: the order is as before (glyphs, colours, Action).
   Run `test46` (needs the Mac: it opens Safari).
2. **Palette Return (D).** ⌘K / ✦ Ask, type "open safari and go to
   apple.com", press Return (hardware keyboard on iPad, Go on iPhone): it
   plans, the field holds one line. Type "new tab" + Return: the top row
   runs (needs the Mac). Paste two lines: one line, nothing runs. Return
   in an empty field: nothing. Run `test56` (plans only) and `test43`.
3. **Sidebar, pill, handle (landscape iPad only).** Swipe a Mac card
   toward the left edge: the sidebar fades out, the handle shows. Tap the
   pill: the sidebar comes back. Tap the pill again: My Macs. Hide it
   again, tap the handle: it comes back. With VoiceOver, a card offers
   "Hide the Macs sidebar", and each card reads on its own. Portrait and a
   narrow Stage Manager window: no sidebar, no handle; the pill opens My
   Macs. Run `test40`, `test41`, `test59`.
4. **Settings › Deck.** Settings, scroll to Deck: "Learn from what I use"
   and "Clear what Pixel Hand learned" on both devices; Clear asks first.
   Run `test49` and `test35`.
5. **More.** With an app in front on the Mac, the strip's More sits at its
   trailing end in every width, even with the chips overflowing; scrolling
   the chips leaves it in place; it opens Shortcuts and search filters.
   Run `test37`, `test58`.
6. **iPhone tabs.** Run `test57`, then `test05`, `test16`, `test38`,
   `test39`, `test44`, `test47`, `test48`: no "not hittable" for
   `ph.tab.*`. By eye: the tab bar looks the same; the capsule no longer
   shimmers on its own when pressed, the tabs still light.
7. **iPhone landscape column.** The rail's column has no collapse and no
   handle (unchanged, by design); `test40` passes on iPhone.
8. **`test20`.** Run it twice in a row: the second run still narrows the
   panel.

**On the Mac:** nothing changed.

## PixelHandUITests changes

- `launch(extraArguments:)`; helpers `openDeckPages()`, `isPad`,
  `scrollSettings(to:down:attempts:)`.
- `test05`, `test38`, `test39`, `test44`: `openDeckPages()`.
- `test20`: launches with `-qa.resetTypePanelPlace YES`.
- `test35`: matches the Session row by ID, label or hex id; scrolls the
  Settings list.
- `test37`: More must be hittable without scrolling; types into the
  search field.
- `test40`: the card swipe must leave the handle; iPhone's rail column is
  expected not to collapse.
- `test41`: fails if the sidebar never hid; the pill must open the
  sidebar, not My Macs.
- `test46`: `openDeckPages()`, deck keys only, Home fallback, inspector and
  first-step-in-view checks.
- `test49`: `scrollSettings`, both rows asserted, switch by ID.
- New: `test56_AskReturnPlans`, `test57_TabBarHittable`,
  `test58_StripMorePinned`, `test59_SidebarCardsPillAndHandle`.
- IDs: none removed or renamed. No new controls, so no new IDs.

## Compile risks, most likely first

1. `AskSheet.swift`: the two-argument `onChange(of: model.request)` writing
   `model.request` back (iOS 17 API; `AskModel` is an `ObservableObject`).
2. `ContextStrip.swift`: the closures `{ if case .moreShortcuts = $0 { return true } else { return false } }` in `contains`/`filter`.
3. `MacsSidebar.swift`: `.accessibilityAction(named: Text(…), onCollapse)`
   with a stored `() -> Void`.
4. `KeyInspectorSheet.swift`: `actionSection` as `some View` returning a
   `Section` inside the `Form`'s `if/else`.
5. `PixelHandUITests.swift`: `UIDevice.current.userInterfaceIdiom` in the
   UI test target (UIKit comes through XCTest on iOS).

## Out-of-lane edits

- `DeckHandiOS/Surfaces/AskSheet.swift` (Ask, item 2): the `onChange` that
  turns a typed Return into a submit, and a 0.5 s guard in `submit()`.
- `DeckHandiOS/DeckHandApp.swift`: one line, `QALaunchResets.apply()` at
  launch (item 10).
- No Type panel files were touched (`b34-typepanel`'s); item 10 resets
  their stored keys from the Shell.

Lane: READY TO MERGE
