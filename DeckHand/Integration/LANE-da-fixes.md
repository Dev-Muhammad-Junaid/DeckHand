# Lane da-fixes: fixes for the design audit's proposed findings

Branch `claude/pixelhand-lane-da-fixes`, from `claude/pixelhand-integration`
(`f703c90`). Protocol unchanged (19). Brief: `BRIEF-lane-da-fixes.md`. The
findings are in `LANE-design-audit.md`. No UI walks were needed, so test64
and test65 are unused.

## Decisions applied

- **DA-031, Screen:** every string a person sees says "Screen" for the
  surface: Settings › Screen, the PiP explainer, the Pro gate, the App
  Intent ("Show or Hide Screen", modes Show/Hide/Toggle), accessibility
  labels, the loupe's messages and the Mac's audio notice. "Live mirror"
  is left only in the paywall's feature description:
  `SubscriptionCopy.detail(.mirror)` is "A live mirror of your Mac's
  screen…". Code names still say mirror.
- **DA-032, pointer:** "Follow pointer" (mirror menu), "Follow the
  pointer" (display picker), "Follow the pointer between displays"
  (Settings), and "The pointer is on …". The Type panel's "Pastes at the
  Mac's cursor" refers to the text cursor, not the pointer, so I left it.
- **DA-033, Shortcuts:** the per-app sheet, the dock item and the strip
  item stay "Shortcuts". Apple's app is "the Shortcuts app". A key that
  runs one is a "Mac shortcut": the action kind "Mac shortcut", "Run the
  Mac shortcut “Tidy”", "Mac shortcut name", the "Mac shortcuts" page, and
  "Add a key that runs a Mac shortcut from the Shortcuts app.". Ask's
  copy and errors follow the same rule.
- **DA-034, Forget:** My Macs' "Remove from My Macs" now reads "Forget".
- **DA-035, Pro feature name:** `SubscriptionCopy.title(.decks)` is "Deck
  and Actions", with the detail line "Keys for the app in front, your own
  pages and Actions that run several steps." The Settings free-plan blurb
  moved to Core as `SubscriptionCopy.freePlanDetail`: "Pro adds the Deck
  and Actions, the Screen, …".
- **DA-029, classic layout:** deleted after a build-graph check. I scanned
  every type declared in the candidate files against every other file in
  the iOS, widget, share, Shared and test targets, with comments stripped,
  and repeated the scan after each deletion until nothing new turned up:
  - Only `ControlView` referenced `TrackpadView`, `StreamDeckGridView`,
    `ControlToolbar` and `DeckHandLoadingStateView`. Nothing referenced
    `QuickActionsBar` or the `QuickActions/` views.
  - The second pass found `CaptureCapsule` and `RemoteLinkBadge`, which
    only the deleted toolbar used.
  - `TextFieldAction` is live (the context strip uses it), so it moved to
    `Shell/TextFieldAction.swift`. Its classic-only chip view was deleted.
  - In `TrackpadView.swift` I kept `TrackpadInputLayer`,
    `PictureGestureHandlers`, `TrackpadSensitivity` and `GestureHaptic`,
    which are live. I deleted only the `TrackpadView` struct and its
    classic-only gesture bar, indicator and buttons.
  - The menu item "Classic layout (debug)" is gone, and a stale
    `pixelhand.usesPixelHandShell = false` no longer matters.
  - The old Apps grid's `@AppStorage` keys are still read by
    `DeckStore.LegacyKey` and `DeckHandSettings.hiddenAppBundleIDs`, so
    migration and un-hiding still work.
  - No `ph.` ID the UI tests query was lost (checked against `f703c90`).
- **Tokens:** I added `PaletteTokens.Brand.statusOff`, `.spaceDot` (with
  ring and fill opacities), `.hairlineOnNavyOpacity` and
  `.plateLitOpacity`, plus `PaletteTokens.onAccent`. Their mirrors are
  `PixelHandTheme.Brand.statusOff`, `.spaceDot`, `.plateLit` and
  `.tileStroke` (now read from Core), plus `PixelHandTheme.onAccent` and
  `ControlHeight.rail`, `.railTab` and `.segment`. The new Core suite
  "Design fix tokens" tests them. `onAccent` is not in `PaletteTokens.all`,
  which stays at 19.
