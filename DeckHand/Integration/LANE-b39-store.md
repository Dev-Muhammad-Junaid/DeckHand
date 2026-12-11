# Lane: b39-store (App Store screenshot demo and capture script)

Branch `claude/pixelhand-lane-b39-store`, from
`origin/claude/pixelhand-integration`. Fixes what the build 38 store demo
checks (`STATUS.md`, "Mac build results (build 38), part 1") and the App
Store Connect round 2 (`AppStore/AppStoreConnectStatus.md` §7) found in the
screenshots, and adds one script that takes them.

Everything below runs only in the store demo (`PH_DEMO_STORE=1`, Debug).
Release behaviour is unchanged: every new app line is inside `#if DEBUG`
or in a file that is (`DeckHandiOS/StoreDemo/`), and `StoreDemoTests`
still checks that shape. No shell, tab bar, live-sync or mirror file was
edited.

## The fixes

1. **Shot 04 (Pages): "Reading Editor's menus…" never finished.** The demo
   now supplies Editor's menu shortcuts as if the Mac had already sent
   them (`StoreDemo.menuShortcuts`: Crop, Merge Down, Invert, Resize; none
   repeats a page key). `StoreDemoRootView` seeds them into
   `DeckSuggestionsModel` with `seedStoreDemoMenus(_:)` (new, `#if DEBUG`),
   cached as fresh for the whole run, so the panel opens on "4 suggestions
   from Editor's menus" with its ghost keys. Nothing is sent: the demo
   sender drops everything.
2. **iPhone 03 and 04: the floating Screen tile covered Deck keys.** New
   launch argument `-storeDemo.screenTile NO` (`StoreDemoLaunch.showsScreenTile`):
   the demo session starts with the mirror off, so the tile isn't shown.
   The iPhone shots that show the Deck, Send or Actions (03, 04, 08, 09)
   pass it; 01 (Pointer with the tile) and 02 (Screen) don't.
3. **Shot 06: "Open Safari and make a new tab".** `AskModel.examples` is
   now computed: the demo returns `StoreDemo.askExamples` (brand-free, using
   the sample apps: "Open Writer and make a new page"…), every real session
   returns `standardExamples`, which is the unchanged list.
4. **Duplicate iPad shots.** New list of nine, one feature each, same on
   both devices (below). Every iPad shot picks its own layout preset
   (segments of `ph.header.layout`, by label) and folds or opens the Deck
   column itself, so a preset remembered from an earlier shot can't make
   two alike. `testStore08_PadPortrait` is gone.
