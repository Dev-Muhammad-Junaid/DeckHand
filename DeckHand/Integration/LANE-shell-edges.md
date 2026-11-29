# Lane: shell-edges (Layout A + C: edge handles, Mac pill hub, Ask button)

Branch: `claude/pixelhand-lane-shell-edges` (from `claude/pixelhand-integration`, build 32 queued, protocol 17, unchanged).
Implements `Product/Design/08-Deck-Rethink.md` §8 and the "Layout A + C" decision in `DECISIONS.md` (2026-11-30).

## Per-item table

| ID | Status | Note | Files |
|---|---|---|---|
| §8.1 Remove header sidebar button | Fixed | `SidebarToggleButton` is gone from the header and from the sidebar's title row (`ph.header.sidebar` no longer exists). The title row keeps its 56 pt height so the first card still lines up. | `Shell/ShellHeader.swift`, `Shell/MacsSidebar.swift` |
| §8.1 Remove right column button (landscape) | Fixed | In `columns` the Deck \| Ask row has no collapse button (`EdgeHandlePlan.columnShowsCollapseButton`). Portrait keeps it (`ph.column.collapse`). | `Shell/RightColumnChrome.swift`, `Shell/PixelHandShell.swift` |
| §8.1 Edge handle component `ph.edge.left` / `ph.edge.right` | Fixed | One `EdgeHandle` view for both sides: a 6 × 64 pt accent bar centred on the edge, 44 × 96 pt hit area. Tap or swipe in (≥ 24 pt, mostly sideways) opens. Left: in the margin the hidden sidebar leaves, overlaid on the window's leading edge. Right: in the collapsed column's 20 pt slot (it replaces the old chevron capsule `RightColumnHandle`). Light haptic on open. Panels keep the existing 180 ms fade (no slide, per the glyph and motion rule). | `Shell/RightColumnChrome.swift`, `Shell/PixelHandShell.swift`, Core `Design/EdgeHandlePlan.swift` |
| §8.1 Swipe out to close | Fixed | `EdgeSwipeOut` modifier: swiping the open sidebar toward the leading edge hides it; swiping the column's Deck \| Ask row toward the trailing edge collapses it. The column's swipe zone is only that row, so the strip's horizontal chip scrolling never collapses the column. VoiceOver: "Hide the Macs sidebar" on the sidebar, "Hide the column" on the Deck and Ask segments. | `Shell/RightColumnChrome.swift`, `Shell/MacsSidebar.swift` |
| §8.1 Tap outside to close on compact | Won't fix | No form shows these panels as an overlay: in `columns` they sit beside the canvas, and every narrower window plans another form with no sidebar. A tap outside lands on the trackpad and must stay a click. Recorded as `EdgeHandlePlan.closesOnTapOutside == false`. | Core `Design/EdgeHandlePlan.swift` |
| §8.2 Pill tap opens the sidebar | Fixed | In `columns` with the sidebar hidden, a tap on the pill shows it (`MacPillTap.showSidebar`). With the sidebar already showing, and in portrait or on iPhone, it opens My Macs as before. The hint changes to match. | `Shell/ShellHeader.swift`, `Shell/PixelHandShell.swift` |
| §8.2 Swipe pill to switch Macs (2+) | Fixed | `MacPillSwitchPlan` (Core): candidates are the Macs in reach in list order (My Macs, sidebar, ⌘1–⌘4), wrapping at both ends. 40 pt threshold, mostly sideways. Swipe left = next, right = previous. The pill follows the finger (×0.25, max 24 pt, none under Reduce Motion). On a switch you get a light haptic, and when the name changes it slides 24 pt in the swipe direction with a fade (just a fade under Reduce Motion or for changes from elsewhere). VoiceOver: "Next Mac", "Previous Mac". `MacSwitcher.pillSwitches` / `pillStep(by:)` use the plan. | Core `Macs/MacPillSwitchPlan.swift`, `Macs/MacSwitcher.swift`, `Shell/ShellHeader.swift` |
| §8.2 One Mac: no swipe, no chevron | Fixed | With fewer than 2 Macs in reach the drag gesture isn't attached (`including: .subviews`) and there are no switch actions. The pill's ⌄ is gone in the shell in every case: it no longer opens a dropdown. A second paired Mac that's offline doesn't count. | `DesignSystem/MacPill.swift` (out of lane, see below), `Shell/ShellHeader.swift` |
| §8.3 "✦ Ask" header button | Fixed | `AskShortcutButton` now shows the Ask glyph and the word "Ask" (`HeaderAskButton.title`), with "⌘K" only with a hardware keyboard, as before. The header now plans 112 pt for it (`HeaderAskButton.width`). The capsule hugs its content (min 44). It opens the column on Ask with the field focused, expanding it first if collapsed (existing `openAsk`, unchanged). ID `ph.ask` kept. | `Shell/MacsSidebar.swift`, Core `Design/HeaderAskButton.swift` |
| §8.4 Portrait / iPhone / narrow Stage Manager | Fixed | Handles only in the `columns` form (`EdgeHandlePlan.usesHandles`). Narrow Stage Manager windows plan `sideBySide`/`single`/`stacked`, so portrait rules apply automatically. Portrait: when the column beside the pad is collapsed, the bottom-right button beside the dock becomes "Show the deck"/"Show Ask" (`ph.column.expand`, `PortraitColumnButton`). Otherwise it's the Ask circle as before. ⌘K still opens Ask through a hidden button while it stands aside. iPhone is unchanged. | `Shell/PixelHandShell.swift`, `Shell/RightColumnChrome.swift` |
| §8.5 IDs and UI tests | Fixed | Kept: `ph.header.macPill`, `ph.ask`, `ph.column.deck`, `ph.column.ask`, `ph.column.collapse` (portrait), `ph.column.expand` (portrait bottom-right), `ph.sidebar.mac`. New: `ph.edge.left`, `ph.edge.right`. Removed with their controls: `ph.header.sidebar`. | `PixelHandUITests/PixelHandUITests.swift` |

