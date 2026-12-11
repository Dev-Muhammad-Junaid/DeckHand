# Lane: build 38 findings, shell (b39-shell)

Branch `claude/pixelhand-lane-b39-shell`, from `claude/pixelhand-integration`
at `404feef` (build 38 results, part 2). Protocol unchanged, fixtures not
re-recorded, Deck schema unchanged. Loom not touched. Live-sync and mirror
code not touched (the `b39-sync` lane owns them). No new UI test numbers.

Nothing here ran on a simulator or a Mac (Linux only). The root cause below
comes from the build 38 cover lists matched against the code. The walks
listed at the end confirm it.

## 1. P1: the iPhone tab bar (VG-003, third attempt)

### Root cause

**It was the badge layer that `phGlassGroup` drew over the whole bar, and
the walks made it visible to accessibility.**

- `phGlassGroup` (`PHGlass.swift`) still applied `controlBadgeLayer()`
  after build 38. That is an `overlayPreferenceValue` holding a
  `GeometryReader` laid over the whole group, so it is drawn *above* every
  control in it. It was there to draw badges above a `GlassEffectContainer`,
  which build 38 removed.
- The layer had `.allowsHitTesting(false)`, so a finger went through it to
  the tab. It also had `.accessibilityHidden(!ControlBadgeView.exposedForQA)`,
  and **every walk launches with `-qa.exposeBadges YES`** (`launch()`, for
  `test25`). So in the walks the layer's `GeometryReader` was an
  accessibility container above the tabs and Ask. XCTest's hit test landed
  on it, and every `ph.tab.*` read "there but not hittable".
- **The frames match exactly.** The tab bar applies `phGlassGroup` to the
  tabs plus Ask, *without* the rail's keyboard circle
  (`SurfaceTabBar.body`):
  - portrait (16, 778, 370 × 62): 402 − 2 × 16 margins = 370 wide, and the
    rail height of 62;
  - rail (70, 58, 62 × 192): two tabs (2 × 54 + 2 + 2 × 4 = 118), the
    spacing, and Ask (62). That is 192 because the keyboard circle is
    outside the group.
  No other layer has those frames: the capsule is the tab group's
  `.background` (narrower, Ask not included), and Ask's glass is Ask's own.
- That explains why real fingers worked, why Ask went "not hittable" too
  once its glass stopped being the group's (build 38), and why build 37's
  and build 38's fixes to the glass itself didn't help.

**The full-window `Other`, listed last.** The last child of the shell's
`ZStack` (`PixelHandShell.body`) is `TypePanelHost`, a full-window
`GeometryReader` + `ZStack` laid over every form. When it showed nothing,
it was still in the hit-test and accessibility tree, above the tab bar and
the strip.

**More (`test37`, `test58`).** In portrait (301, 658) More sits in the strip
under the full-window host. In landscape (707, 120) it sits just under the
rail column's header, which is also a `phGlassGroup` with the same layer.
Both covers are gone now. "Likely" until `test37` and `test58` pass: build 38
attached no cover list for More.

### Fix

