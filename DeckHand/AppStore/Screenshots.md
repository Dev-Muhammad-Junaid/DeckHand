# App Store screenshots

Shot list, captions, sizes and capture commands for Pixel Hand's listing
(iPhone and iPad), plus the subscription review screenshot. Every shot comes
from the **store demo mode**: the real app connected to a sample Mac called
"Studio", with a drawn desktop picture, made-up apps ("Editor", "Writer",
"Browser"…), sample Deck pages and Now habits, and Pro unlocked. No Mac is
needed and nothing real (names, screens, brands) can appear.

## Sizes App Store Connect needs (checked 2026-12-09)

| Device | Simulator | Pixels (portrait / landscape) | Needed |
| --- | --- | --- | --- |
| iPhone 6.9" | iPhone 17 Pro Max | 1320 × 2868 / 2868 × 1320 | Yes: one 6.9" (or 6.5") set; 6.9" also covers smaller iPhones |
| iPad 13" | iPad Pro 13-inch (M5) | 2064 × 2752 / 2752 × 2064 | Yes: the app runs on iPad. 2048 × 2732 is also accepted |
| iPad 11" | iPad Pro 11-inch (M5) | 1668 × 2420 | Optional (scaled from 13" if missing) |

Up to 10 per size, PNG or JPEG, no alpha needed. The first three carry the
listing in search results. Apple's reference:
https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/
(check it again before uploading; the sizes change with new devices).

## Shot list (in upload order)

Nine shots, one feature each, the same list on iPhone and iPad (build 39:
the build 38 set had two pairs of identical iPad shots, 01/03 and 02/08,
because the iPad's default layout already shows the screen, the pad and
Now). Every iPad shot picks its own layout preset and column, so a
preset remembered from an earlier shot can't make two alike.

Captions are overlaid on the frame (30 characters at most, counted below),
in the brand's navy band above the device, set in the website's type.

| # | Test | Caption | iPhone | iPad | What's on screen |
| --- | --- | --- | --- | --- | --- |
| 01 | `testStore01_Trackpad` → `01-trackpad` | Your Mac, in your hand (22) | portrait | landscape | The trackpad. iPhone: the Pointer with the floating Screen tile. iPad: the Pointer preset with the Deck column folded away: Macs sidebar and a full-width pad |
| 02 | `testStore02_Screen` → `02-screen` | See your Mac's screen (21) | portrait | landscape | The drawn desktop with the picture pointer. iPhone: the Screen tab. iPad: the Screen preset, Deck column folded |
| 03 | `testStore03_Now` → `03-now` | Keys for the app in front (25) | portrait | landscape | Now: Editor's essentials (the Export & Send Action first) and habits with their reasons. iPad: Split preset, screen over pad beside the Now column. iPhone: no Screen tile |
| 04 | `testStore04_DeckPages` → `04-deck-pages` | Your keys, page by page (23) | portrait | portrait | Pages: Editor's page of 12 keys and "4 suggestions from Editor's menus" (the demo's menus are already read). iPhone: no Screen tile |
| 05 | `testStore05_TypePanel` → `05-type-panel` | Type in sync with your Mac (26) | portrait | landscape | The Type panel in Live, the badge "In sync" and the sample field's text ("Poster ideas: …") |
| 06 | `testStore06_Palette` → `06-palette` | Find any command with ⌘K (24) | portrait | landscape | The palette after typing "layer"; Ask's "Try" chips are the demo's brand-free set |
| 07 | `testStore07_Macs` → `07-macs` | Every Mac you own, a tap away (29) | portrait | portrait | The Macs list: Studio in use, Laptop paired |
| 08 | `testStore08_Send` → `08-send` | Files and links, both ways (26) | portrait | landscape | Send and Inbox: the Send sheet with its Send · Inbox switch and sources. iPhone: no Screen tile |
| 09 | `testStore09_Actions` → `09-actions` | Many steps, one key (19) | portrait | portrait | Actions: Editor's "Export & Send" key open in the editor, its steps listed. iPhone: no Screen tile |

iPhone and iPad each upload 01–09 (iPad orientations as above; mixed
orientations are fine, one per shot). The Settings sheet isn't in the
list: it shows this simulator's real settings rows (paired devices,
diagnostics), so don't screenshot it in demo mode.

## The demo mode