## Linux results

- `swift test --package-path DeckHand/Core`: **1564 tests in 285 suites passed**. New suites: "Shell edge handles" (9 tests) and "Mac pill switch" (5 tests) in `Core/Tests/PixelHandCoreTests/ShellEdgesTests.swift`. Existing `HeaderAskButtonTests` and `RightColumnTests` still pass.
- `DeckHand/Scripts/linux-typecheck/run.sh`: build complete (it covers `Macs/MacSwitcher.swift`; the SwiftUI shell files can't be checked on Linux).
- `swiftc -parse PixelHandUITests/PixelHandUITests.swift`: OK; braces balance (425/425).

## Re-check steps

iPad Pro 11" simulator, connected to a Mac:

1. **Landscape.** The header has no sidebar button, and the column's Deck | Ask row has no collapse button. The header shows "✦ Ask" (with ⌘K when a hardware keyboard is attached).
   - Swipe the Macs sidebar toward the left edge. It fades out and a thin accent bar appears, centred on the left edge.
   - Tap the bar: the sidebar fades back in. Hide it again, then swipe right starting on the bar: it opens.
   - With the sidebar hidden, tap the Mac pill: the sidebar opens. Tap the pill again: My Macs opens.
   - Swipe the Deck | Ask row toward the right edge: the column collapses to a thin bar on the right edge. Tap the bar, or swipe left from it: the column comes back.
   - Collapse the column, then tap "✦ Ask": the column opens on Ask with the field focused and the keyboard up.
   - With two Macs in reach, swipe the pill left: you feel a light haptic, the next Mac connects, and its name slides in from the right. Swipe right to go back. The order wraps. With one Mac the pill doesn't move when swiped.
   - VoiceOver: on the pill, swipe up or down to reach "Next Mac" / "Previous Mac" (2+ Macs only). The sidebar has "Hide the Macs sidebar", and the Deck and Ask segments have "Hide the column".
2. **Portrait.** No edge bars on either side.
   - Split or Pointer preset: the column's collapse button is still there. Tap it: the column goes, and the bottom-right circle beside the dock becomes the column button.
   - Tap that circle: the column comes back, and the circle is Ask again.
   - ⌘K opens Ask in both states.
3. **Stage Manager**, window dragged down to iPhone width: no edge bars, the iPhone tab bar and Ask route as before. Widen it back to the `columns` form: the bars appear wherever a panel is hidden.

## PixelHandUITests changes

- `test13_RightColumn`: in landscape, collapses by swiping `ph.column.deck` to the right and restores with `ph.edge.right`. In portrait it uses `ph.column.collapse`, then `ph.column.expand` (now the bottom-right button).
- `test26_HeaderAskButton`: the width limit is now 120 pt (was 96), for the word "Ask".
- New tests in this lane's range:
  - `test40_EdgeHandles`: checks there's no header sidebar or column collapse button in landscape, that both handles work (44 pt targets, left one on the leading edge), and that portrait has no handles.
  - `test41_MacPillOpensSidebar`: the pill opens the sidebar, then My Macs; the swipe is recorded with one Mac and with 2+.
  - `test42_AskOpensCollapsedColumn`: "✦ Ask" opens a collapsed column on its Ask tab.
- `test10_MyMacs` is unchanged: it runs in portrait, where the pill still opens My Macs.

## Compile risks (most likely first)

1. `ShellHeader`: `simultaneousGesture(pillSwipe, including: switches ? .all : .subviews)`, the `.id(peerName)` plus asymmetric `.offset(x:)` transition inside a `ZStack`, and `.onChange(of:) { _, _ in }` (iOS 17 two-argument form, already used elsewhere).
2. `EdgeSwipeOut.swipe(_ content: Content) -> some View`: a helper taking the `ViewModifier.Content` type, plus `if`/`else` branches in `body(content:)` (the same pattern as `RequiresPro`).
3. `CloseColumnAction`: `accessibilityAction(named: Text, onClose)`, passing the closure positionally as the action argument.
4. `PixelHandShell.portraitColumnButton`: a `switch` in an `@ViewBuilder` func, and the hidden ⌘K `Button("Ask")` with `.keyboardShortcut(KeyEquivalent(HeaderAskButton.key), modifiers: .command)` inside `.background { }`.
5. `MacPill(…, action:, showsChevron:)`: the new `showsChevron` property comes after `action` in the memberwise order.
6. `AskShortcutButton`: `Label { Text(...) } icon: { PHGlyph }` with `.labelStyle(.titleAndIcon)`.
7. `RightColumnChrome.swift` now has `import PixelHandCore` (also re-exported; harmless).

Behaviour risks:
- A `simultaneousGesture` drag on the sidebar could compete with its vertical `ScrollView`. Only mostly-sideways drags of 24 pt or more act.
- `EdgeHandle` is a Button with a drag beside it, so a short swipe that ends inside the target may run open twice. That's harmless (same state), but you may feel two haptics.

## Out-of-lane edits

- `DeckHandiOS/DesignSystem/MacPill.swift` (design system): added `var showsChevron = true`, and the ⌄ shows only when `action != nil && showsChevron`. Every other caller behaves as before.
- `PixelHandShell.swift` is shared with `polish33`, which changes one transition line (`.pixelDissolve` in `canvas`). This lane didn't touch that line. The edits here are in `sideBySideLayout`, `columnsLayout`, `sideColumn`, `wideColumn`, the new `portraitColumnButton` and `setSidebarCollapsed`, and the `header()` helper.
- `ShellHeader.swift`'s `onShowSidebar` parameter and the `SidebarToggleButton` struct were removed (nothing else used them). `SidebarTogglePlacement` (Core) is still used by the sidebar for its row height and padding.
- The Deck's contents (`smart-shortcuts`) weren't touched.

Lane: READY TO MERGE
