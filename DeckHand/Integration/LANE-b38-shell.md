# Lane: build 37 findings, shell, navigation and Deck (b38-shell)

Branch `claude/pixelhand-lane-b38-shell`, from `claude/pixelhand-integration`
at `04b272f` (build 38 briefs). Brief: `BRIEF-b38-shell.md`. Protocol
unchanged (**19**), fixtures not re-recorded. Deck schema unchanged. Loom
not touched. UI test range: `test72`–`test75` (all four used).

Nothing here was run on a simulator or a Mac (Linux only). A cause marked
"likely" comes from the code, the visual guide's descriptions and the walk
notes, not from a device. The re-check steps say how to confirm each one.

## The common cause behind items 1–3 (likely)

`phGlassGroup` wrapped the tab bar, the header and the mirror's toolbar in
a `GlassEffectContainer`. The container renders every glass shape inside it
in one combined layer **above** the row's other content (OT-14 already saw
badges drawn under it), and it merges neighbouring glass within its spacing
into one shape. That fits every symptom:

- VG-003: the tabs' capsule (since b37 a sibling *behind* the tabs) was
  drawn *over* them, washing out Pointer, Screen and Deck.
- `test57`, `test47`, `test16` and probably `test70`: the tabs' glass merged
  with Ask's interactive glass beside it, so the hit test at a tab answered
  that glass. Ask, being that glass's own content, was always hittable.
- `test69`: iPad landscape's header has the ⌘K Ask button among its glass
  circles, so More's glass merged with its neighbours' there and not in
  portrait.