5. **iPad landscape orientation.** The test now draws each screenshot
   upright (`UIGraphicsImageRenderer` at the image's scale) before writing
   the PNG, so landscape files should be 2752 × 2064 with no orientation
   tag. The script checks and fixes every file anyway: it reads the EXIF
   orientation (`sips -r 90/180/270`; a landscape shot stored
   portrait-shaped with no tag gets `-r 270`, the round 2 case), strips the
   `eXIf` chunk and XMP text chunks, and checks the size.
6. **The App Store Connect session's local fixes:**
   `-pixelhand.pointer.coachMarkSeen YES` is in the test's launch
   arguments; the script sets `DidShowContinuousPathIntroduction` to true
   in `com.apple.Preferences` and `com.apple.keyboard.preferences` on each
   simulator after it boots.
7. **Paywall review shot.** `testStorePaywall` still takes `paywall`, then
   scrolls to the end and takes `paywall-terms`: both plans with prices
   and the trial caption, the purchase button, the auto-renewal terms and
   the Terms of Use and Privacy Policy links on screen together. It fails
   if the links, a plan or the button is off screen. The script copies it
   to `upload/subscription-review/paywall-terms.png`.
8. **`Scripts/store-screenshots.sh`** (below), documented in
   `AppStore/Screenshots.md` "Capture"; `Subscription.md` §4 points at it.

Also new in the demo: the Type panel's Live field gets the sample Mac's
focused field (`StoreDemo.focusedText`, "Poster ideas: …") whenever Live
asks (`session.liveTextWanted`) and isn't in sync, through
`LiveTextSync.receive(_:)` as the Mac's `textState` message would; shot 05
waits for the badge to read "In sync with the Mac". The feed is a `.task`
in `StoreDemoRootView`; no live-sync code changed.

## The shot list

| # | File | iPhone | iPad | Feature |
| --- | --- | --- | --- | --- |
| 01 | `01-trackpad` | portrait, Pointer tab | landscape, Pointer preset, column folded | trackpad |
| 02 | `02-screen` | portrait, Screen tab | landscape, Screen preset, column folded | Screen with picture pointer |
| 03 | `03-now` | portrait, no tile | landscape, Split, Now column | Now |
| 04 | `04-deck-pages` | portrait, no tile | portrait, Split | Deck pages and menu suggestions |
| 05 | `05-type-panel` | portrait | landscape, Split | Type panel, Live, In sync |
| 06 | `06-palette` | portrait | landscape | ⌘K palette |
| 07 | `07-macs` | portrait | portrait | several Macs |
| 08 | `08-send` | portrait, no tile | landscape | Send and Inbox |
| 09 | `09-actions` | portrait, no tile | portrait, Split | Actions (Export & Send's steps) |

Captions and details: `AppStore/Screenshots.md`. Two captions changed: 04
"Your keys, page by page" and 05 "Type in sync with your Mac"; 08 "Files
and links, both ways" and 09 "Many steps, one key" are new (all ≤ 30).

## Running the script

From the repository root on the Mac:

```bash
DeckHand/Scripts/store-screenshots.sh                # iPhone, then iPad
DeckHand/Scripts/store-screenshots.sh --only iphone  # or ipad
DeckHand/Scripts/store-screenshots.sh --skip-build   # reuse the build
```

It runs `xcodegen generate` and one Debug `build-for-testing` into
`~/Developer/DeckHand-build/.derived-store` (`PH_STORE_DERIVED`; kept apart
from the build loop's `.derived`). Then, one simulator at a time: shut
down, erase, boot, light mode, 9:41 status bar, keyboard preferences,
`test-without-building` of `StoreScreenshotTests` (iPad skips the paywall),
shut down. Output under `~/Developer/DeckHand-review-notes/store-screenshots/`
(`PH_STORE_OUT`): raw files per simulator, `results/*.xcresult`, and
`upload/iphone-6.9/`, `upload/ipad-13/` (emptied first, files named
`01-trackpad.png` … `09-actions.png`) and `upload/subscription-review/`.
It exits non-zero if a test failed, a `missing-…` shot was taken or a
file has the wrong size. Simulator names: `PH_STORE_IPHONE`,
`PH_STORE_IPAD`.

Written for macOS's bash 3.2 (no empty-array expansion under `set -u`).
Its PNG step (orientation, chunk stripping, size check) was tested here on
synthetic PNGs with an EXIF orientation of 8 and an XMP chunk; `sips`,
`simctl` and `xcodebuild` can only run on the Mac.

## Tests run here

- `swift test --package-path DeckHand/Core`: 1,975 pass (4 new in
  `StoreDemoTests`: the menus survive the ranker as four valid
  suggestions; the sample field puts the reconciler in sync; Ask's demo
  examples; and a source check that the test has nine distinct, ordered
  shots that `Screenshots.md` lists, the coach-mark argument and
  `paywall-terms`, and that the script sets both keyboard domains and
  writes the two upload folders). `noBrands` now also covers the menu
  titles, the Ask examples and the Live field text.
- `DeckHand/Scripts/linux-typecheck/run.sh`: clean (covers `AskModel`,
  `DeckSuggestionsModel`, `StoreDemoLaunch`).

## Compile risks (Mac build)

Not type-checked here: `StoreDemoRootView.swift` (SwiftUI) and
`StoreScreenshotTests.swift` (XCTest).

- `StoreDemoRootView.answerLiveText()` is an `async` method on the view,
  called from `.task`; it reads `session.liveTextWanted` (internal,
  `@ObservationIgnored`) and `session.liveText.isSynced` (`private(set)`)
  and calls `liveText.receive(_:)`; the method is marked `@MainActor`.
- `session.isMirrorActive = false` from the root view: the property is
  internal `var` on the `@Observable` session.
- Tests: `UIGraphicsImageRenderer.pngData(actions:)` and
  `XCUIElement.swipeUp(velocity: .slow)` (iOS 14+ API).

## Mac checks

1. Build Debug and Release for iOS; archive Release and repeat the Release
   guard (`nm … | grep -c StoreDemoRootView` is 0, no `StoreDemoDesktop`).
2. Run `DeckHand/Scripts/store-screenshots.sh`. Expect 9/9 on the iPhone
   plus the paywall, 9/9 on the iPad, and the script's size check all ✓.
3. Look at every file in `upload/`:
   - 04 shows "4 suggestions from Editor's menus", not "Reading…";
   - iPhone 03, 04, 08 and 09 have no Screen tile;
   - 05 reads "In sync";
   - 06's "Try" chips name no real app;
   - no two iPad shots alike;
   - iPad landscape files are 2752 × 2064;
   - `paywall-terms` shows prices, trial, renewal terms and both links.
4. If the on-device ranker is available on the simulator, 04's panel may
   read "Sorting on this device…" for a moment; the 2 s settle should cover
   it. If it doesn't, rerun 04.
5. Replace the uploaded screenshots in App Store Connect (both sets and the
   two subscriptions' review shot).

Lane: READY TO MERGE
