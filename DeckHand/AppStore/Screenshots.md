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

Captions are overlaid on the frame (30 characters at most, counted below),
in the brand's navy band above the device, set in the website's type.

| # | Test | Caption | iPhone | iPad | What's on screen |
| --- | --- | --- | --- | --- | --- |
| 01 | `testStore01_TrackpadAndScreen` | Your Mac, in your hand (22) | portrait | landscape | Pointer with the floating Screen tile; iPad: the whole shell (Macs sidebar, Screen over the pad, the Deck's Now column) |
| 02 | `testStore02_Screen` | See your Mac's screen (21) | portrait | portrait | The Screen surface: the drawn desktop with the pointer on the picture |
| 03 | `testStore03_Now` | Keys for the app in front (25) | portrait | landscape | Now: Editor's essentials (the Export & Send Action first) and habits with their reasons |
| 04 | `testStore04_DeckPages` | Your pages, your Actions (24) | portrait | portrait | Pages: Editor's page of 12 keys |
| 05 | `testStore05_TypePanel` | Type right into your Mac (24) | portrait | landscape | The Type panel open over the shell |
| 06 | `testStore06_Palette` | Find any command with ⌘K (24) | portrait | landscape | The palette after typing "layer" |
| 07 | `testStore07_Macs` | Every Mac you own, a tap away (29) | portrait | landscape | The Macs list: Studio in use, Laptop paired |
| 08 | `testStore08_PadPortrait` | Screen and Deck side by side (28) | — | portrait | iPad only: portrait, Screen over the pad beside the Deck |

iPhone uploads 01–07 (portrait); iPad uploads 01–08 (orientations as above).
Mixed orientations are fine on iPad; keep one per shot. The Settings sheet
isn't in the list: it shows this simulator's real settings rows (paired
devices, diagnostics), so don't screenshot it in demo mode.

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
- **Content:** `StoreDemo` in Core (names, apps, deck, habits), tested for
  brand names. The picture is drawn by `Scripts/store-demo/draw-desktop.py`
  (pixel style, no text, no logos); run it again to change it:
  `python3 Scripts/store-demo/draw-desktop.py Core/Sources/PixelHandCore/Design/PixelGlyphs.swift DeckHandiOS/StoreDemo/StoreDemoDesktop.png`.
- **Use fresh simulators.** The demo hides this device's own data where the
  shots could show it, but erasing the simulator first also clears
  anything else (Inbox files, Settings).

## Capture

On the Mac, from `DeckHand/` after `xcodegen generate`:

```bash
OUT=~/Developer/DeckHand-review-notes/store-screenshots
for SIM in "iPhone 17 Pro Max" "iPad Pro 13-inch (M5)"; do
  xcrun simctl shutdown "$SIM" 2>/dev/null; xcrun simctl erase "$SIM"
  xcrun simctl boot "$SIM"
  xcrun simctl ui "$SIM" appearance light
  xcrun simctl status_bar "$SIM" override --time 9:41 --dataNetwork wifi \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
    --batteryState charged --batteryLevel 100
  TEST_RUNNER_PH_STORE_OUT="$OUT" xcodebuild test \
    -project DeckHand.xcodeproj -scheme DeckHandiOS -configuration Debug \
    -destination "platform=iOS Simulator,name=$SIM" \
    -only-testing:PixelHandUITests/StoreScreenshotTests
done
```

- Files land in `$OUT/<simulator>/<NN>-<name>-<orientation>.png`, and in
  the `.xcresult` as attachments.
- The tests pass `-settings.appearance light`, the default text size
  (`UICTContentSizeCategoryL`), English, and skip onboarding.
- Check every file's size before uploading
  (`sips -g pixelWidth -g pixelHeight "$OUT"/*/*.png`). If a landscape
  shot comes out portrait-shaped, rotate it with `sips -r 90` (XCUIScreen
  sometimes returns landscape screens unrotated).
- A test that can't reach a control fails with `missing-<id>`, so a moved
  button shows up instead of a wrong picture.
- Captions are added afterwards (a frame tool, or the website's design
  files); keep the app's pixels unscaled inside the frame.

## Subscription review screenshot

`testStorePaywall` (iPhone 6.9", portrait) launches the demo with
`-storeDemo.paywall YES`: the free plan, the paywall open, prices from the
scheme's `PixelHand.storekit`. Upload the same file to both subscriptions
(Pixel Hand Pro Yearly and Monthly). Details: `Subscription.md` §4.

```bash
TEST_RUNNER_PH_STORE_OUT="$OUT" xcodebuild test -project DeckHand.xcodeproj \
  -scheme DeckHandiOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -only-testing:PixelHandUITests/StoreScreenshotTests/testStorePaywall
```