`phGlassGroup` no longer makes a container. Each control keeps its own glass,
drawn behind its content, and badges still draw in their layer above. The
only loss is the morph between neighbouring glass shapes.

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| 1. VG-003 (P1), iPhone tab bar; `test57`, `test47`, `test16`, `test70` | Fixed (likely cause) | See the common cause above. The tab capsule is drawn behind the tabs, and each tab is the top of its own hit test. The layout presets' capsule had the same "buttons as one glass's content" pattern, so it's a background shape now too. `test57` already attaches the "cover" list if a tab is still not hittable. | `DesignSystem/PHGlass.swift`, `Shell/SurfaceTabBar.swift`, `Shell/LayoutPresetPicker.swift` |
| 2a. More's search doesn't filter (`test37`, `test58`, both devices) | Fixed (walk bug) | The app filtered. The walks asked `app.staticTexts.containing(…)`, which matches a static text that has a matching *descendant*, and a text has none, so it never matched. The walks now use `searchFiltered()`: the new ID `ph.apps.shortcuts.noMatch`, else `staticTexts.matching(…)`. The same query bug in `test21`'s "Types into" check is fixed (one line). | `AppShortcutsSheet.swift`; UI tests |
| 2b. iPhone More not hittable: portrait (325, 658), landscape x 731 | Fixed (likely, item 1) | In portrait More sits just above the dock and the tab bar's glass group. In landscape it sits just under the rail column's header glass group. With no container there's no combined glass layer to take its hit test. If it's still not hittable, both walks now attach `reportCover` for `ph.chip.more`. | `PHGlass.swift`; UI tests |
| 3a. iPad landscape: left handle doesn't open the sidebar (`test40`, `test59`; third build) | Fixed (root cause in the layout) | Builds 36–37 fixed the gesture side, so this time I looked at the layout. The leading handle was the only panel control laid as an **overlay over the whole columns row**: conditional, with its 44 pt target half off-screen (x −12…32). The trailing handle is the same `EdgeHandle`, but as a member of the row, swapped with its column in an if/else, and it has worked in every build (`test71`). Both are now members of the row: the leading handle takes the sidebar's slot (`if sidebar … else if handle …`), so it can't outlive the sidebar's return or sit under the row. Its 44 pt target starts at x 0. `test40` asserts that the handle goes when the sidebar opens, and the new `test73` checks this with diagnostics. | `Shell/PixelHandShell.swift`; UI tests |
| 3b. `ph.header.more` not hittable in iPad landscape (`test69`) | Fixed (likely, item 1) | See the common cause above. `requireTap` already attaches `reportCover`. | `PHGlass.swift` |
| 4. VG-032, AX3: Settings not on screen in More (`test04`, `test09`, `test12`) | Fixed | Settings now leads the menu at every size, and Disconnect ends it. At the Huge band (AX3–AX5) the folded circles go into one submenu, "Screen, capture and more" (`ph.header.moreActions`), so the menu is three rows (`ShellMoreMenuPlan`). ⌘, already opens Settings (DA-047). New walk `test72` runs at AX3 on both devices and orientations. | Core `Build38ShellPlans.swift`; `Shell/ShellHeader.swift`; UI tests |
| VG-010 (P2) key labels cut | Partly | Labels get two lines first. The chord shrinks (scale 0.6, then a 9 pt face), then drops, before the label truncates (`ViewThatFits`). Duplicate names already show the menu caption. **Left:** "the last row is cut by the page frame" on iPad. I couldn't place it without the screenshot. The Now page and Pages both scroll. | `DesignSystem/DeckKey.swift` |
| VG-011 (P2) every Action shows "T" | Fixed | An Action key whose stored glyph is a placeholder (Type, Build, Keyboard) draws its first real step: an app's icon for opening or working in an app, Ask for a question, Type for typing, or the Mac action's own glyph. A glyph the person chose or drew is kept (`ActionKeyGlyph`, `DeckGlyphs.resolveForDisplay`). | Core `Build38ShellPlans.swift`, `Deck/ShortcutLabel.swift` |
| VG-012 (P2) navy keys, "?" | Fixed | The navy face is for the Navy colour only (`DeckKeyFacePlan.usesSystemFace`). The "?" is now the Ask glyph, with "Asks first" on keys ≥ 96 pt and on rows (`AsksFirstMark`). The Now page explains it once under its rows when a shown key asks first. | `DeckKey.swift`, `Deck/DeckKeyButton.swift`, `Deck/NowPageView.swift` |
| VG-013 (P2) Deck at AX3 | Fixed | The rows (AX3–AX5) put the chord under a two-line label that shrinks before it breaks a word. They carry the Asks first mark and, in edit mode, the red remove button. "Add key" stays a row. In the Pages header, the controls (pin, Mac ⋯, Edit / Undo, the page menu, Done) wrap to a second line instead of being cut. | `DeckKey.swift`, `DeckKeyButton.swift`, `Surfaces/DeckSurface.swift` |
| VG-014 (P2) Now's empty state | Fixed | Under "No keys for this app yet", the button "Add keys for <app>" (`ph.now.addKeys`). It opens the front app's page in Pages, in edit mode, and makes the page if there's none. | `NowPageView.swift`, `Deck/NowDeckTabs.swift` (the Deck's own switch), `PixelHandShell.swift` (the column) |
| VG-015 (P2) confirm popover | Fixed | New `KeyRunConfirmSheet`: an opaque `raised` sheet with the question, where the typing goes, Cancel and a cobalt Run (`ph.deck.confirm`, `.run`, `.cancel`; Run keeps the label "Run" for the walks). It opens large at accessibility sizes. Used by deck keys and the Mac menu's keys. New walk `test74` (taps Cancel only). | `Deck/KeyRunConfirmSheet.swift` (new), `DeckKeyButton.swift`, `DeckSurface.swift` |
| VG-016 (P2) Edit key sheet | Partly | A key that types shows a locked row: the lock glyph, "Asks before running" and "Always", with the reason in the footer (same ID `ph.inspector.asksFirst`). The switch is cobalt elsewhere. Steps read in words and sentence case ("Open Safari", "Press Return", no ↩️ emoji; `ActionStepText.rowTitle`). ▷ is now "Test" with a 44 pt target. Each step has a visible ⋯ menu (`ph.action.stepMenu`) with Move up, Move down, Add step after and Delete, and swipe-to-delete stays. Add step opens a step picker sheet (`ph.action.stepKind` rows). **Left:** drag handles (the ⋯ menu stands in for them). | `Deck/KeyInspectorSheet.swift`, `Actions/ActionStepsEditor.swift`, Core `Build38ShellPlans.swift` |
| VG-020 (P2) glyph-only controls | Partly | Every glass circle (`GlassCircleButton`), More, capture, the layout presets, the dock's search and keyboard, the column's expand and handles, Ask's circle, and the Deck's pin, page menu and Mac menu now name themselves in a tooltip (`.help`) and, at accessibility sizes, in the Large Content Viewer on a long press. More's glyph is ⋯ (item 21). **Left:** visible text labels at regular width (the header's fit plan would need re-measuring). Send and the Type panel's controls (ACCEPT) belong to `b38-surfaces`. | `PHButton.swift`, `ShellHeader.swift`, `AppDock.swift`, `RightColumnChrome.swift`, `MacsSidebar.swift`, `DeckSurface.swift` |
| VG-021 (P2) one glyph, two meanings | Partly | More is ⋯ (`ShellGlyphs.more`); the sliders are Settings only. Dashed now means only a ghost or a suggestion: the strip's More and the "App chips · Pro" chip are solid (Pro has the lock glyph), and the edit grid's dashed empty slots are gone. **Left:** the Send / submit arrow (`b38-surfaces`), and the dock's trailing button (Ask, or the sidebar glyph while the column is closed). | `ContextStrip.swift`, `ShellHeader.swift`, `DeckSurface.swift` |
| VG-028 (P2) Pointer landscape | Fixed (strip); Partly (height) | Split gives the pad's pane at least 240 pt, but the surface measured itself inside its own 8 pt inset (232), so the strip hid on rotation. The strip rule now reads the pane, inset included (`PointerSurfaceLayout.showsClickStrip(paneHeight:bottomInset:)`). **Left:** a 300 pt pad. It would mean shrinking Split's screen everywhere, and `PaneSplit`'s tested numbers. | Core `Input/PointerCaption.swift`; `Surfaces/PointerSurface.swift` |
| VG-029 (P2) column collapse in landscape | Fixed | The open column shows its collapse button in landscape again (`EdgeHandlePlan.columnShowsCollapseButton`). The swipe and the handle still work, and the handle has a tooltip. iPhone landscape: the rail's column holds the header and never collapses, by design. That's the "no visible result". New walk `test75`; `test40` updated. **Left:** the one-time hint. | Core `EdgeHandlePlan.swift`; `RightColumnChrome.swift`; UI tests |
| VG-030 (P2) AX3 cards | Partly | At AX sizes the Now rows' titles take two lines, and the keys are rows (VG-013), so no word breaks mid-word. **Left:** Ask's placeholder belongs to `b38-surfaces`. | `NowPageView.swift`, `DeckKey.swift` |
| VG-031 (P2) Screen tile over Now/Pages | Fixed (tile); Partly (pill) | New keep-out part `.deckTabs`: the floating tile keeps clear of the Deck's Now \| Pages switch, and its home is under the lowest of the switch and the page header (`MirrorTilePlacement.surfacePlan(deckTabs:)`). Now's empty sentence reports `.deckEmptyState`. **Left:** the desktop-dots "pill" keeps its VoiceOver label ("Desktop 1 of 2") and has no visible label. | Core `Mirror/MirrorTilePlacement.swift`; `Mirror/MirrorTileKeepOut.swift`, `NowDeckTabs.swift`, `NowPageView.swift` |
| VG-034 (P2) strip More over Undo | Fixed | More is a solid chip with the ⋯ glyph, pinned after the row at its own size, above the row's fade. | `Shell/ContextStrip.swift` |
| VG-041 (P3) AX3 icon-only segments | Won't fix (this lane) | It needs the Now · Pages · Ask switch re-laid out for two-line segments at AX3. Not cheap. | — |
| VG-042 (P3) remove badges, empty slots | Fixed | Red badge, pixel close glyph, 44 pt target (`RemoveKeyBadge`). The grey dashed slots are gone; "Add key" is the one empty slot. | `DeckKey.swift`, `DeckSurface.swift` |
| VG-043 (P3) counter and dots | Fixed | The page dots (44 pt row target) are the one indicator; the header's counter is gone. | `DeckSurface.swift` |
| VG-044 (P3) Now reasons | Won't fix | The Mac keys' "Mac" is the plan's reason. A usage reason needs `NowPagePlan` to rank Mac keys by use, which is not cheap. | — |
| VG-045 (P3) Edit key sheet tokens | Won't fix | It's a re-skin of the inspector's segmented control and dark tokens. Not cheap. | — |
| VG-046 (P3) glyph mismatches | Partly (decision) | System menus (More, Capture, the Deck's ⋯) keep SF Symbols: the system draws them and they follow its menu style (DA-019). The Settings rows are `b38-surfaces`'. | — |
| VG-047 (P3) Capture and Send in reach | Won't fix | A design call for landscape's dock. Not cheap. | — |
| VG-053 (P3) portrait mirror toolbar fades | Won't fix | It's the mirror pane's fade timing. Not cheap. | — |
| VG-056 (P3) one-Mac sidebar | Fixed | With one Mac, its card shows the whole name on two lines, and the sidebar offers "Pair another Mac" (`ph.sidebar.addMac`, opens My Macs). It isn't called "Add another Mac" because `test59` uses that label to detect My Macs. **Left:** the pill showing only the front app. | `Shell/MacsSidebar.swift` |
| VG-057 (P3) 10 editing chips | Fixed | While a Mac text field has focus, the strip keeps 3 app chips plus Copy, Paste and Undo (numeric: Decrease, Increase, Undo; password: Paste). That's six at most. Typing, Delete, Return and the arrows are on the keyboard and the Type panel (`ContextStripPlan.editingActionIDs`). | Core `Build38ShellPlans.swift`; `ContextStrip.swift` |

## Linux results

- `swift test --package-path DeckHand/Core`: **1910 tests in 358 suites
  passed** (build 37: 1889 / 351). New in `Build38ShellTests.swift`: 7 suites,
  21 tests. Changed: one expectation in `ShellEdgesTests` (landscape now
  shows the collapse button, VG-029). Swift Testing only; no `TextRange`
  use. Memberwise initialisers called: `DeckKey(id:appearance:action:)`,
  `KeyAppearance(label:glyph:)`, `MirrorRect(x:y:width:height:)`,
  `RightColumnPlan(plan:preset:collapsed:)`, each in declaration order.
- `DeckHand/Scripts/linux-typecheck/run.sh` (default list): **Build complete**.
- `swiftc -parse` passes on every changed Swift file (29), including
  `PixelHandUITests.swift`. The UI tests' braces balance (761 / 761), and
  their 67 test names are unique.

## Re-check steps

On the iPad Pro 11" simulator, in portrait, in landscape and in a Stage
Manager window dragged down to iPhone width; then on the iPhone 17 Pro.

1. **Tab bar (VG-003), iPhone, and a narrow Stage Manager window.** The
   Pointer, Screen and Deck labels are at full contrast in light and dark,
   with the glass capsule behind them and Ask's circle beside it. They no
   longer morph together. Run `test57`, then `test47`, `test16` and `test70`.
   If a tab is still not hittable, read `test57`'s "Elements at ph.tab.…
   centre" attachment.
2. **More (strip).** With an app in front, More is a solid chip with ⋯
   pinned at the strip's end, and nothing shows through it. Its sheet's
   search for "zzzq" shows "No shortcuts match". Run `test37` and `test58`
   in both orientations, on both devices.
3. **Left handle, iPad landscape.** Hide the sidebar (swipe a card out):
   the thin bar sits at the very left edge, in the sidebar's place. Tap it:
   the sidebar comes back and the bar goes. Then the pill: same. Portrait
   and narrow windows have no handles. Run `test73`, `test40`, `test59`,
   `test41` and `test71`.
4. **Header More, iPad landscape.** It's ⋯, it opens, and Settings is
   first. Run `test69`.
5. **AX3** (Settings › Accessibility › Larger Text, AX3). More lists
   Settings, "Screen, capture and more" and Disconnect, all on screen. Run
   `test72`, then `test04`, `test09` and `test12` at AX3 (the AX3 walk
   set), and `test09`, `test12`, `test35` and `test49` at the default size.
6. **Deck.**
   - Keys: labels on two lines, the chord smaller or gone before a label is
     cut. Action keys draw their app's icon or kind. Only Navy-coloured keys
     are navy. Asks-first keys show the Ask mark, with "Asks first" on wide
     keys.
   - Run a key that asks first: an opaque sheet with Cancel and a blue Run,
     even over the mirror. At AX3 it opens large.
   - Edit mode: red remove badges, one "Add key" slot, no grey slots.
   - AX3: rows with the chord under the name; Edit wraps instead of being
     cut. Pages shows dots only.
   - Now, with an app that has no keys: "Add keys for <app>" opens its page
     in Pages, in edit mode.
   - Run `test05`, `test38`, `test39`, `test46` (Add step opens a picker
     now; the walk only scrolls to the button), `test47` and `test74`.
7. **Edit key sheet.** On a typing key, "Asks before running · Always" has
   the lock. Steps read "Open Safari", "Type “youtube”" and "Press Return".
   Each step has "Test" and a ⋯ menu.
8. **Pointer, iPad landscape, Split.** Click / Right-click stay under the
   pad after rotating. Run `test11` (visual guide) or check by hand.
9. **Right column, iPad landscape.** The collapse button shows beside Now ·
   Pages · Ask. Tapping it collapses the column to the right handle, and the
   handle brings it back. iPhone landscape: no collapse button. Run `test75`.
10. **Screen tile, iPhone portrait, Deck tab, mirror on.** The tile sits
    below Now \| Pages and clear of Now's empty sentence.
11. **Strip with a Mac text field focused.** At most 3 app chips, then
    Copy, Paste and Undo.

**On the Mac:** nothing changed.

## Walks the Mac should run

Targeted, both devices unless noted:

- **Send nothing to the Mac:**
  - `test57`, `test47`, `test16` (iPhone);
  - `test73`, `test40`, `test41`, `test59`, `test71`, `test75` (iPad landscape; `test75` also checks the iPhone rail);
  - `test69`, `test72` (AX3), `test37`, `test58`, `test70`, `test09`, `test12`, `test35`, `test49`;
  - `test05`, `test38`, `test39`, `test74` (Cancel only).
- **Act on the Mac** (owner's OK; scratch TextEdit in front): `test04` (also
  at AX3), `test21` (its confirmation is now the Deck's sheet), and `test46`.

## PixelHandUITests changes

- New helper: `searchFiltered()`.
- Changed:
  - `test37` and `test58`: search check via `searchFiltered()`, and `reportCover` on a not-hittable More.
  - `test40`: the collapse button exists in iPad landscape (VG-029), a cover report before the handle tap, and the handle must go when the sidebar opens.
  - `test21`: one query, `containing` → `matching`.
- New:
  - `test72_SettingsReachableAtAX3` (launches at AX3 with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL`);
  - `test73_LeftHandleOpensSidebar`;
  - `test74_KeyConfirmSheet`;
  - `test75_ColumnCollapseButtonLandscape`.
- New IDs: `ph.apps.shortcuts.noMatch`, `ph.header.moreActions`,
  `ph.deck.confirm`, `ph.deck.confirm.run`, `ph.deck.confirm.cancel`,
  `ph.deck.key.removeBadge`, `ph.now.addKeys`, `ph.action.stepMenu`,
  `ph.action.stepKind`, `ph.sidebar.addMac`. None removed or renamed.
  `ph.chip.more` and `ph.inspector.asksFirst` keep their IDs. The
  confirmation's buttons keep the labels "Run" and "Cancel".

## Compile risks, most likely first

1. `DesignSystem/DeckKey.swift`:
   - `ViewThatFits(in: .vertical)` over three calls of a private `face(chord:chordFont:)` that takes `Font?`.
   - `DeckKeyRow.body` is an `if let` / `else` that returns different view types (relies on `body`'s implicit `@ViewBuilder`).
2. `Deck/KeyRunConfirmSheet.swift`: `presentationBackground(_:)`,
   `Set<PresentationDetent>` with `.height(250)`, and `ViewThatFits(in:
   .horizontal)`. All iOS 16.4+, and the target is 17.4.
3. `Surfaces/DeckSurface.swift`: `.sheet(item: $macConfirm)` over
   `PixelHandCore.DeckKey?` (`Identifiable`), and `ViewThatFits` in both
   headers.
4. `Actions/ActionStepsEditor.swift`: a `.sheet` on the Add step button
   inside a `Form` section; a `Menu` per row whose content is the existing
   `@ViewBuilder rowMenu(_:)`; and the new private `StepKindPicker` (`List`
   over `ActionStepKind.allCases`).
5. `Shell/ShellHeader.swift`: a nested `Menu` inside the More menu, a
   `@ViewBuilder foldedItems(_:)` using `lockable` (generic), and
   `.menuOrder(.fixed)` on More.
6. `DesignSystem/PHGlass.swift`: `phGlassGroup` is now `_ = spacing; return
   controlBadgeLayer()`. The `GlassEffectContainer` code is gone.
7. `Shell/PixelHandShell.swift`: a `let` before the `HStack` in the
   `@ViewBuilder columnsLayout`, and an `if … else if …` in the row.

## Out-of-lane edits

- `DesignSystem/PHGlass.swift` (shared): `phGlassGroup` makes no
  `GlassEffectContainer`. It also affects the mirror pane's toolbar
  (`MirrorPane.swift`, Screen chrome), whose glass circles no longer morph.
- `DesignSystem/PHButton.swift` (shared): `GlassCircleButton` adds `.help`
  and a Large Content Viewer label. Additive only.
- `DesignSystem/DeckKey.swift`: the Deck's key and row components. New
  `AsksFirstMark` and `RemoveKeyBadge`; `DeckKeyRow` gains `asksFirst` and
  `onRemove`, both defaulted and inserted in declaration order. Every call
  site was checked.
- `AppShortcutsSheet.swift` (More's sheet): one accessibility ID.
- `Mirror/MirrorTileKeepOut.swift`, and Core
  `Mirror/MirrorTilePlacement.swift`: a new keep-out part, `.deckTabs`, and
  a defaulted `deckTabs:` parameter. Existing callers are unchanged.
- Core, existing files:
  - `Deck/ShortcutLabel.swift` (`resolveForDisplay`, Actions only);
  - `Design/EdgeHandlePlan.swift` (`columnShowsCollapseButton`);
  - `Input/PointerCaption.swift` (a new overload).
- Core, new: `Design/Build38ShellPlans.swift`,
  `Tests/…/Build38ShellTests.swift`.
- `PixelHandUITests.swift`: only the walks named in the brief, `test21`'s
  one query, the new helper, and `test72`–`test75`.

## Notes for the coordinator

- Items 1, 2b and 3b share one likely cause, the glass container. If a tab
  or More is still not hittable, the cover attachments name what the hit
  test lands on.
- Item 3a changes the leading geometry a little: with the sidebar hidden,
  the handle's slot (20 pt and the 16 pt gap) replaces the 24 pt margin, so
  the centre column is 12 pt narrower.
- Changes people will notice: the Deck's confirmation is a sheet (not a
  popover), Mac actions are no longer navy unless coloured Navy, and the
  strip shows fewer editing chips.

Lane: READY TO MERGE