- **Turn it on:** `PH_DEMO_STORE=1` in the launch environment of a
  **Debug** build (the capture tests set it; for a hand run, add it to the
  scheme's Run › Arguments › Environment Variables).
- **Release builds can't run it.** `StoreDemoLaunch.isActive` is the
  constant `false` outside `#if DEBUG`; every other file in
  `DeckHandiOS/StoreDemo/` is `#if DEBUG` as a whole; the picture
  `StoreDemoDesktop.png` is excluded from Release by
  `EXCLUDED_SOURCE_FILE_NAMES` in `project.yml`. `StoreDemoTests` (Core)
  checks all three, and that the gate refuses a non-Debug build whatever
  the environment says.
- **What it changes, Debug only:** `DeckHandApp` shows `StoreDemoRootView`
  (the real `PixelHandShell`) instead of the picker, and never starts Loom
  or the App Intents bridge. The session has no connection; its sender
  drops every message. The deck is read from `Caches/StoreDemo/deck.json`,
  and Now habits, Deck press counts, Ask, palette and app-search recents
  from the `pixelhand.storeDemo` defaults suite, all rewritten at each
  launch; the real ones aren't read or changed. The Macs list shows only
  Studio and Laptop. Pro is on (except `-storeDemo.paywall YES`).
- **What the sample Mac "sends"** (there is no Mac, so the demo supplies
  it): Editor's menu shortcuts, already read, so Pages shows "4
  suggestions from Editor's menus" instead of a "Reading Editor's menus…"
  banner that never ends; the focused field's text whenever the Type
  panel's Live field asks, so its badge reads "In sync"; Ask's brand-free
  "Try" examples (`StoreDemo.askExamples`; the app's own name real apps).
  `-storeDemo.screenTile NO` turns the mirror off for a shot, which hides
  the floating Screen tile.
- **Content:** `StoreDemo` in Core (names, apps, deck, habits, menus, Ask
  examples, the Live field's text), tested for brand names. The picture is drawn by `Scripts/store-demo/draw-desktop.py`
  (pixel style, no text, no logos); run it again to change it:
  `python3 Scripts/store-demo/draw-desktop.py Core/Sources/PixelHandCore/Design/PixelGlyphs.swift DeckHandiOS/StoreDemo/StoreDemoDesktop.png`.
- **Use fresh simulators.** The demo hides this device's own data where the
  shots could show it, but erasing the simulator first also clears
  anything else (Inbox files, Settings).

## Capture

On the Mac, from the repository root:

```bash
DeckHand/Scripts/store-screenshots.sh                # iPhone, then iPad
DeckHand/Scripts/store-screenshots.sh --only ipad    # one device
DeckHand/Scripts/store-screenshots.sh --skip-build   # reuse the last build
```

`Scripts/store-screenshots.sh` does every step, one simulator at a time
(the Mac is short on disk):

1. `xcodegen generate`, then one Debug `build-for-testing` for the
   simulator, into its own derived data
   (`~/Developer/DeckHand-build/.derived-store`, or `PH_STORE_DERIVED`), so
   a build loop in `.derived` isn't disturbed.
2. Per device (`PH_STORE_IPHONE`, default "iPhone 17 Pro Max";
   `PH_STORE_IPAD`, default "iPad Pro 13-inch (M5)"): shut down, **erase**,
   boot, light appearance, the 9:41 status bar, and
   `DidShowContinuousPathIntroduction` = true in `com.apple.Preferences`
   and `com.apple.keyboard.preferences` (no QuickPath intro over the Type
   panel).
3. `xcodebuild test-without-building -only-testing:PixelHandUITests/StoreScreenshotTests`
   with `TEST_RUNNER_PH_STORE_OUT`; the iPad skips the paywall shot. The
   simulator is shut down afterwards.
4. Post-processing: every PNG is made upright (from its EXIF orientation;
   a landscape shot stored portrait-shaped with no tag is turned with
   `sips -r 270`), its `eXIf` chunk and XMP text chunks are removed, and
   its size is checked: iPhone 1320 × 2868, iPad 2064 × 2752 portrait and
   2752 × 2064 landscape. A wrong size or a `missing-…` shot fails the
   script.

Where the files go (`PH_STORE_OUT` moves the root):

| Folder under `~/Developer/DeckHand-review-notes/store-screenshots/` | What |
| --- | --- |
| `iphone-17-pro-max/`, `ipad-pro-13-inch--m5-/` | the raw test output, `<NN>-<name>-<orientation>.png` |
| `results/<device>.xcresult` | the test results, with every shot attached |
| `upload/iphone-6.9/01-trackpad.png` … `09-actions.png` | the iPhone 6.9" set, in upload order |
| `upload/ipad-13/01-trackpad.png` … `09-actions.png` | the iPad 13" set |
| `upload/subscription-review/paywall-terms.png` | both subscriptions' review screenshot |

The upload folders are emptied first, so nothing from an older list stays.

- The tests pass `-settings.appearance light`, the default text size
  (`UICTContentSizeCategoryL`), English, skip onboarding, and
  `-pixelhand.pointer.coachMarkSeen YES` (no "Got it" gesture tip on the
  pad). The iPhone shots that show the Deck, Send or Actions pass
  `-storeDemo.screenTile NO`, so the floating Screen tile doesn't cover
  their keys.
- The test also draws each shot upright before writing it, so landscape
  files should already be 2752 × 2064; the script's check is the backstop.
- A test that can't reach a control fails with `missing-<id>`, so a moved
  button shows up instead of a wrong picture.
- Captions are added afterwards (a frame tool, or the website's design
  files); keep the app's pixels unscaled inside the frame.
- Look at every file before uploading.

## Subscription review screenshot

`testStorePaywall` (iPhone 6.9", portrait) launches the demo with
`-storeDemo.paywall YES`: the free plan, the paywall open, prices from the
scheme's `PixelHand.storekit`. It writes two files:

- `paywall-portrait.png`: the paywall as it opens (the headline and
  features; the renewal terms are below the fold at the default text size);
- `paywall-terms-portrait.png`: scrolled to the end, with both plans and
  their prices, the free trial, the purchase button, the auto-renewal
  terms and the Terms of Use and Privacy Policy links on screen together.
  The test fails if any of those is off screen.

Upload **`upload/subscription-review/paywall-terms.png`** to both
subscriptions (Pixel Hand Pro Yearly and Monthly): it's what App Review
looks for. Details: `Subscription.md` §4. To retake only this shot:

```bash
DeckHand/Scripts/store-screenshots.sh --only iphone
```
