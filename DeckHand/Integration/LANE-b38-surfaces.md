# Lane: build 37 findings: onboarding, Ask, Type panel and sheets (b38-surfaces)

Branch `claude/pixelhand-lane-b38-surfaces`, from `claude/pixelhand-integration`
at `04b272f` (build 38 briefs). Brief: `BRIEF-b38-surfaces.md`. Protocol
unchanged (**19**), fixtures not re-recorded. Deck schema unchanged. Loom
not touched.

Everything here was written and checked on Linux only: Core tests, the
Linux typecheck and `swiftc -parse`. Nothing ran on a simulator or a Mac.
The SwiftUI and UIKit changes compile for the first time on the Mac build;
see "Compile risks".

## Per-ID table

| ID | Status | Note | Files |
|---|---|---|---|
| VG-001 (P1) onboarding buttons | Fixed | The dots and buttons are **pinned on every size class and text size**. Stacked pages use a bottom `safeAreaInset`; two-column pages pin them under the text column; the Duo pins them under its pane. The page scrolls above them. Before, at AX sizes the buttons scrolled after the text, and in landscape they always scrolled. New Core `OnboardingLayout` decides three things: stacked or two columns, the art's size (it shrinks to 160 pt at AX sizes and goes in short landscape), and whether the buttons stack (AX sizes with the height for it). On the last page, the pinned "Find my Mac" is the exit. | Core `Design/OnboardingLayout.swift` (new); iOS `OnboardingView.swift` |
| VG-002 (P1) AX3 trackpad hint | Fixed | "Got it" moved to the **top** of the card, so it is always on screen. The tips scroll under it when they don't fit (`ViewThatFits`). The card's type is capped at AX1. A tap anywhere on the pad outside the card dismisses it too. | iOS `Surfaces/PointerSurface.swift` (out of lane, see below) |
| VG-004 (P2) Ask's action row | Fixed | The plan's buttons are **pinned under the steps** (`safeAreaInset` on Ask's scroll view, with a hairline above), and the steps scroll above them. They lay out in one row, then two rows, then one per row at full width. At AX sizes a step's chord badge goes under its label, and the content is held to the column's width. | iOS `Surfaces/AskSheet.swift` |
| VG-005 (P2) Ask primary and order | Fixed | Core `AskFlow.actions` now has one fixed order in every state: Run (or Run again) · Save as key · Edit · New request. The new `AskFlow.primaryAction(droppedPart:)` picks the one filled button: Run, Save as key for a draft, Edit when part of the request was dropped, New request after a run, Done while editing, Save while naming. Stop is never filled. | Core `Assist/AskFlow.swift`; iOS `AskSheet.swift` |
| VG-006 (P2) no result after a run | Fixed | A plan whose Ask me questions became typing now ticks every row once all of it ran. The result line names what ran ("Done on Studio: 3 steps, ending with Type “hello”.", Core `AskRunSummary`). | iOS `Assist/AskModel.swift`, `AskSheet.swift`; Core `Assist/AskPlanPresentation.swift` (new) |
| VG-007 (P2) raw `{answer}` | Fixed | `TypedTextSummary.line` (used by `AskStep.summary`) renders the token: "Type your answer", or "Type “Hi ‹your answer›”". This also fixes it everywhere else that line shows. "Asks first" now appears only on the step that stops (Core `AskStepCaption`). In an Ask me plan, the question step reads "Asks you first" and its typing step has no caption. Otherwise only the first step needing the confirmation dialog says "Asks first". | Core `Deck/TypedTextSummary.swift`, `AskPlanPresentation.swift`; iOS `AskSheet.swift` |
| VG-008 (P2) palette text joins the next request | Fixed | Running a palette result clears the field. A "Didn’t understand …" note is now a warning (a triangle on `warningTint`) **above** the steps (`AskPlan.warningNotes`). When part of the request was dropped, Edit is the primary. | iOS `AskSheet.swift`; Core `AskPlanPresentation.swift` |
| VG-009 (P2) palette under the keyboard; field jumps | Fixed | The field stays at the top, and the palette's results open **under** it. The field no longer moves as results arrive, and Return's row sits right below the text. The existing keyboard inset lets the results scroll above the keyboard in the column. | iOS `AskSheet.swift` |
| VG-017 (P2) Free plan buttons | Fixed | The empty state's locked button is now a full-strength cobalt primary, with the lock inline **before** the label. Before, it was dimmed to 0.45 with a badge over its last letter. A tap opens the paywall for that feature. At AX sizes the empty state's art goes, so the copy and the button stack. The strip's chip is renamed "Deck keys · Pro" (was "App chips · Pro"). | iOS `DesignSystem/Feedback.swift` (`PHEmptyState`), `Shell/ContextStrip.swift` (out of lane) |
| VG-018 (P2) Free plan Ask is blank | Fixed | Under the locked field, Ask shows the same Pro empty state as the Deck and Screen: the Ask glyph, "Ask", one sentence and "Try Pro" (`ph.ask.locked`). | iOS `AskSheet.swift` |
| VG-019 (P2) gestures copy | Fixed | New Core `GestureCopy` holds one set of words. Onboarding, the pad's hint, Settings › Mac gestures, the drag footer and Swipe between Macs all say "switch desktops" (never "Spaces") and describe the drag the pad implements ("rest a finger until it buzzes"). Swipe between Macs already acts only with two or more Macs (`MacRoster.swipeSwitchesMacs`), and its subtitle now says so. The setting's state is unchanged. | Core `Copy/GestureCopy.swift` (new); iOS `OnboardingView.swift`, `Onboarding/Components/OnboardingComponents.swift`, `Settings/DeckHandSettings+Input.swift`, `Macs/SettingsMultiMacSection.swift`, `PointerSurface.swift` |
| VG-022 (P2) Inbox empty state invisible | Fixed | Drawn for the light sheet: the glyph in `accent`, "Nothing yet" in `ink`, the message in `ink2`. `PHEmptyState` is white on navy. Still centred, still `ph.inbox.empty` (`test23` checks the centring). No light-mode contrast test: these are theme tokens, which Core's palette tests already cover. | iOS `Transfer/InboxPanel.swift` |
| VG-023 (P2) loupe has no title or close | Fixed | A caption on the loupe ("Loupe · tap to place the caret, drag to select"; it passes taps through) and a close button (`ph.type.loupe.close`) that closes the loupe. The loupe also keeps clear of the deck's header row (`.deckHeader`), on top of the shell header and the mirror status. | iOS `Keyboard/FocusLoupeView.swift`, `Keyboard/TypePanel.swift`; Core `Copy/GestureCopy.swift` (`LoupeCopy`) |
| VG-024 (P2) onboarding skips the Deck, Ask, Type panel and Send | Fixed | A new **page 5, "Buttons, Ask and typing"**, comes before the pairing page. Its new dot-art scene shows six keys arriving, one lit, with the Ask field under them. Its bullets name the Deck, Ask, the keyboard button for the Type panel, and Send. Skip still skips. Onboarding now has 6 pages; `test02` loops 6 times. | iOS `OnboardingView.swift`, `Onboarding/OnboardingScene.swift` |
| VG-025 (P2) the Mac link is plain text | Fixed | The pairing page has "Send the link to my Mac" (a `ShareLink` with the URL and a message: AirDrop or Messages to yourself) and "Copy link" (shows "Copied"). | iOS `OnboardingView.swift`; Core `MacAppLink` |
| VG-026 (P2) pairing reads like an error | Fixed | Before anything fails, the footer is an instruction: "On Studio, click Pixel Hand in the menu bar to see the code." The iPad's line under the field says the same instead of repeating the title. "Not connected" no longer shows before an attempt; a failed attempt still shows `notice` and `lastCodeResult`. | Core `Pairing/PairingTargetChoice.swift`; iOS `Pairing/PairingCodeEntryView.swift` |
| VG-027 (P2) paywall cut and ✕ overlap | Fixed | On iPadOS 18+ the paywall is page-sized (`presentationSizing(.page)`), so the first price isn't cut on first view. The navigation bar gets an opaque navy band, so scrolled plans pass under the band, never under ✕. | iOS `Store/PaywallView.swift` |
| VG-033 (P2) Settings › Link | Fixed (copy); see note | The row draws the link's **pixel glyph** (Wi-Fi, wired, VPN), not an SF Symbol. Loopback, the Simulator's link, reads "Local" (was "This device"). The footer no longer says a link the card shows as Wi-Fi "is slow". It says what the Screen does while the away policy is on. **For b38-sync:** the away policy latches "slow" above 120 ms and only drops below 70 ms. A 45–81 ms link after one spike stays "away", which caps the mirror at 15 fps. That is likely also Performance Part B's "mirror runs at 15 fps" P2. Not changed here (mirror pipeline). | Core `Network/LinkKind.swift`; iOS `Settings/SettingsConnectionSection.swift` |
| VG-035 (P2) Type panel over the header | Fixed | New `headerKeepOut` in `TypePanelGeometry`. A **floating** panel's room starts under the shell header (its measured frame, or 56 pt) whenever at least 240 pt is left under it. In a short room the whole height is used again, and docked (iPhone) panels never lose the room. | Core `Input/TypePanelGeometry.swift`; iOS `TypePanel.swift` |
| VG-036 (P2) field half lines; AX3 header | Partly | The field's text scales but stops at **22 pt** (`UIFontMetrics … maximumPointSize`), the line height the layout sizes the field for, so at AX3 a line is no longer sliced in half. The Live / Compose switch (both forms) is capped at xLarge, so it no longer squeezes the app chip. **Left:** snapping the field to whole lines while scrolled, and the "empty navy square next to ACCEPT". That square is most likely the system paste control drawing no icon at AX3 in dark, and it can't be inspected from Linux. Recheck it on the iPad at AX3 dark. | iOS `Keyboard/LiveTypingField.swift` (shared with live sync, see below), `TypePanel.swift`; Core `TypePanelLayout.fieldMaximumPointSize` |
| VG-037 (P2) parked pill over the header and sidebar | Fixed (header); Partly (sidebar) | The pill is capped at xxxLarge, so at AX3 it stays one 44 pt row. The app name truncates in the middle, and the pill is at most 240 pt wide. Through VG-035's keep-out it parks under the header. A pill dragged over the sidebar's heading still covers it: the sidebar isn't a keep-out part. | iOS `TypePanel.swift` |
| VG-038 (P2) docked numpad past the bottom edge | Fixed | In a room shorter than the numpad's 44 pt rows need, `TypePanelLayout` shrinks the rows to fit, never below 36 pt (`shortRowFloor`). Before, the last row ran into the home indicator. | Core `Input/TypePanelLayout.swift` |
| VG-039 (P3) "On device" capsule | Fixed | Now a plain status line, "Plans on this iPad" (or iPhone), in `ink3` caption, with no capsule (`ph.ask.onDevice`). | iOS `AskSheet.swift` |
| VG-040 (P3) Ask me field | Fixed | The answer field uses Ask's field shape (raised, radius 24, hairline, 52 pt). The sheet's first detent fits its content (at most 340 pt); large is still offered. | iOS `Actions/AskMeSheet.swift` |
| VG-048 (P3) dot-matrix key legends | Fixed | Type panel legends are now semibold words: Esc, Tab, Home, End, PgUp, PgDn, F1–F12, Fn, Send, Accept and History. Numpad digits are rounded semibold, and Enter reads "Enter". New Core `TypeKey.wordLegend`. **Left:** the other small grey labels (`WI-FI` badge, step numbers, the Mac card's chevron). They are shell or picker chrome, and the picker's "Can't find your Mac?" wasn't touched. | Core `Input/TypePanel.swift`; iOS `TypePanel.swift` |
| VG-049 (P3) loupe pans past the picture | Fixed | `LoupeLook.inside` shrinks a crop that is larger than the display on **both** axes, keeping its aspect, so the picture still fills the loupe. Before, it trimmed one axis and left a dark band. | Core `Input/LoupeLook.swift` |
| VG-050 (P3) iPad 13" portrait onboarding | Fixed | Two columns are used only in landscape. A tall iPad in portrait stacks, with bigger art (up to 440 pt) and pinned buttons. | Core `OnboardingLayout.swift` |
| VG-051 (P3) paywall disclosure centred | Fixed | The disclosure is leading-aligned. | iOS `PaywallView.swift` |
| VG-052 (P3) unpaired Mac card | Fixed | An unpaired Mac's card reads "Not paired · tap to pair · Nearby" (Core `PickerCardCopy`). A paired Mac, or one on the same iCloud account, keeps its line. Pair's glyph is now Add, not Lock. | Core `Copy/PickerCardCopy.swift` (new); iOS `PeerPickerView.swift` |
| VG-054 (P3) Send's Paste looks unavailable | Fixed | When the clipboard holds nothing, "Clipboard empty" shows under the chips. It uses `UIPasteboard.has…`, which never shows "Allow Paste", and refreshes on clipboard changes and on becoming active. Nothing is drawn over the system paste control. | iOS `Transfer/TransferSheet.swift` |
| VG-055 (P3) Settings copy and version | Partly | "The Now tab suggests apps and keys from what you do." The version line is drawn larger (pitch 1.8) in `ink2`. **Left:** "build 37 shows as 1". The number is `CURRENT_PROJECT_VERSION: 1` in `project.yml`, which the release step owns; the line shows what the bundle says. | Core `Deck/NowPageTabs.swift`; iOS `Settings/SettingsBuildingBlocks.swift` |

The pairing sheet's QR alternative, Settings' other sections and the Send sheet's layout are unchanged.

## Linux results

- `swift test --package-path DeckHand/Core`: **1914 tests in 357 suites
  passed** (1889 before; 25 new in `B38SurfacesTests.swift`, 7 suites). Three
  existing tests changed with the behaviour:
  - `AskFlowTests.afterRun`: the new order, with New request as the primary.
  - `ActionsPaletteTests` "A draft …": `primaryAction`.
  - `Build27FixTests`: the pairing field caption.
  
  Swift Testing only; no `TextRange` use. No memberwise initializer is
  called with new arguments: `Spec` gained a defaulted trailing `var
  rowFloor`, and `TypePanelGeometry.init` gained a defaulted trailing
  `headerKeepOut`.
- `DeckHand/Scripts/linux-typecheck/run.sh` (default list): **Build complete**.
- `swiftc -parse` passes on all 21 iOS files changed and on
  `PixelHandUITests.swift`. The UI tests' braces balance (751 / 751), their
  67 test names are unique, and no test number repeats.

## Re-check steps

On the iPad Pro 11" simulator, in portrait, in landscape, and in a Stage
Manager window dragged down to iPhone width (the window then docks the
Type panel and uses the stacked onboarding):
1. **Onboarding (VG-001, 024, 025, 050):** reset onboarding (Settings ›
   About › Welcome tour). Check three things:
   - On each of the 6 pages, Continue and Back sit above the home indicator, and the page scrolls above them.
   - Repeat at AX3 (Settings › Accessibility › Larger Text): the art shrinks, and the buttons stack, still pinned.
   - Page 5 names the Deck, Ask, the Type panel and Send. Page 6 has "Send the link to my Mac" and "Copy link".
2. **Pointer hint (VG-002):** reset the hint (fresh install). In the narrow Stage Manager window at AX3, "Got it" is at the top of the card, and a tap outside the card dismisses it.
3. **Ask (VG-004–009, 039):** plan "open safari, wait 1 second, press return, open notes" in portrait.
   - Run · Save as key · Edit · New request are pinned under the steps, in that order, and only Run is filled.
   - Run it: the rows tick, and the result line names the last step.
   - Plan "ask me which word, type it": step 1 says "Asks you first", step 2 says "Type your answer" with no caption.
   - Run a palette result: the field empties.
   - Type "go to apple.com blorf": the warning sits above the steps, and Edit is filled.
4. **Free plan (VG-017, 018):** with Developer unlock off, the Deck and Screen show a cobalt "🔒 Show decks" / "🔒 Show screen". Ask shows the Ask empty state with "Try Pro". At AX3 the empty states have no art.
5. **Paywall (VG-027, 051):** on iPad portrait the paywall fills the window. Scrolled, the plans pass under the navy band, not under ✕, and the disclosure is leading-aligned.
6. **Inbox and Send (VG-022, 054):** open the empty Inbox in light mode: "Nothing yet" reads dark on light. Clear the clipboard, then open Send: "Clipboard empty" shows under Paste.
7. **Settings (VG-019, 033, 055):**
   - Mac gestures and Swipe between Macs say "desktops".
   - Link shows the pixel glyph and "Local" on the simulator.
   - Deck › "The Now tab suggests…".
   - The version line is readable.
8. **Pairing and picker (VG-026, 052):** unpaired, open Pair. The footer and the iPad's field caption say "click Pixel Hand in the menu bar". An unpaired Mac's card says "Not paired · tap to pair".
9. **Type panel (VG-035–038, 048):**
   - Open it in portrait: it opens under the header, and the Mac pill stays visible.
   - Collapse it: at AX3 the pill is one row.
   - Key legends are words.
   - On the iPhone 17 Pro in landscape, dock the numpad: the 0 . = + Enter row ends above the home indicator.
10. **Loupe (VG-023, 049):** with `-qa.fakeLoupeMirror YES`, open the loupe from the panel's app chip. The caption shows, × closes it, and a pan never shows a dark band.

## Walks the Mac should run

Send nothing to the Mac (both devices unless noted):
- **New:** `test76` (onboarding at AX3, portrait and landscape: launches with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`), `test77` (the new page, six pages, Skip), `test78` (Ask's pinned buttons; plans only, runs nothing), `test79` (loupe caption and close; QA stand-in mirror).
- **Existing, touched by these fixes:** `test01`, `test02` (iPhone 17e landscape too, if available), `test03` (picker and pairing sheet), `test12` (Free plan and paywall; it launches on the free plan itself), `test23` (Send and Inbox), `test09` (Settings), `test20` and `test22` (Type panel), `test61` (loupe), `test43` (palette).

Act on the Mac (scratch TextEdit in front):
- `test45` (Ask me) and `test46` (draft Save as key, then the editor).

The visual-guide set is worth retaking for onboarding, Ask, the Free plan and the paywall at AX3.

## PixelHandUITests changes

- New `test76`–`test79` (this lane's range), after `test71`.
- `test02` loops 6 times, not 5 (onboarding has six pages).
- No existing ID changed. New IDs, all in registered areas:
  - `ph.onboarding.shareMacLink`, `ph.onboarding.copyMacLink`;
  - `ph.ask.onDevice`, `ph.ask.warning`, `ph.ask.locked`;
  - `ph.paywall.unlock` (the empty state's locked button);
  - `ph.trackpad.coach.gotIt`;
  - `ph.type.loupe.caption`, `ph.type.loupe.close`;
  - `ph.send.clipboardEmpty`;
  - `ph.settings.link`.

## Compile risks (most likely first)

1. `OnboardingView.swift`:
   - `ShareLink(item: URL, message: Text) { label }`;
   - a `switch` on `layout.arrangement` inside a `VStack` builder;
   - a `@ViewBuilder` property with `if …, let url = URL(…)`;
   - `.safeAreaInset(edge: .bottom)` on a `ScrollView`;
   - `UIPasteboard.general.url` (UIKit is now imported).
2. `AskMeSheet.swift`: `UISheetPresentationController.Detent.custom(identifier: .init("ph.askme.fitted")) { context in min(340, context.maximumDetentValue) }`.
3. `AskSheet.swift`:
   - `.safeAreaInset(edge: .bottom, spacing: 0) { pinnedActions }` with a `@ViewBuilder` property;
   - `ForEach(actions, id: \.self)` over `AskFlow.Action`;
   - `.buttonStyle(.ph(…, size: .small, fullWidth:))`;
   - `PixelSurface(cornerRadius:) { PHEmptyState(…) }` inside the scroll view.
4. `Feedback.swift` (`PHEmptyState`):
   - `@Environment(\.entitlements)`;
   - a `.sheet` on the locked button presenting `PaywallView(reason: .feature(…)).controlBadgeScope()`;
   - `ProLockBadge(side: 16)` inside a `.ph(.primary)` label.
5. `PaywallView.swift`:
   - `presentationSizing(.page)` behind `#available(iOS 18.0, *)`;
   - `.toolbarBackground(Color, for: .navigationBar)`.
6. `TransferSheet.swift`: `.onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification))` (Combine comes in through SwiftUI), and a `@State` added to `SendPanel`.
7. `TypePanel.swift`: `MirrorTileKeepOut.shared.frames(…).map { … }.max() ?? …` inside the host's `GeometryReader`, and `.dynamicTypeSize(...DynamicTypeSize.xLarge)` on the mode switches.
8. `LiveTypingField.swift`: `UIFontMetrics(forTextStyle: .body).scaledFont(for:maximumPointSize:)` with a `Double` constant (implicit `CGFloat` conversion).
9. `OnboardingScene.swift`: the new `DeckScene` with `let` bindings inside `ForEach` and `ZStack` builders. `OnboardingScene` has a new case: every switch over it is in that file and updated.
10. `SettingsConnectionSection.swift`: a static `glyph(for: LinkKind)` switch, which must stay exhaustive if `LinkKind` grows.

## Out-of-lane edits

- `Surfaces/PointerSurface.swift` (b38-shell: the Pointer surface): only `PointerCoachMark`, for VG-002 and VG-019, plus the dismiss-on-tap layer behind it. Nothing else in the surface changed.
- `Shell/ContextStrip.swift` (b38-shell: the chip strip): the Free plan chip's two strings, "App chips · Pro" → "Deck keys · Pro" (VG-017).
- `DesignSystem/Feedback.swift` (shared design system): `PHEmptyState` only. It now handles its locked primary itself (VG-017) and drops its art at AX sizes. All 13 callers keep their signatures.
- `Keyboard/LiveTypingField.swift` (shared with b38-sync's live sync): one line, the field's font cap (VG-036). The sync code reads `font.lineHeight` live, so it follows.
- `Macs/SettingsMultiMacSection.swift` (multi-Mac): the subtitle string only (VG-019).
- Core shared files: `Input/TypePanelGeometry.swift` and `Input/TypePanelLayout.swift` (both additions with defaults), `Network/LinkKind.swift` (one display string), `Input/LoupeLook.swift` (`inside`). No protocol type changed.

## Notes for the coordinator

- **VG-033, for b38-sync:** `AwayQualityPolicy` keeps "slow" latched until the round trip drops below 70 ms. On the simulator it probably stayed "away" at 45–81 ms, which would also explain Part B's 15 fps mirror.
- **VG-055:** the build number comes from `project.yml` (`CURRENT_PROJECT_VERSION: 1`). Bump it in the release step if the footer should read 37 or 38.
- **Changes people will notice:**
  - Ask's buttons no longer move between states, and New request is the filled button after a run.
  - Onboarding has six pages.
  - The free plan's locked buttons are bright cobalt.

Lane: READY TO MERGE