| What | Change | File |
| --- | --- | --- |
| Badge layer | Removed. `phGlassGroup` adds nothing now: no container, no overlay. Each badge is its control's own last overlay with `zIndex` 1, which is still above that control's glass. That path already served every badge outside a group (`MacPill`, `AppDock`, `PHButton`, `RequiresPro`, `FreeMacBadge`, `MacsSidebar`). The preference key, the environment flag and `controlBadgeScope()` went with it, and its three sheet call sites are now one line shorter each. | `DesignSystem/ControlBadge.swift`, `DesignSystem/PHGlass.swift`, `Store/RequiresPro.swift`, `Transfer/TransferSheetPresenter.swift`, `DesignSystem/Feedback.swift`, a comment in `DesignSystem/MacPill.swift` |
| Type panel host | `.allowsHitTesting(model.isShown)` and `.accessibilityHidden(!model.isShown)` on the host. With no panel or pill up, it is out of both trees. The keyboard guide reader in its background was already hidden and non-interactive. | `Keyboard/TypePanel.swift` (the host's modifiers only; no live-sync code) |

### Audit of every layer over the iPhone tab bar

| Layer | Where | Verdict |
| --- | --- | --- |
| Tabs' glass capsule | `SurfaceTabBar.tabGroup` `.background { … }`, `.allowsHitTesting(false)`, `.accessibilityHidden(true)` | Clear (behind) |
| Ask and rail keyboard glass | Their own `phGlass`, which is `.glassEffect` or `.background` behind the content | Clear |
| Glass group badge layer | `phGlassGroup` → `controlBadgeLayer()` overlay | **Cover. Removed.** |
| Material fallback shadow and stroke (before iOS 26) | `PHGlassBackground`: `.background` plus a stroke `.overlay` on the control itself | Clear (it is the control's own) |
| Safe-area fill | `PixelHandTheme.canvas.ignoresSafeArea()`, first in the shell's `ZStack` | Clear (bottom) |
| Bottom inset (strip, dock, tab bar) | `tabbedLayout` `.safeAreaInset(edge: .bottom)` | Clear (the bar's own container) |
| Toast host | `ContentRootView` `.overlay(alignment: .top) { switchToast }`: top-aligned and sized to the toast. The failure toast is `.allowsHitTesting(false)` | Clear (never over the bar) |
| Floating screen tile | `FloatingScreenTile` `.overlay` on `canvas(…)` only. The bar is in the bottom inset, outside the canvas | Clear (mirror code, untouched) |
| Keep-out reporters | `mirrorTileKeepOut` and `loupeKeepClear`: `GeometryReader` in `.background`, `.accessibilityHidden(true)` | Clear |
| Keyboard guide reader | `TypePanelHost` `.background`, hidden, no hits | Clear |
| Type panel host | Full window, last in the shell's `ZStack` | **Cover while empty. Fixed.** |
| Shell key commands | `.background { ShellKeyCommandsView }` | Clear |
| Authorization card and onboarding | Only while not granted or not onboarded | N/A |

### Layering rule

New `07-Polish-Spec.md` §14, "Layering over controls". §10's "Layer" row is
updated. In short:
- a control is the topmost element at its own centre;
- nothing is drawn above a group of controls;
- a bar's chrome goes in `.background` (no hits, hidden) or the control's
  own `phGlass`;
- badges belong to their own control;
- a full-window host takes no hits and is hidden while it shows nothing;
- measuring views go in `.background`;
- a QA switch exposes an element, never a container around it.

### Guard

`assertTopmost(_:tag:)` in the UI tests takes one snapshot of the app's tree
and finds the last element (depth first; later siblings are above earlier
ones) whose frame holds the control's centre, skipping the app and window
nodes. That element must be the control or inside it. If not, the walk fails
with the cover's type, ID, label and frame, and attaches the cover list
(`reportCover`). It is used:
- for every `ph.tab.*` in `test57`, portrait and rail;
- for `ph.chip.more` in `test37` and `test58`.

A Core test can't check this: hit testing only exists on the device.

## 2. Walk fixes (the app was right)

| Walk | Fix |
| --- | --- |
| `test69`, `test72` (and `test04`'s More check) | `closeMenu(openedBy:item:)` never taps the button now. While the menu is up it presses Escape. If the menu is still up, it taps a point of the window clear of the menu's items (grown by a row), `app.menus`, and the button. That point is top centre first (the old dismiss point), then the middle and the left side. It taps nothing once the menu has gone. It fails if the menu stays up or if Settings opened. |
| `test49` (iPad) | New `isLaidOutAndHittable`: `exists`, then the frame on screen with its centre in the window, and only then `isHittable`. `scrollSettings`, the Learn check, the switch and Clear all use it. If Clear still can't be reached after scrolling, the walk fails with the frames instead of throwing "Activation point invalid". |
| `test19` | After `closeMacMissionControl()`, the new `bringScratchToFront()` taps the `PH_QA_SCRATCH_APP` dock icon (default TextEdit), falling back to the dock's app search. That sends `launchApp`, which brings the scratch document forward. It then waits until the Type panel's target names the scratch app, so `test28` can run straight after it in sync mode. |
| `test43` | Palette results must sit **under** the field (VG-009): the row's `minY` ≥ the field's `maxY`. |
| `test46` | A draft's buttons must read Run · Save as key · Edit · New request (VG-005), in reading order across a wrapped row. It checks every one on screen of `ph.ask.run`, `ph.ask.saveAsKey`, `ph.ask.edit` and `ph.ask.newRequest`, and requires Run. |

## Checks run here

All on Swift 6.2 for Linux:
- `swift test --package-path DeckHand/Core`: 1971 tests in 370 suites pass.
- `DeckHand/Scripts/linux-typecheck/run.sh`: "Build complete". None of the
  changed app files is on its list: they are SwiftUI or UIKit.
- `swiftc -parse` passes for `PixelHandUITests.swift` and the seven changed
  iOS files, so their braces balance.

## Walks for the Mac

One simulator at a time, as the owner asked.

**iPhone 17 Pro:**
1. `test57`: every `ph.tab.*` is hittable and the topmost element at its
   centre, in portrait and in the rail. Each tab selects.
2. `test47` (Deck tab, then Now), `test70` ("Ask didn't open" is gone).
3. `test37` (portrait and landscape) and `test58`: More is hittable and
   topmost, and opens the Shortcuts sheet.
4. `test69`, `test72`: the More menu closes without opening Settings, in
   portrait and landscape.
5. By eye: the header's Send dot and the free plan's Pro lock still sit on
   their circles' rims, above the glass (`test25` with `PH_QA_FREE=1`
   checks the colour). Open the Type panel, then close it, then tap a tab:
   it works with a finger and in the walk.

**iPad Pro 11":** `test49`, `test72` (portrait and landscape at AX3). Also
`test25` for the badges.

**Mac group (scratch TextEdit in front, with the owner's OK):** `test19` then
`test28` straight after it with `PH_QA_LIVE_SYNC_READY`. The badge reads
Sync, not "Typing blind". Then `test43` and `test46`.

**If a tab is still not hittable**, `assertTopmost` names the new cover.
Read its message first: it is the element to look for in the code.

## Compile risks

1. `PHGlass.swift`: `phGlassGroup` returns `self` as `some View`.
2. `ControlBadge.swift`: the layer types are removed. Anything outside
   these files that names `controlBadgeLayer()`, `controlBadgeScope()` or
   `ControlBadgeKey` fails to build. A search of the tree finds none.
3. `TypePanel.swift`: `.allowsHitTesting(Bool)` and
   `.accessibilityHidden(Bool)` on the host, after
   `.ignoresSafeArea(.keyboard, edges: .bottom)`.
4. UI tests:
   - `XCUIElementSnapshot.elementType` is compared with `.application` and
     `.window`;
   - `app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])`;
   - `app.menus`;
   - `app.coordinate(withNormalizedOffset: .zero).withOffset(_:)`.

Lane: READY TO MERGE