- **Reduce Motion and one motion table:** `DeckHandMotion` is gone. The
  numbers are in Core (`MotionToken`: quick, standard, panelFade 180 ms,
  spring, hero, ambient), and each turns into the 160 ms fade under
  Reduce Motion, except ambient, which stops. Tests cover this.
  - `Shared/PixelHandMotion.swift` (renamed from `DeckHandMotion.swift`)
    is the only SwiftUI table. It adds `panelFade`, `ambient`,
    `resolved(_:reduceMotion:)`, `forSystem(_:)` (for models and
    `withAnimation` sites with no environment) and `.phAnimation(_:value:)`.
  - Mapping of the old table: `tap` → `quick`, `spring` → `spring`,
    `reveal` → `hero`.
  - `02-Design-System.md` §5 is updated.
- **Hit areas:** at least 44 pt without changing what's drawn: see
  DA-046.
- **AX3:** labels wrap to two lines at the accessibility sizes
  (`phLineLimit`, rule in Core `AdaptiveLineLimit`), and the Send tray
  label drops its hint (`TransferCopy.trayLabel`).

## Per-ID results

| ID | P | Status | Note | Files |
|---|---|---|---|---|
| DA-003 | P3 | Fixed | The "off" status pixel and the desktop dots on navy read the new `statusOff` and `spaceDot` tokens. Values are unchanged (≤ 1/255). | `DesignSystem/StatusStrip.swift`, `Core/.../PaletteTokens.swift`, `Shared/PixelHandTheme.swift` |
| DA-004 | P3 | Fixed | 10 hairlines on navy now read `Brand.tileStroke` (white 9 %), and the lit toolbar plate reads `Brand.plateLit` (18 %). Left alone: the annotation swatch ring, which sits on photos rather than navy, and the paywall's 2 pt radio ring, which is a control state, not a hairline. | `PixelSurface`, `MacPill`, `StatusStrip`, `PHGlass`, `MirrorPixelChrome`, `MirrorPane`, `MirrorDisplayPickerSheet`, `ArrowJoystick`, `PointerSurface` |
| DA-005 | P3 | Fixed | `PixelHandTheme.onAccent` at 14 sites: every selected segment, Ask's step number and Plan button, the key inspector's modifiers, `PHButton` primary and the Mac's `MacPanelTabs` and primary button. A test checks white on accent at ≥ 3:1 for bold text: 6.0:1 in light and 4.45:1 in dark. | `TypePanel`, `TransferSheet`, `NowDeckTabs`, `RightColumnChrome`, `AskSheet`, `KeyInspectorSheet`, `PHButton`, `DeckHandMac/UI/MacPixelViews.swift` |
| DA-006 | P2 | Partly | All the listed iOS and Mac sites now use `ink`, `ink2`, `fill` and `hairline`, including the 16 in the shortcuts sheet. The share extension (`ShareViewController.swift`) keeps the system colours because that target doesn't compile `PixelHandTheme`. | `AppShortcutsSheet`, `Settings/*`, `RemoteLinkStatus`, `DeckHandMac/WebText/WebTextViews.swift`, `DeckHandAppDelegate.swift` |
| DA-009 | P2 | Fixed | The mirror's fallback pointer is the pixel `pointer` glyph. The joystick readout uses `.caption` and now has `minHeight`. The shortcuts sheet uses `.title3` and `.caption2`. | `MirrorOverlay`, `ArrowJoystick`, `AppShortcutsSheet` |
| DA-010 | P3 | Partly | The new shared components (`PHKbd`, the segment style and the suggestions card) carry their type in one place. The migration of the other ~260 `.font(...)` calls stays sheet by sheet, as the audit suggests. | — |
| DA-012 | P2 | Fixed | 29 off-scale insets and spacings now use `Space` tokens (3/5 → xs, 7/10 → sm, 13/14 → md, 18 → lg, 40 → xxl). The capture toast's 132 is an offset, not spacing, so I left it. | `ContextChip`, `StatusStrip`, `Feedback`, `PaywallView`, `PeerPickerView`, `CloudRecognitionRow`, `SettingsSubscriptionSection`, `PaletteResultsList`, `AskSheet`, `TransferSheet`, `ContextStrip`, `MacPixelViews` |
| DA-013 | P2 | Fixed | 27 radii are on the scale now: 22 → card; 9 and 10 → kbd; 11 and 12 → chip; 7 → kbd; 5 → badge. | `DeckSuggestionsPanel`, `ActionSuggestionsPanel`, `ActionLibrarySheet`, `KeyInspectorSheet`, `WindowPickerView`, `PixelGlyphEditor`, `DeckKey`, `AnnotationView`, `ArrowJoystick`, `RequiresPro`, `AppShortcutsSheet` |
| DA-014 | P3 | Fixed | Focus rings are derived from the control: `segment / 2`, `railTab / 2`, `rail / 2` and `hit / 2`. The literals already matched height ÷ 2, so nothing moves on screen. Left for perf: `MirrorThumbnailView`'s 12. | `TypePanel`, `NowDeckTabs`, `TransferSheet`, `RightColumnChrome`, `SurfaceTabBar`, `LayoutPresetPicker`, `DeckSuggestionsPanel` |
| DA-015 | P3 | Fixed | `ControlHeight.rail` is `CanvasPlan.railCircle` (62). The rail's four literals and DeckSurface's three 44 × 44 frames now read tokens. | `Shared/PixelHandTheme.swift`, `Shell/SurfaceTabBar.swift`, `Surfaces/DeckSurface.swift` |
| DA-016 | P2 | Fixed | There is one motion table, with the numbers in Core (see Decisions). | `Shared/PixelHandMotion.swift`, `Core/.../MotionTokens.swift`, `ContentRootView.swift:395`, `MirrorThumbnailView.swift:446` |
| DA-017 | P2 | Partly | 37 literal animations outside the hot files now use tokens and honour Reduce Motion. The model's five `withAnimation` calls use `forSystem`. 56 are left in the files perf owns (TypePanel 5, ContentRootView 15, mirror 14, PointerSurface 1, PixelHandShell 1), for after perf merges. Use `.phAnimation` / `forSystem` and `MotionTokens.token(forDuration:)`. | `TransferSheet`, `PeerPickerView`, `PairingCodeEntryView`, `MyMacsSheet`, `MacCard`, `MacsSidebar`, `ControlSessionModel(+Mirror)`, `AppShortcutsSheet`, `ScreenshotPreviewView` |
| DA-018 | P2 | Partly | Pixel glyphs now replace the symbols for: close on both suggestion panels, add in the action library, run on the step Test button, send on Ask's Plan button, the mirror's fallback pointer, and the four chevrons. The chevrons use a new `PHChevron`, which turns the layout set's `chevronLeft`. Still SF Symbols: undo, the ellipsis, step ✓ and ✗, the key's minus badge, and the Mac transfer and pairing symbols. The pixel set has no glyph for these, and drawing new glyphs is design work. | `DesignSystem/PHChevron.swift`, `MacPill`, `ContextStrip`, `MirrorDisplayPickerSheet`, `PeerPickerView`, `DeckSuggestionsPanel`, `ActionSuggestionsPanel`, `ActionLibrarySheet`, `AskSheet`, `ActionStepsEditor`, `MirrorOverlay` |
| DA-019 | P3 | Won't fix | As the audit recommends: system menus keep system symbols. | — |
| DA-020 | P2 | Fixed | The "SF Symbol" field is gone. The card already draws a pixel glyph chosen by `ShortcutLabel`, and the editor's preview now shows that same glyph. A binding keeps its stored `sfSymbol`, so the data is unchanged. | `AppShortcutsSheet.swift` |
| DA-021 | P3 | Fixed | The widget's unknown-glyph fallback draws `PixelGlyphs.deck` with the widget's dot renderer. | `DeckHandWidgets/WidgetPixels.swift` |
| DA-022 | P2 | Partly | `PHSegment.swift` holds the shared look: `phSegmentTrack`, `phSegmentLabel` and `phSegmentFocus` (36 pt track, 32 pt segments, 44 pt target, onAccent, a ring at height ÷ 2). Now/Pages, the column switch and Send/Inbox use it. The Type panel's two switches match it value for value, but they move to the shared modifiers only after perf merges. The Mac's `MacPanelTabs` twin isn't done yet. | `DesignSystem/PHSegment.swift`, `NowDeckTabs`, `RightColumnChrome`, `TransferSheet` |
| DA-023 | P2 | Fixed | The shortcuts sheet and the startup-failure view use `PHEmptyState`. `DeckHandEmptyState` is deleted. | `AppShortcutsSheet.swift`, `DeckHandApp.swift` |
| DA-024 | P3 | Fixed | `DeckHandLoadingStateView` was classic-only and is deleted with that layout. `DotWave` is now the only loader. | — |
| DA-025 | P3 | Partly | The timings are unified: the Send field note, the capture preview toast and the Screen notice all fade with `panelFade`. Moving all five onto `PHToast` waits for perf, because two of them (the Type panel's paste toast and the mirror notice view) are in perf's files. | `TransferSheet`, `ScreenshotPreviewView`, `ControlSessionModel+Mirror` |
| DA-026 | P3 | Fixed | `PHKbd` has on-scale insets (sm × xs). Ask's chord and "menu" chips and the palette row use it. | `DesignSystem/PHKbd.swift`, `AskSheet`, `PaletteResultsList` |
| DA-027 | P2 | Fixed | The two suggestion panels share `phSuggestionsCard(tinted:)` (md insets, card radius) and `PHCardCloseButton`. Each keeps its own header and rows. | `DesignSystem/PHSuggestionsCard.swift`, both panels |
| DA-028 | P3 | Fixed | `GlyphTile.Size.row` (30, for bullets and Settings) and `.listRow` (36, for the action library). The Settings row icon and the library tile read them. | `GlyphTile`, `SettingsBuildingBlocks`, `ActionLibrarySheet` |
| DA-029 | P2 | Fixed | Deleted: about 2,300 lines (13 files, plus most of `TrackpadView.swift`), after a build-graph check (see Decisions). | `ControlView`, `TrackpadView`, `ShellHeader`, `PixelHandShell`, and the deleted files |
| DA-030 | P3 | Fixed | `Shell/AskPlaceholderSheet.swift` is deleted (it had no references). | — |
| DA-031 | P2 | Fixed | See Decisions. | `SubscriptionCopy`, `Intents/*`, `Settings/*`, `Mirror/*`, `FocusLoupeView`, `WindowPickerView`, `MirrorWindow`, `CaptureSheetChrome`, `LockPolicy`, `MirrorAudioService` |
| DA-032 | P2 | Fixed | See Decisions. | `MirrorOverlay`, `MirrorDisplayPickerSheet`, `SettingsMirrorSection` |
| DA-033 | P2 | Fixed | See Decisions. | `ActionLibrary`, `DeckPresentation`, `DeckEditing`, `AskPlan`, `AskPlanDraft`, `MacShortcutRun`, `DeckSurface`, `KeyInspectorSheet` |
| DA-034 | P2 | Fixed | "Forget". | `Macs/MyMacsSheet.swift` |
| DA-035 | P2 | Fixed | "Deck and Actions". | `SubscriptionCopy`, `SettingsSubscriptionSection` |
| DA-036 | P3 | Fixed | "Swipe up or down for clicks…". The joystick, which is adjustable, says "Use the rotor to choose what a step moves by." | `PointerSurface`, `MirrorPicturePointer`, `ArrowJoystick` |
| DA-037 | P3 | Fixed | "Read text". | `Mirror/MirrorPane.swift` |
| DA-038 | P3 | Fixed | The entity is now "Play or Pause". | `Intents/Shared/PixelHandEntities.swift` |
| DA-039 | P3 | Fixed | The title is now "Display". | `MirrorDisplayPickerSheet` |
| DA-040 | P3 | Fixed | The key field reads "Key", with the inspector's wording as a footer. "Show stream stats" moved to Settings › Diagnostics. | `AppShortcutsSheet`, `SettingsMirrorSection`, `SettingsDiagnosticsSection` |
| DA-041 | P2 | Fixed | `phLineLimit(1)` (two lines at AX1–AX5) at all 12 listed sites. | `DesignSystem/AdaptiveLineLimit.swift`, `InboxPanel`, `PaletteResultsList`, both suggestion panels, `MirrorDisplayPickerSheet`, `WindowPickerView`, `FocusLoupeView` |
| DA-042 | P2 | Fixed | At the accessibility sizes the label is "To send" (`TransferCopy.trayLabel`, tested). | `TransferSheet`, `Core/.../TransferCopy.swift` |
| DA-044 | P3 | Partly | Added 18 IDs: the Deck's page menu (`ph.deck.page.*`, including `renameConfirm` and `deleteConfirm`), the key menu (`ph.deck.key.*`) and the Pointer menu (`ph.trackpad.menu.*`). I left alone the alert and dialog buttons the UI tests find by label ("Run", "Cancel", "OK", "Pin", "Unpin", "Clear", "Close capture", "Undo"), the Type panel's alerts, which are in a perf file, and capture's "Close capture". These need their test edits in the same change, best done with a walk. | `Surfaces/DeckSurface.swift`, `Surfaces/PointerSurface.swift` |
| DA-045 | P3 | Fixed | `PixelHandUITests/IDRegistry.swift`: one area per surface, the drifted areas marked "kept", and `isRegistered(_:)`. | `PixelHandUITests/IDRegistry.swift` |
| DA-046 | P2 | Fixed | Everything is 44 pt or more without changing what's drawn (rule in Core `HitTargetPlan`, tested): Ask's Plan button (a 36 circle in a 44 target), the step Test button (32 in 44), Ask's move and remove buttons (44 frames, same glyph size), and the suggestion chips (the tap area grows up to half the gap). All five 32 pt segment switches now have 44 targets. The page dots are a 44 pt-tall row that still takes 28 pt of layout. A tap anywhere along the row, gaps included, picks that dot's slot, and a finger can scrub across. | `DesignSystem/HitTarget.swift`, `AskSheet`, `ActionStepsEditor`, `DeckSurface`, `TypePanel`, `TransferSheet`, `NowDeckTabs`, `RightColumnChrome` |
| DA-047 | P2 | Fixed | iPad keyboard commands, which show in the ⌘ overlay: ⌃⌘1–3 for Pointer, Screen and Deck, ⌘, for Settings, ⇧⌘S for Send, ⌥⌘C for capture, and ⌘T to show or hide the keyboard. Send and capture appear only when the plan allows them. The table is in Core (`ShellKeyCommand`), with tests against the app's shortcuts (⌘1–9, ⌘`, ⌘K, ⌘Z, ⇧⌘Z) and iPadOS's (⇧⌘3/4, ⌘H, ⌘Space, ⌘Tab, ⌘Q). | `Core/.../ShellKeyCommands.swift`, `Shell/ShellKeyCommandsView.swift`, `PixelHandShell.swift` (one `.background`) |

## Linux results

- `swift test --package-path DeckHand/Core` (Swift 6.2, Ubuntu 24.04):
  **1818 tests in 336 suites passed.** That is the 1801 from before plus
  17 new tests in five new suites: "Design fix tokens", "Hit targets
  (DA-046)", "Adaptive line limit (DA-041)", "Send tray label (DA-042)"
  and "Shell key commands (DA-047)". Two existing expectations changed
  with the copy: `StoreFreeMacTests` (the Screen headline) and
  `DeckUITests` (the Mac shortcut copy).
- `DeckHand/Scripts/linux-typecheck/run.sh` (the default list): build
  complete.
- `swiftc -parse` passes on every added or modified Swift file.

## Re-check on the iPad Pro 11" simulator

Do each step in portrait, in landscape, and in a Stage Manager window
dragged down to iPhone width. Use light and dark, and repeat the steps
marked AX at AX3.

1. **Copy.**
   - Settings shows a "Screen" section (no "Live mirror"), and "Show
     stream stats" is under Diagnostics.
   - The Screen's display menu says "Follow pointer", and the picker's
     title is "Display".
   - On a free plan, tapping the Screen tab's lock shows "Screen is part of
     Pixel Hand Pro". The paywall lists "Deck and Actions" and "Screen".
   - The Deck's page menu offers "Mac shortcuts page", and its empty page
     says "…runs a Mac shortcut from the Shortcuts app."
   - In My Macs, a remembered Mac's menu says "Forget".
2. **Classic layout is gone.** The More menu has no "Classic layout
   (debug)". In a debug build where `pixelhand.usesPixelHandShell` was set
   to `false`, the shell still opens.
3. **Hit areas.**
   - Tap just above or below a Deck page dot and it changes page; sliding
     a finger along the dots scrubs through the pages.
   - In Ask, the Plan button reacts at the circle's edge, and so do the
     edit mode's ▲ ▼ − buttons.
   - The step Test button (Action editor) now shows the pixel "run" glyph.
   - Tapping the 4 pt band just above or below a Live/Compose, Now/Pages,
     Send/Inbox or column segment selects it.
4. **AX3 (AX).** Inbox rows, palette rows, both suggestion panels, the
   display picker and the window picker wrap to two lines instead of "…".
   Send's tray label reads "To send".
5. **Motion.** With Reduce Motion on, open and close Send, change Inbox
   tabs, connect to a Mac and open My Macs: everything cross-fades in
   160 ms, with no springs or slides. With it off, the timings are what
   they were, within a few ms (panels fade over 180 ms).
6. **Glyphs and tokens.**
   - Both suggestion panels show a pixel ✕, the action library a pixel +,
     and Ask's Plan button the pixel send arrow.
   - The Mac pill, the strip's app chip and the picker rows show pixel
     chevrons.
   - The selected segment text is still white.
   - Navy hairlines are a little more even: the mirror chrome's pill is
     slightly fainter.
7. **Keyboard (hardware keyboard).**
   - Hold ⌘: the overlay lists Pointer, Screen, Deck, Settings, Send,
     Capture and Show keyboard. On the free plan, Send and Capture are
     missing.
   - ⌃⌘1/2/3 switch surfaces; ⌘, opens Settings; ⌘T toggles the Type
     panel.
   - ⌘1–9, ⌘` and ⌘K still work.
8. **Shortcuts sheet.** Dock › an app › Shortcuts, for an app with no
   shortcuts: the navy `PHEmptyState` offers "Add" and "Import from app".
   "New shortcut" has no "SF Symbol" field, and its preview shows a pixel
   glyph.

**Mac:** in the menu bar panel, the selected tab's text and the primary
button's text are still white (`onAccent`). Web text rows use `ink2`. With
Reduce Motion on in macOS, nothing in the panel springs.

## PixelHandUITests changes

`PixelHandUITests.swift` is unchanged, and so is every existing
`ph.<area>.<name>` ID. I checked each ID the tests query against
`f703c90`, and none is lost. New:

- `PixelHandUITests/IDRegistry.swift` (DA-045). `swiftc -parse` passes.
- New IDs: `ph.deck.page.redo`, `.new`, `.forApp`, `.context`,
  `.macShortcuts`, `.rename`, `.followFrontApp`, `.delete`,
  `.renameConfirm`, `.deleteConfirm`; `ph.deck.key.edit`, `.confirm`,
  `.pinFirstRow`, `.duplicate`, `.remove`; `ph.trackpad.menu.doubleClick`,
  `.findPointer`, `.oneFingerScroll`; `ph.apps.shortcuts.empty`,
  `ph.apps.shortcuts.restore`.

## Compile risks, most likely first

1. **`PHEmptyState`'s optional closure in a ternary.** In
   `AppShortcutsSheet.swift`, the call
   `secondaryAction: isImporting ? nil : { importFromApp() }` relies on the
   parameter's type `(() -> Void)?`. If it doesn't infer, write
   `as (() -> Void)?`.
2. **`PixelHandMotion.forSystem` and isolation.** It is `@MainActor` and
   reads `UIAccessibility.isReduceMotionEnabled` (iOS) or
   `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` (macOS;
   `AppKit` is imported conditionally). Every caller is a View method, a
   `@MainActor` model or a `Task { @MainActor in }`.
3. **`static let quick = PixelHandMotion.animation(.quick)`.** These
   static stored properties call a static function of the same enum. That
   is legal; if the compiler complains about initialisation order, make
   them `static var { … }`.
4. **`let` inside `@ViewBuilder`.** `DeckSurface.pageDots` declares
   `dotWidth` and `dotGap` inside an `if`, and `WidgetGlyphView` declares
   `bitmap` inside a `case`. Both are allowed in result builders since
   Swift 5.4.
5. **Section with header and footer.** The shortcut editor's Keys section
   is now `Section { … } header: { … } footer: { … }`.
6. **New components.** `PHSegment`, `PHChevron`, `PHKbd`,
   `PHSuggestionsCard`, `HitTarget`, `AdaptiveLineLimit` and
   `ShellKeyCommandsView` are plain SwiftUI, with no availability beyond
   iOS 17. `KeyEquivalent(Character(","))` and the `EventModifiers`
   mapping are standard.
7. **Renames.** `Shared/DeckHandMotion.swift` became
   `Shared/PixelHandMotion.swift`, and `QuickActions/TextFieldAction.swift`
   became `Shell/TextFieldAction.swift`. Regenerate the project (XcodeGen
   reads folders, so no project edit is needed).
8. **Removed `onClassicLayout`.** I removed it from `PixelHandShell` and
   `ShellHeader`. The only call sites were in `ControlView` and the shell,
   and both are updated.

## Out-of-lane edits

All the edits in files the `perf` lane is likely to touch are small: a
token swap, a copy string, an ID, or one modifier. No hot-path logic
changed.

- `Keyboard/TypePanel.swift`: `onAccent` at 4 sites, the focus radius at
  3, and one `phHitTarget`.
- `Surfaces/PointerSurface.swift`: one hint string, one hairline token and
  three menu IDs.
- `ContentRootView.swift:395`: `DeckHandMotion.reveal` became
  `PixelHandMotion` tokens, which was required by the table merge.
- `MirrorThumbnailView.swift`: two accessibility labels and one
  `withAnimation`, also required by the merge.
- `Mirror/MirrorOverlay.swift`, `MirrorPane.swift`,
  `MirrorPicturePointer.swift` and `MirrorPixelChrome.swift`: copy strings,
  hairline and plate tokens, and the pixel fallback pointer.
- `Keyboard/FocusLoupeView.swift`: copy strings and `phLineLimit`.
- `Keyboard/ArrowJoystick.swift`: the hint, the readout font, radius,
  hairline and `minHeight`.
- `Shell/PixelHandShell.swift`: removed the `onClassicLayout` parameter and
  added one `.background { ShellKeyCommandsView(…) }`.
- `Control/ControlSessionModel.swift` and `+Mirror.swift`: `withAnimation`
  literals became `PixelHandMotion.forSystem(…)`.
- `TrackpadView.swift`: deleted the classic `TrackpadView` struct and its
  classic-only helpers. `TrackpadInputLayer` is untouched.
- `Shell/MacsSidebar.swift`: two `.phAnimation` calls.

For whoever merges after perf, the work left in perf's files is: 56
literal animations (DA-017), moving the Type panel's switches onto
`PHSegment` (DA-022), moving its paste toast and the mirror notice onto
`PHToast` (DA-025), and `MirrorThumbnailView`'s focus radius (DA-014).

In Core:
- additive: `MotionToken` and `MotionTokens`, `HitTargetPlan`,
  `AdaptiveLineLimit`, `ShellKeyCommand` and `ShellChord`, the new
  `PaletteTokens.Brand` members, `PaletteTokens.onAccent`,
  `SubscriptionCopy.freePlanDetail` and `TransferCopy.trayLabel`;
- copy changes in `SubscriptionCopy`, `ActionLibrary`, `DeckPresentation`,
  `DeckEditing`, `AskPlan`, `AskPlanDraft`, `MacShortcutRun`,
  `MirrorWindow`, `CaptureSheetChrome` and `LockPolicy`.

The protocol is unchanged.

Lane: READY TO MERGE
