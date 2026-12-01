# Lane design-audit: the code side of the visual guide pass

Branch `claude/pixelhand-lane-design-audit`, from `claude/pixelhand-integration`
(`1372435`, build 35 queued). Protocol unchanged (19). Brief:
`BRIEF-lane-design-audit.md`, which points at the "cloud `design-audit`
lane" section of `BRIEF-visual-guide.md`. No UI test numbers (no walks).

## Summary

- **What I scanned:** every Swift file the three app targets, the widget
  and the share extension compile, about 630 files. I followed type
  references from the `@main` roots to sort them into three groups. **Live**
  files are reachable from the shell. **Classic only** files are reachable
  only through the debug-only classic layout: `StreamDeckGridView`,
  `QuickActionsBar` and the 8 files in `QuickActions/`. **Dead** files are
  unreferenced: `Shell/AskPlaceholderSheet.swift`. Findings are about live
  code unless marked otherwise.
- **Scan results (live code):** 31 hard-coded colours, 98 raw
  `Color.white`/`.black`, 81 system hierarchy colours, 49 fixed font sizes,
  136 literal animations, 125 SF Symbols, 125 spacing values off the scale,
  and 68 radii off the scale. Roughly half of the font and system-colour hits
  are in the classic layout (DA-029).
- **IDs:** 256 identifier calls, every literal one `ph.`-prefixed, and every
  ID the UI tests query exists in source (literal or built). The visible
  controls that lacked an ID (capture dock, key inspector, Ask's step editor,
  Settings pickers, the paywall links, the Inbox and dock menus, and a few
  Mac controls) now have one: **58 new IDs**.
- **Fixed in this lane (mechanical, no logic):**
  - 49 lines of on-scale literals now read `PixelHandTheme.Space`/`Radius`.
  - Three hard-coded navy colours are now tokens.
  - The Mac's cursor locator reads the brand tokens.
  - ⌘K reads `HeaderAskButton.key` everywhere.
  - The 58 IDs above.
- **Proposed:** everything else, as `DA-…` below, for fix lanes.

## Findings

P1 blocks use, P2 is confusing or inconsistent, P3 is polish. Paths are
relative to `DeckHand/`. Line numbers are on this branch.

### Tokens: colour

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-001 | P2 | Fixed | `Color(red: 0.81, green: 0.88, blue: 1)` (#CFE0FF, "ink on navy") was written out in 7 places with no token. It is now `PaletteTokens.Brand.mist` / `PixelHandTheme.Brand.mist`, and a test pins the value and ≥ 4.5:1 on every navy surface. | `DesignSystem/GlyphTile.swift:41`, `MacPill.swift:97`, `DeckKey.swift:55`, `Settings/SettingsBuildingBlocks.swift:227`, `Store/PaywallView.swift:184`, `Onboarding/OnboardingScene.swift:474,482` |
| DA-002 | P2 | Fixed | The "needs you" amber on navy was hard-coded: `#FFB547` for the status pixel, and `#FFD699` for strip text and mirror chrome. These are now `Brand.amber` (equal to dark `warning`; tested) and `Brand.amberInk`. | `DesignSystem/StatusStrip.swift:25,109`, `Mirror/MirrorPixelChrome.swift:172` |
| DA-003 | P3 | Proposed | Two status-strip colours still have no token: the "off" status pixel `(0.29, 0.32, 0.44)`, and the pill stroke and fill on navy `(0.53, 0.63, 1)`. Reuse `Brand.stripDim` for "off" (it is the strip's dim state) and `Brand.sky` for the pill, or add tokens. | `DesignSystem/StatusStrip.swift:26,196,201` |
| DA-004 | P3 | Proposed | Hairlines and plates on navy are white at 0.05–0.35 opacity, with a different opacity at each site, although `Brand.tileStroke` (0.09) exists. Proposal: `tileStroke` for every hairline on navy, plus one `Brand.plateLit` (white 0.18) for lit toolbar plates. | `DesignSystem/PixelSurface.swift:36`, `MacPill.swift:102`, `StatusStrip.swift:92`, `PHGlass.swift:70`, `Mirror/MirrorPixelChrome.swift:86,164`, `Mirror/MirrorPane.swift:128`, `Mirror/MirrorDisplayPickerSheet.swift:176`, `Keyboard/ArrowJoystick.swift:322`, `AnnotationView.swift:185`, `Surfaces/PointerSurface.swift:290–324`, `Store/PaywallView.swift:84,382,414` |
| DA-005 | P3 | Proposed | Text on `accent` is `Color.white` at about 20 sites, such as the selected segment in every mode switch. Add `PixelHandTheme.onAccent` so Increase Contrast can tune it in one place. | `Keyboard/TypePanel.swift:492,1124,1161,1388,1447`, `Transfer/TransferSheet.swift:373,561`, `Deck/NowDeckTabs.swift:80`, `Shell/RightColumnChrome.swift:87`, `DeckHandMac/UI/MacPixelViews.swift:280,322`, `Surfaces/AskSheet.swift:276` |
| DA-006 | P2 | Proposed | Live UI still uses the system hierarchy colours (`Color.secondary`, `.primary.opacity(…)`) instead of `ink2`/`ink3`/`fill`. The worst case is the app shortcuts sheet, with 16 hits; that sheet is live, from the dock's menu and the Deck's "More…". | `AppShortcutsSheet.swift:286–596`, `DeckHandEmptyState.swift:29,33`, `Settings/CloudRecognitionRow.swift:24–37`, `Settings/SettingsDiagnosticsSection.swift:52,61,91`, `Settings/SettingsConnectionSection.swift:103,173,177`, `Settings/SettingsSubscriptionSection.swift:97,113`, `Network/RemoteLinkStatus.swift:40`, `DeckHandShare/ShareViewController.swift:194,205,209`, `DeckHandMac/WebText/WebTextViews.swift:106,111`, `DeckHandMac/DeckHandAppDelegate.swift:130` |
| DA-007 | P3 | Won't fix | Illustration colours in canvas art, such as the onboarding scenes' Mac window chrome, traffic lights and confetti (including a stock `.orange`), the mark's gradients, and the loupe's placeholder. They are art, not UI. The one note is the `.orange` confetti in `Onboarding/OnboardingScene.swift:196`, the only colour there outside the palette; swap it for `Brand.amber` if the owner minds. | `Onboarding/OnboardingScene.swift`, `DeckHandMark.swift`, `Keyboard/FocusLoupeView.swift:349,355` |
| DA-008 | P3 | Fixed | The Mac's cursor locator wrote out cobalt and glow as hex. It now reads `PaletteTokens.Brand.cobalt`/`.glow`. | `DeckHandMac/CursorLocator.swift:136–143` |

### Tokens: type

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-009 | P2 | Proposed | Fixed point sizes in live UI that don't scale with Dynamic Type: the mirror's cursor label (13 pt), the joystick's step readout (12 pt), and the app shortcuts sheet (20 pt and 11 pt). Use a `TextRole`, or `.system(…, relativeTo:)`. The Type panel's legends (`16 * scale`) are scaled with the cell by design (07 §4, OT-11); leave them. | `Mirror/MirrorOverlay.swift:120`, `Keyboard/ArrowJoystick.swift:311`, `AppShortcutsSheet.swift:202,302` |
| DA-010 | P3 | Proposed | About 260 views call `.font(.caption)`, `.font(.headline)` and similar directly instead of `phText(_:)`. The roles map to the same system styles, so nothing looks wrong today, but tracking and later role changes skip these views. Migrate a sheet at a time when a fix lane touches it. The densest are `Surfaces/AskSheet.swift`, `Store/PaywallView.swift`, `Transfer/TransferSheet.swift` and `PeerPickerView.swift`. | many |

### Tokens: spacing, radius and size

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-011 | P3 | Fixed | 49 lines in 17 files used on-scale literals (`.padding(16)`, `spacing: 8`, `cornerRadius: 18`, …). They now name the token. Values are unchanged. | see "What I fixed" |
| DA-012 | P2 | Proposed | Spacing off the 4·8·12·16·24·32·48 scale in live UI, all values 07 §2 doesn't allow. 6 inside a chip is allowed, so not listed. Grouped by value: **3** (kbd chips and badges), **5/7** (strip and chip insets), **10**, **13**, **14**, **18**, **40** (empty-state margins) and **132** (capture toast offset). Suggested mapping: 3→4, 5→4, 7→8, 10→8 or 12, 13→12, 14→12 or 16, 18→16, 40→the class margin. | `DesignSystem/ContextChip.swift:45,46`, `StatusStrip.swift:152,157,191`, `Feedback.swift:62,174`, `DeckKey.swift:69,77`, `Store/PaywallView.swift:178,218,235,327,339`, `DeckHandEmptyState.swift:19,26,37`, `PeerPickerView.swift:397,558,600`, `Settings/CloudRecognitionRow.swift:21,29,30,39`, `Settings/SettingsSubscriptionSection.swift:37,109`, `Actions/PaletteResultsList.swift:105,106`, `Surfaces/AskSheet.swift:497,498,539,540`, `Transfer/TransferSheet.swift:1074,1075`, `Shell/ContextStrip.swift:412,413`, `ScreenshotPreviewView.swift:407`, `DeckHandMac/UI/MacPixelViews.swift:166,179,281,282` |
| DA-013 | P2 | Proposed | Radii off the 8·14·18·24·30·36 scale: **22** on both suggestion panels (should be card 24); **9/10/11** on library and inspector tiles, the loading plate and window thumbnails (should be kbd 8 or chip 14); **12** on the glyph editor's card; **7** on deck-key art and annotation swatches; **5** on the Pro badge. | `Deck/DeckSuggestionsPanel.swift:78`, `Actions/ActionSuggestionsPanel.swift:50,51`, `Deck/ActionLibrarySheet.swift:160,186,191`, `Deck/KeyInspectorSheet.swift:235,238,246,285,294`, `DeckHandLoadingStateView.swift:25`, `WindowPickerView.swift:154,181`, `Deck/PixelGlyphEditor.swift:42`, `DesignSystem/DeckKey.swift:52,160`, `AnnotationView.swift:180,184`, `Keyboard/ArrowJoystick.swift:319,321`, `Store/RequiresPro.swift:101,105` |
| DA-014 | P3 | Proposed | Focus-ring radii don't match the shapes they ring: `phosphorFocusable(cornerRadius:)` takes 15, 16, 20, 27 and 31 on 32–62 pt capsules. Derive each one from the control's height ÷ 2. | `Keyboard/TypePanel.swift:499,1131,1169`, `Deck/NowDeckTabs.swift:89`, `Transfer/TransferSheet.swift:380`, `Shell/RightColumnChrome.swift:96`, `Shell/LayoutPresetPicker.swift:56`, `Shell/SurfaceTabBar.swift:110,129,165`, `Deck/DeckSuggestionsPanel.swift:122` |
| DA-015 | P3 | Proposed | The iPhone rail's 62 pt glass circles (Ask, keyboard, the tab rail) are a literal in four places. 07 §4 names the size, but `ControlHeight` has no token for it. Add `ControlHeight.rail = 62`. Likewise, `.frame(width: 44, height: 44)` around buttons should read `ControlHeight.hit`, for example in `Surfaces/DeckSurface.swift:270,455,795`. | `Shell/SurfaceTabBar.swift:67,68,123,129` |

### Tokens: motion

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-016 | P2 | Proposed | There are two motion tables. `DeckHandMotion` (`Shared/DeckHandMotion.swift:12`) has a spring with bounce 0.12 and 2 uses. `PixelHandMotion` (same file, `:55`) has a spring with bounce 0.15 and 50 uses. Fold `DeckHandMotion` into `PixelHandMotion`: `tap`→`quick`, `spring`→`spring`, `reveal`→`hero`. `MacPanelMotion` can stay; it is the Mac's. | `Shared/DeckHandMotion.swift`, `ContentRootView.swift:395`, `MirrorThumbnailView.swift:446` |
| DA-017 | P2 | Proposed | About 70 animations use literal timings (0.12–0.3 s, `easeInOut`, `snappy`, `spring(response:dampingFraction:)`) instead of tokens. Many ignore Reduce Motion. Examples: `ContentRootView.swift:68,134,141,150,164,233–237,347,358,388,421`; `Control/ControlSessionModel.swift:339,362,388,395,410` (`withAnimation` inside a model, with no Reduce Motion check); `Transfer/TransferSheet.swift:120,261,266,794,798,1088`; `PeerPickerView.swift:226,624,625`; `Pairing/PairingCodeEntryView.swift:225,238,242`; `Macs/MyMacsSheet.swift:86`, `MacCard.swift:56`, `Shell/MacsSidebar.swift:78,150`; `Keyboard/TypePanel.swift:353,473,477,1078,1797`; `MirrorThumbnailView.swift:247,355–365,482`. Suggested map: ≤ 0.16 s → `quick`; 0.18–0.25 s fades → `standard`, or the owner's 150–200 ms panel fade (`PanelFade`); springs → `spring`; each through `PixelHandMotion.reduced(_:reduceMotion:)`. The `perf` lane owns the hot files (TypePanel, ContentRootView, the mirror), so this waits for a fix lane after both merge. | as listed |

### Glyphs

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-018 | P2 | Proposed | Custom chrome uses SF Symbols where the pixel set already has the glyph. **Close** (`xmark`): both suggestion panels. **Add** (`plus.circle.fill`): the action library. **Run/Test** (`play.fill`): the step tester. **Send** (`arrow.up`): Ask's plan button. **Pointer** (`cursorarrow`): the mirror's cursor label. **Undo** (`arrow.uturn.backward`) and the page or Mac menu's `ellipsis`: the deck. Then chevrons (`chevron.down` on the Mac pill, `chevron.up` on the strip, `chevron.right` in pickers), `checkmark`/`xmark` step results, and `minus` on the deck key's remove badge. Use `PHGlyph` with `PixelGlyphs.close`/`.add`/`.run`/`.send`/`.pointer`, or a layout glyph (`chevronLeft` rotated, as the Type panel does). Mac: the transfer section and pairing menu use `arrow.up.arrow.down.circle`, `iphone.and.arrow.forward`, `xmark.circle.fill`, `ellipsis.circle` and `chevron.right`. | `Deck/DeckSuggestionsPanel.swift:113`, `Actions/ActionSuggestionsPanel.swift:72`, `Deck/ActionLibrarySheet.swift:75`, `Actions/ActionStepsEditor.swift:88`, `Surfaces/AskSheet.swift:274,505,509,513,552,556`, `Mirror/MirrorOverlay.swift:119`, `Surfaces/DeckSurface.swift:372,451,791`, `DesignSystem/MacPill.swift:61`, `DesignSystem/DeckKey.swift:91`, `Shell/ContextStrip.swift:407`, `Mirror/MirrorDisplayPickerSheet.swift:82,211`, `PeerPickerView.swift:593`, `Pairing/PairingCodeEntryView.swift:279`, `Transfer/TransferSheet.swift:1180,1185`, `DeckHandMac/Transfer/MacTransferSection.swift:71,86,162,288`, `DeckHandMac/Pairing/PairingMenuSection.swift:248`, `DeckHandMac/WebText/WebTextViews.swift:32` |
| DA-019 | P3 | Won't fix (recommend) | System `Menu` and `contextMenu` rows use SF Symbols: the header's More menu, the deck's page and key menus, the Inbox row, My Macs, and the capture capsule. Rows in system menus are system UI, and a pixel glyph would need a rendered `Image` for each row. I'd keep them unless the owner asks. | `Shell/ShellHeader.swift:308–383`, `Surfaces/DeckSurface.swift:375–628,779`, `Transfer/InboxPanel.swift:133–142`, `Macs/MyMacsSheet.swift:75,159,166`, `Control/CaptureCapsule.swift:25–41`, `Mirror/MirrorOverlay.swift:151–187` |
| DA-020 | P2 | Proposed | The app shortcuts sheet's "New shortcut" editor asks people to type an SF Symbol name (`TextField("SF Symbol")`). The 01 UX audit flagged this too. The key inspector already has the pixel glyph picker and editor, so reuse it. | `AppShortcutsSheet.swift:568` |
| DA-021 | P3 | Proposed | The widget's fallback icon is the SF Symbol `square.grid.3x3` at a fixed size. Draw `PixelGlyphs.deck` with the widget's pixel renderer. | `DeckHandWidgets/WidgetPixels.swift:100` |

### Near-duplicate components

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-022 | P2 | Proposed | Six hand-built segmented switches share one look: a `fill` capsule, a selected `accent` segment with white text, and 32 pt segments. They are `ModeSwitch` and `CompactModeSwitch` (Type panel), `DeckTabSwitch` (Now/Pages), `SendInboxSwitch`, `RightColumnSwitch`, and `MacPanelTabs` (Mac). Their insets, radii and focus rings differ slightly (DA-014). Make one `PHSegmentedSwitch` in `DesignSystem/`, with a Mac twin. 07 §8 already says the Send switch "is the Type panel's mode switch". | `Keyboard/TypePanel.swift:1107,1148`, `Deck/NowDeckTabs.swift:48`, `Transfer/TransferSheet.swift:352`, `Shell/RightColumnChrome.swift:27`, `DeckHandMac/UI/MacPixelViews.swift:249` |
| DA-023 | P2 | Proposed | There are two empty states. `DeckHandEmptyState` is the pre-round-2 version (system secondary colours, off-scale spacing); `PHEmptyState` is the design-system one. The live app shortcuts sheet still uses the old one. Move it to `PHEmptyState` and delete `DeckHandEmptyState`. | `DeckHandEmptyState.swift`, `AppShortcutsSheet.swift:355` |
| DA-024 | P3 | Proposed | Loading: `DeckHandLoadingStateView` (radius 10, padding 10) wraps `DotWave`, while other screens place `DotWave` directly. Keep one wrapper on tokens. | `DeckHandLoadingStateView.swift`, `ControlView.swift:161` |
| DA-025 | P3 | Proposed | There are five toast or notice implementations: `PHToast`, the Type panel's `pasteToast`, the capture preview's toast, the Send field's `fieldNote`, and the session's `mirrorNotice`. Each has its own timing (DA-017). Route them through `PHToast`. | `DesignSystem/Feedback.swift:140`, `Keyboard/TypePanel.swift:473`, `ScreenshotPreviewView.swift:415`, `Transfer/TransferSheet.swift:794`, `Control/ControlSessionModel+Mirror.swift:317` |
| DA-026 | P3 | Proposed | Keycap chips are rebuilt in three places, each with 6 × 3 padding on `fill`: Ask's `kbdLabel`, Ask's step chord, and the palette row. Make a `PHKbd` with on-scale insets. | `Surfaces/AskSheet.swift:497,539`, `Actions/PaletteResultsList.swift:105` |
| DA-027 | P2 | Proposed | `DeckSuggestionsPanel` and `ActionSuggestionsPanel` are near-identical: a card with radius 22, an `xmark` close, and title-over-subtitle rows with 1 pt spacing. Make one suggestions card. | `Deck/DeckSuggestionsPanel.swift`, `Actions/ActionSuggestionsPanel.swift` |
| DA-028 | P3 | Proposed | Glyph tiles come in three sizes and styles: `GlyphTile` (30, mist, navy), the action library's row tile (36, radius 10, `accentTint`), and the Settings row tile. 07 §7 says Settings tiles are 30. Pick one per context and put the sizes in `GlyphTile`. | `DesignSystem/GlyphTile.swift`, `Deck/ActionLibrarySheet.swift:159–160`, `Settings/SettingsBuildingBlocks.swift` |
| DA-029 | P2 | Proposed | The classic layout is a whole parallel UI kept behind a debug-only menu item (`ShellHeader.swift:352`, `#if DEBUG`). It is `ControlView.classicLayout`, `TrackpadView` (the `TrackpadView` struct, lines 13–205), `StreamDeckGridView`, `QuickActionsBar` and 8 files in `QuickActions/`. It holds most of the remaining fixed fonts, system colours and off-scale spacing. In a Release build, a stale `pixelhand.usesPixelHandShell = false` from an older debug build still opens it, with no way out except its own toolbar. Delete it, or force the shell in Release. | `ControlView.swift:32,103–220`, `TrackpadView.swift:13–205`, `StreamDeckGridView.swift`, `QuickActionsBar.swift`, `QuickActions/*.swift` |
| DA-030 | P3 | Proposed | `Shell/AskPlaceholderSheet.swift` is unreferenced (Ask has shipped). Delete it. | `Shell/AskPlaceholderSheet.swift` |

### Strings: tone, nouns, truncation

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-031 | P2 | Proposed | **Screen or mirror.** The tab, header and menu say "Screen" ("Show screen", "Hide screen"). The copy says "live mirror": the paywall, the Pro gate ("The live mirror is part of Pixel Hand Pro."), "Mirror one app window", "Close live mirror" and the Settings section text. Pick **Screen**, the noun the user sees on the tab, for every user-facing string, and keep "mirror" for code. | `Core/.../Store/SubscriptionCopy.swift`, `Settings/SettingsMirrorSection.swift`, `Mirror/*` (labels) |
| DA-032 | P2 | Proposed | **Pointer or cursor.** Most copy says "pointer" ("Find the pointer", "Pointer speed"), but the mirror says "cursor": "Follow cursor" in the mirror menu, "Follow the cursor between displays" in Settings, and "The cursor is on …". Use "pointer" everywhere; the Mac's own Accessibility settings say pointer too. | `Mirror/MirrorOverlay.swift:187`, `Settings/SettingsMirrorSection.swift:40`, `Mirror/MirrorDisplayPickerSheet.swift` |
| DA-033 | P2 | Proposed | **"Shortcuts" means two things.** The per-app sheet ("Shortcuts", "New shortcut", "Restore built-in shortcuts", the dock's "Shortcuts" item, "Shortcuts page", "Shortcuts for Xcode") lists keyboard shortcuts. The key inspector's "Shortcut name" and "Add a key that runs one of the Mac's Shortcuts" mean Apple's Shortcuts app. And the Deck calls all of these "keys". Proposal: "Keys for <App>" (or "Menu commands") for the sheet and the dock item, and "Shortcuts" only for Apple's app, capitalised. | `AppShortcutsSheet.swift:184–214,389`, `Shell/AppDock.swift:193`, `Shell/ContextStrip.swift:384`, `Surfaces/DeckSurface.swift:427`, `Deck/KeyInspectorSheet.swift:344` |
| DA-034 | P2 | Proposed | **Removing a Mac** has two verbs. Settings and the Mac panel say "Forget" ("Forget this Mac"); My Macs says "Remove from My Macs". Use "Forget" everywhere; the owner's glyph rule already lists "Forget" as the model button. | `Macs/MyMacsSheet.swift:166`, `Settings/SettingsPairingSection.swift:42,60` |
| DA-035 | P2 | Proposed | The Pro feature title for the Deck is still "Shortcut chips and decks", and the free-plan blurb says "Pro adds chips and decks". The 08 Deck rethink retired chips; the product now has "the Deck" with "keys", "Actions" and "Ask". Rewrite `SubscriptionCopy.title(.decks)` and the blurb to match. | `Core/.../Store/SubscriptionCopy.swift:33`, `Settings/SettingsSubscriptionSection.swift:121` |
| DA-036 | P3 | Proposed | Accessibility hints use "Actions" for the VoiceOver actions rotor ("Actions has clicks and Mac gestures", "Actions choose what a step moves by") while "Actions" is also the Deck's multi-step feature. VoiceOver isn't a target, but the word is now overloaded. Say "Swipe up or down for clicks and Mac gestures". | `Surfaces/PointerSurface.swift:147`, `Keyboard/ArrowJoystick.swift:365`, `Mirror/MirrorPicturePointer.swift:56` |
| DA-037 | P3 | Proposed | "Read text" (header, capture menu, capture dock) and "Read text on screen" (mirror toolbar menu) name the same action. Use "Read text". | `Mirror/MirrorPane.swift:75` |
| DA-038 | P3 | Proposed | The App Intents entities use title case and different words: "Find the Pointer", "Play/Pause", "Lock Screen". The app says "Find the pointer" and Ask says "Play or pause". Title case is the Shortcuts convention, so keep it, but use the same words: "Play or Pause". | `Intents/Shared/PixelHandEntities.swift:129–158` |
| DA-039 | P3 | Proposed | Titles are nouns everywhere ("Settings", "My Macs", "Pair") except "Show which display?", a question. Use "Display". | `Mirror/MirrorDisplayPickerSheet.swift:101` |
| DA-040 | P3 | Proposed | Two technical placeholders sit in customer UI: "SF Symbol" (DA-020) and "Key (e.g. p, space, f5, up)". The inspector's chord recorder (`ChordField`) does this better. "Show stream stats" is a developer toggle in customer Settings, under Screen; move it under Diagnostics. | `AppShortcutsSheet.swift:568,582`, `Settings/SettingsMirrorSection.swift:68` |
| DA-041 | P2 | Proposed | **AX3 truncation risk.** These labels are `lineLimit(1)` with no switch for the accessibility sizes: Inbox rows (`Transfer/InboxPanel.swift:71,198,203`), palette rows (`Actions/PaletteResultsList.swift:94,98`), action suggestions (`Actions/ActionSuggestionsPanel.swift:99,103`), deck suggestions (`Deck/DeckSuggestionsPanel.swift:104`), display picker rows (`Mirror/MirrorDisplayPickerSheet.swift:203`), window picker titles (`WindowPickerView.swift:159`) and loupe readouts (`Keyboard/FocusLoupeView.swift:249,265`). Allow 2 lines when `typeSize.isAccessibilitySize`, as `MacsSidebar` and `TransferSheet` do. | as listed |
| DA-042 | P2 | Proposed | **AX3: long one-line labels.** "To send · tap a Mac below, or drag an item onto it" is a section label above the device cards, and will wrap to three or four lines at AX3 on iPhone. Shorten it to "Send to" with the drag hint as a footnote, or hide the hint at the accessibility sizes. The rest of the visible copy is short; the long strings are hints, which aren't drawn. | `Transfer/TransferSheet.swift:600` |

### IDs, hit areas and keyboard

| ID | P | Status | Finding | Files |
|---|---|---|---|---|
| DA-043 | P2 | Fixed | 58 visible controls had no `ph.<area>.<name>` ID. They now do; the list is under "What I fixed". | see below |
| DA-044 | P3 | Proposed | Still without IDs: alert and confirmation buttons ("Cancel", "OK", "Run", "Delete page"…), the deck key's context menu, the page menu's items, the Pointer surface's menu, and the Type panel's alerts. I left these alone on purpose. Several UI tests find "Run", "Cancel", "OK", "Pin", "Unpin", "Clear", "Close capture" and "Undo" by label, and I didn't want a new identifier to change how those queries match. A fix lane should add IDs together with the matching test edits. | `Surfaces/DeckSurface.swift:156–178,589–628`, `Surfaces/PointerSurface.swift:329–331`, `Keyboard/TypePanel.swift:173,178,851,1506`, `Capture/CaptureChrome.swift:54` |
| DA-045 | P3 | Proposed | ID area names have drifted: `ph.mac.*` (Mac app) vs `ph.macs.*` (iOS My Macs) vs `ph.sidebar.mac`; `ph.action.*` vs `ph.actions.*`; `ph.apps.*` vs `ph.appSearch.*`; `ph.inspector.*` vs `ph.deck.keyInspector`. Don't rename (the tests depend on them). Write a short registry in `PixelHandUITests` so new IDs follow one area per surface. | — |
| DA-046 | P2 | Proposed | **Hit areas under 44 pt.** The deck's page dots are 20 × 28 (12 × 28 above 8 pages). The step "Test" button is 32 × 32. Ask's Plan button is 36 × 36, inside a 52 pt field; 07 §8 gives the same 36 pt circle in the Send field a 44 target. Ask's step move and remove buttons are bare symbols, about 22 pt. Ask's suggestion chips are 36 tall. The two 32 pt mode-switch segments are spec'd as 32 inside a 36 capsule; give them a 44 `contentShape`. | `Surfaces/DeckSurface.swift:822–826`, `Actions/ActionStepsEditor.swift:85–90`, `Surfaces/AskSheet.swift:273–278,505–515,760`, `Keyboard/TypePanel.swift:1114`, `Transfer/TransferSheet.swift:360` |
| DA-047 | P2 | Proposed | **iPad hardware keyboard and the ⌘ menu.** The only shortcuts are ⌘K (Ask), ⌘1–⌘9 and ⌘` (switch Mac), ⌘Z (deck editing), and Escape in two sheets. Holding ⌘ shows almost nothing. There is no shortcut to switch Pointer, Screen and Deck, open Settings (⌘,), open Send, capture, or show or hide the Type panel. Propose a `CommandMenu`, for example ⌃⌘1–3 for the surfaces (⌘1–9 is taken by Macs), ⌘, ⌘⇧S, ⌘⇧4 and ⌘T, with `Core` holding the table and a test against collisions. | `Macs/MacSwitchCommands.swift`, `Shell/*` |
| DA-048 | P3 | Fixed | ⌘K was a literal `"k"` in two places, while the rest of the app reads `HeaderAskButton.key`. Both now read it. | `Shell/SurfaceTabBar.swift:128`, `Shell/MacsSidebar.swift:317` |

## Feature inventory (for the reachability matrix)

I built this from code: the view tree from `PixelHandShell`, the IDs, the
menus, the gestures and the keyboard shortcuts. **Taps** count from the
connected home screen (iPad, Pro). **Taught** means the onboarding shows it
or a hint, empty state or tooltip explains it. Onboarding has five pages:
mark, trackpad, mirror, capture and pairing (`Onboarding/OnboardingScene.swift:24`).
**Hidden** means gesture-only with no visible affordance. **Orphaned** means
no entry point.

| Feature | Entry points (ID or gesture) | Taps | Taught | Flag |
|---|---|---|---|---|
| Pair a Mac | onboarding → `ph.connect.pair`; `ph.pairing.scanQR` / `ph.pairing.codeField`; Settings › pairing | 1–2 | Onboarding (pairing page) | — |
| Pointer: trackpad, clicks, scroll | `ph.tab.pointer`; `ph.trackpad`, `ph.trackpad.click` / `rightClick` | 0–1 | Onboarding (trackpad) + one-time "Got it" hint (`PointerSurface.swift:377`) | — |
| Mac gestures (Mission Control, App Exposé…) | multi-finger gestures on the pad; Deck keys; Controls | 0 | Hint only | **Hidden** (gestures) |
| One-finger scroll, double-click, find pointer | Pointer surface menu (`PointerSurface.swift:329–331`) | 2 | No | — |
| Type panel (Live/Compose, keys, numpad, joystick) | `ph.dock.keyboard`, `ph.rail.keyboard` (iPhone), `ph.trackpad.keyboard`; `ph.type.mode.*`, `ph.type.tab.numpad` | 1 | Sync chip tap-to-explain (`ph.type.sync.explain`) | — |
| Type panel move and resize | drag `ph.type.grip`; drag `ph.type.resize.*` corners | 1 + drag | No | Partly hidden (the grip glyph is the only cue) |
| Space-bar caret, joystick swipe | drag on the space bar; swipe on `ph.type.joystick` | 1 + drag | No | **Hidden** |
| Loupe (phase 3) | `ph.type.loupe` in the Type panel; drag or tap in it | 1–2 | No | — |
| Allow web text (phase 2) | `ph.type.webText.allow` (appears when needed); Mac `ph.mac.webText.*`; Mac Settings › Privacy tab | 1 (on prompt) | Inline detail `ph.type.webText.detail` | — |
| Screen (mirror) | `ph.tab.screen`, `ph.header.screen`, More › Show screen | 1 | Onboarding (mirror) | — |
| Mirror zoom, pan | pinch or drag on the picture | 0 | No | **Hidden** |
| Picture pointer (OR-16) | `PicturePointerControl.toggleIdentifier` on the mirror toolbar | 2 | Hint (a11y) only | — |
| Display picker, follow pointer | `ph.mirror.displayPicker`; `ph.mirror.followCursor`; mirror menu; Settings › Screen | 2 | No | — |
| Desktops ‹ › | mirror toolbar chevrons, cursor badge | 1 | Only the dimming with one desktop | — |
| Picture in Picture | `ph.mirror.pictureInPicture` | 2 | Explainer alert (`ph.mirror.pip.turnOn` / `.once`) | — |
| Sound | `ph.mirror.sound` | 2 | No | — |
| Capture (full, region, window, OCR) | `ph.header.capture` (tap takes the default, menu for the rest); More › Capture (compact) | 1–2 | Onboarding (capture) | Long-press for the menu is implicit (Menu primary action) |
| Annotate, read text, share | capture dock `ph.capture.*` | 2–3 | No | — |
| Capture zoom, swipe to close | double-tap or pinch; swipe down at 1× | 2 + gesture | No | **Hidden** |
| Deck: Now, Pages | right column `ph.column.deck`, `ph.deck.now`, the page switch; `ph.tab.deck` (compact) | 0–1 | Empty states only | — |
| Pin a key to Now | key context menu (long-press) "Pin"; `ph.deck.pin` (page) | 2 | No | **Hidden** (long-press only) |
| Edit keys, key inspector | `ph.deck.edit` → tap a key → `ph.deck.keyInspector`; key context menu "Edit key" | 2–3 | No | — |
| Mac group / Mac page | `ph.deck.macMenu`, `ph.deck.macPage` | 1–2 | No | — |
| "More…" (app shortcuts sheet) | `ph.deck.more`; dock app context menu "Shortcuts" (`ph.dock.app.shortcuts`); strip menu | 1–2 | No | Dock route is **hidden** (long-press) |
| Actions library, editor, Ask me | `ph.deck.actionLibrary` (edit mode) → `ph.actions.add`; `ph.action.*`; `ph.askme.*` at run | 3+ | Suggestions panel (`ph.actions.suggestions`) | Deep: only in edit mode |
| Deck suggestions | `ph.deck.suggestions` (edit mode) | 2–3 | Panel copy | — |
| ⌘K palette | ⌘K, or the Ask field (the palette shows over a fresh request) | 1 | Tooltip `HeaderAskButton.tooltip` | Shortcut is iPad-keyboard only |
| Ask: plan, run, steps | `ph.ask` (header field or circle), `ph.tab.ask` (iPhone), ⌘K | 1 | Hint on the button | — |
| Save as key (from Ask) | `ph.ask.saveAsKey` on a finished run | 3 | No | — |
| Send, Inbox | `ph.transfer.send` (header); More › Send and Inbox; `ph.send.tab.*` | 1 | Empty Inbox copy | — |
| Share to Mac (other apps) | system share sheet → Pixel Hand (`ph.share.mac`) | — | No | Outside the app |
| Clipboard sharing | Settings › Pointer "Share clipboard"; `ph.type.paste`; `ph.send.source.clipboard` | 1–2 | No | — |
| Duo (two devices) | automatic on the second device | — | No | — |
| Multi-Mac: switch | swipe the Mac pill; tap the pill → My Macs; sidebar `ph.sidebar.mac`; ⌘1–9, ⌘` | 1 (swipe 0) | No | Pill swipe **hidden** (chevron implies a menu, not a swipe) |
| Multi-Mac: add, forget | My Macs `ph.macs.card`, "Add another Mac"; `ph.macs.remove`; Settings `ph.settings.pairedMac` | 2–3 | No | — |
| App search, app launcher | `ph.dock.search` → `ph.appSearch.*` | 1 | Empty state | — |
| Running apps: bring to front, hide, quit | tap `ph.dock.app`; long-press → `ph.dock.app.*` | 1–2 | No | Hide and quit are **hidden** (long-press) |
| Layout presets (iPad) | `ph.header.layout`; More › Layout (compact) | 1–2 | No | — |
| Column collapse, expand, edge handles | `ph.column.collapse` / `.expand`; drag the edge handles (`EdgeHandlePlan.identifier`) | 1 | No | Drag is partly hidden (the handle is visible) |
| Settings | More (`ph.header.more`) › Settings | 2 | — | Only via the More menu; no ⌘, (DA-047) |
| Subscription, restore, Family Sharing | locked item → paywall `ph.paywall.*`; Settings `ph.settings.subscribe` / `.restore` / `.manageSubscription` | 2–3 | Paywall copy | — |
| Diagnostics, export logs | Settings `ph.settings.diagnostics`, `ph.settings.exportLogs` | 3 | — | — |
| Developer unlock | Settings `ph.settings.developerUnlock` | 3 | — | Debug and TestFlight |
| Classic layout | More › "Classic layout (debug)" (DEBUG builds only) | 2 | — | **Orphaned** in Release (DA-029) |
| Ask placeholder sheet | — | — | — | **Orphaned** (dead code, DA-030) |
| Widgets: Home and Lock Screen | `DeckWidget`, `DeckAccessoryWidget` (run key, Mac action, media) | — | No | Outside the app |
| Control Center controls | `PixelHandControls` (Mission Control, Trackpad…) | — | No | Outside the app |
| Shortcuts, App Intents, Siri | `PixelHandIntents` / `PixelHandEntities` | — | No | Outside the app |
| Mac panel: pairing, permissions, transfers, updates, crash reports | menu-bar icon → `ph.mac.tabs`, `ph.mac.pairDevice`, `ph.mac.permission`, `ph.mac.transfersTab`, `ph.mac.checkForUpdates`, `ph.mac.shareCrashReports` | 1–2 | First-run permission rows | — |

Not taught anywhere in onboarding: the Deck, Ask, the Type panel, Send,
multi-Mac, and Actions. The visual guide pass should judge whether the
empty states and hints carry them.

## What I fixed

1. **Navy tokens (DA-001, DA-002).** `PaletteTokens.Brand.mist` (#CFE0FF),
   `.amber` (#FFB547, equal to dark `warning`) and `.amberInk` (#FFD699),
   mirrored in `PixelHandTheme.Brand`. Each replaced value moves by at most
   1/255 per channel. The new Core suite "Design audit tokens" checks the
   values, ≥ 4.5:1 on `screen`, `screenRaised` and `screenLift`, and
   amber = dark warning.
2. **On-scale literals → tokens (DA-011).** 49 lines, with the same values:
   - `DesignSystem/`: `Feedback`, `StatusStrip`, `GlyphTile` and `DeckKey`;
   - `OnboardingView`, `Onboarding/Components/OnboardingComponents`;
   - `Deck/`: `KeyInspectorSheet`, `DeckSuggestionsPanel` and `PixelGlyphEditor`;
   - `Macs/MyMacsSheet`, `Pairing/PairingQRScannerView`, `Mirror/MirrorDisplayPickerSheet`;
   - `Surfaces/`: `DeckSurface` and `AskSheet`;
   - `Shell/`: `MacsSidebar` and `SurfaceTabBar`;
   - `MirrorThumbnailView`.

   I edited only `.padding(N)`, stack and grid `spacing: N`,
   `RoundedRectangle(cornerRadius: N)` and `phosphorFocusable(cornerRadius:
   N)`. Previews and canvas art are untouched.
3. **Mac cursor locator (DA-008)** reads `PaletteTokens.Brand.cobalt`/`.glow`.
4. **⌘K (DA-048)** reads `HeaderAskButton.key` in `SurfaceTabBar` and
   `MacsSidebar`.
5. **58 new IDs (DA-043)**, each unique in the source:
   - Capture: `ph.capture.save`, `.copy`, `.share`, `.annotate`,
     `.readText`, `.copyText`, `.shareText`, `.picture`, `.undoMark`,
     `.clearMarks`, `.penWidth`.
   - Ask: `ph.ask.close`, `ph.ask.step.moveUp`, `.moveDown`, `.remove`,
     `ph.ask.addStep`.
   - Key inspector: `ph.inspector.label`, `.pin`, `.remove`, `.save`,
     `.glyphSource`, `.does`.
   - Suggestions: `ph.deck.suggestions.close`, `.suggest`, `.keepAll`;
     `ph.actions.suggestions.close`.
   - My Macs: `ph.macs.done`, `.switch`, `.remove`.
   - Mirror: `ph.mirror.followCursor`, `ph.mirror.displayPicker.done`,
     `ph.mirror.pip.turnOn`, `.once`.
   - Settings: `ph.settings.pointerSpeed`, `.haptics`, `.sendRate`,
     `.captureButton`, `.captureQuality`, `.mirrorSharpness`,
     `.mirrorFrameRate`, `.theme`, `.showHiddenApps`.
   - Paywall: `ph.paywall.terms`, `.privacy`.
   - Inbox: `ph.inbox.openLink`, `.copy`, `.saveToPhotos`, `.share`,
     `.delete`.
   - Dock: `ph.dock.app.activate`, `.shortcuts`, `.hide`, `.quit`.
   - Share extension: `ph.share.mac`.
   - Mac: `ph.mac.webText.allowApp`, `.removeApp`, `ph.mac.sendFile`,
     `ph.mac.copyCode`.

   No existing ID changed. I skipped every control a UI test finds by label
   (DA-044).

No logic changed. No view's layout values changed, except the ≤ 1/255
colour moves in item 1.

## Linux results

- `swift test --package-path DeckHand/Core` (Swift 6.2, Ubuntu 24.04):
  **1801 tests in 331 suites passed.** That includes the new "Design audit
  tokens" suite (3 tests) and the existing contrast audit and chrome-rule
  lint.
- `DeckHand/Scripts/linux-typecheck/run.sh` (the default list): build
  complete. `CursorLocator.swift` uses `NSPanel` and the like, so the stubs
  can't check it; it is left for the Mac build (compile risk 3).
- `swiftc -parse` passes on all 40 touched Swift files.
  `PixelHandUITests.swift` is unchanged.

## Re-check on the iPad Pro 11" simulator

These are visual no-ops, so the re-check is a quick look for regressions.
Do each step in portrait, in landscape, and in a Stage Manager window dragged
down to iPhone width, in light and dark.

1. **Navy colours.** The Deck's system keys (glyph tint), the Mac pill's
   chevron, Settings' glyph tiles, the paywall's feature list, and the
   onboarding mirror and capture scenes' captions all draw the same pale
   blue as build 35. Lock the Mac: the status strip's amber dot and text
   match the mirror chrome's "needs you" badge.
2. **Spacing.** Open the key inspector, the deck suggestions panel, My
   Macs, the display picker (Screen › display menu), Ask (edit a plan's
   steps) and onboarding. Nothing has moved: the changed lines kept their
   values.
3. **⌘K.** With the hardware keyboard connected, ⌘K opens Ask from the
   iPad header, the iPad-portrait Ask circle and the iPhone-width rail.
4. **New IDs.** In Accessibility Inspector, or a UI test recording, the
   capture dock buttons report `ph.capture.save` and so on, and the Settings
   pickers report `ph.settings.*`.

**Mac:** press the "find my pointer" shortcut. The locator's rings are
cobalt and glow, as before.

## PixelHandUITests changes

None. I didn't change or add tests. Every existing `ph.*` ID still exists
(I checked each of the 162 IDs the tests query against the source). The new
IDs are ready for the visual-guide walk and the fix lanes.

## Compile risks, most likely first

1. **Default argument with a theme token.**
   `GlyphTile.tint: Color = PixelHandTheme.Brand.mist` is a static `let`
   in a default argument. That's fine in Swift 6, but it's the first place to
   look if the compiler complains about isolation (`PixelHandTheme` isn't
   actor-isolated, so it shouldn't).
2. **`accessibilityIdentifier` before style modifiers.** Ask's step
   buttons now take `.accessibilityIdentifier` before `.disabled` and
   `.foregroundStyle`. That's ordinary modifier chaining, but those
   modifiers now apply to `some View` instead of `Button`.
3. **Double to CGFloat in `CursorLocator`.** It passes Core's `Double`
   components to `NSColor(srgbRed:…)`, which takes `CGFloat`; Swift
   converts implicitly.
4. **Theme tokens in `spacing:`.** `AnyLayout(VStackLayout(spacing:
   PixelHandTheme.Space.md))` in `Onboarding/Components/OnboardingComponents.swift`
   uses a `CGFloat` token, which is what `spacing:` takes.

Every touched Swift file passes `swiftc -parse`.

## Out-of-lane edits

All are one-line token substitutions or added IDs, with no logic. They are in
files the `perf` lane may also touch:

- `Mirror/MirrorPixelChrome.swift:172` (amber ink token);
- `MirrorThumbnailView.swift:483` (focus radius token);
- `Shell/MacsSidebar.swift` (⌘K key, one radius token).

I left `TypePanel`, `LiveTypingField`, `PointerSurface`, `ContentRootView`,
`PixelHandShell`, the mirror pane and overlay, and `TrackpadSender`
untouched for `perf`. Their findings are proposals (DA-005, DA-014,
DA-017, DA-044, DA-046).

Core: `PaletteTokens.Brand` gained three tokens (additive), and there is one
new test file. The protocol is unchanged.

Lane: READY TO MERGE
