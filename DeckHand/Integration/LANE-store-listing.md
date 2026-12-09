# Lane: store-listing (App Store copy, review notes, screenshot demo mode)

Branch `claude/pixelhand-lane-store-listing`, from
`origin/claude/pixelhand-integration`. The cloud part of
`AppStore/BRIEF-asc-round2.md`; the owner's Mac session does the App Store
Connect steps from these files.

## What changed

**Docs (`AppStore/`):**

- `StoreListing.md`: rewritten for today's app. Name unchanged; new
  subtitle, keywords, promotional text and a plain-text description
  covering the trackpad and keyboard, the Screen with picture pointer and
  PiP, the Type panel with live text sync (native; web and Electron per app)
  and secure entry, the Deck (Now · Pages · Ask, shortcuts that follow the
  front app, the Mac group, Actions, ⌘K), Ask, Send and Inbox, several Macs,
  widgets, Shortcuts and Control Center, and privacy. A Free/Pro table
  mapped to the gates in code. Trademark guidance kept ("for Mac", no Apple
  product names or "Stream Deck" in keywords). Review notes and screenshots
  moved to their own files.
- `Subscription.md` §2–§5: product page copy, in-app copy as the paywall
  shows it today, the review screenshot from the demo mode, and the
  subscriptions' review notes. §3 lists **drift for the owner** (not
  changed here): the paywall leaves out Ask (`.ai` is filtered as "not built
  yet" though Ask ships and is Pro), and "Clipboard sharing" also gates Send
  and Inbox.
- `ReviewNotes.md` (new): the App Review notes block (3,721 characters),
  placeholders for `https://pixelhand.app/mac` and the demo video, pairing
  steps, reaching Pro (trial, sandbox, Restore), permissions, no sign-in,
  guideline notes (4.2/4.2.3, 2.5.1/2.5.2, 3.1.1/3.1.2, 5.1.1), a claim →
  code table, and the usage string review.
- `Screenshots.md` (new): sizes (iPhone 6.9" 1320 × 2868, iPad 13"
  2064 × 2752; checked against Apple's reference today), 7 iPhone and 8 iPad
  shots in order with captions, the demo mode, capture commands, and the
  paywall review shot.

**Usage strings (wording only):**

- iOS: local network ("find your Macs", not "nearby": VPN too), both
  Photos strings (add only, on the user's tap; the full-library string now
  says it never reads). Camera unchanged.
- Mac: local network, Accessibility and Screen Recording now say "iPhone or
  iPad" and what each is for. **Added `NSAppleEventsUsageDescription`**: the
  Mac app has the apple-events entitlement and its last-resort Show Desktop
  runs `osascript` against System Events (`SystemActionTrigger`), but had
  no purpose string. This is the one plist key added; drop it if the owner
  prefers.

**Demo mode (`PH_DEMO_STORE=1`, Debug only):**

- Core: `StoreDemo/StoreDemo.swift` (the gate, the sample Mac "Studio" and
  "Laptop", 7 made-up apps, the deck, a week of habits and usage, a
  forbidden-words list) and `StoreDemoTests` (9 tests).
- iOS: `DeckHandiOS/StoreDemo/` — `StoreDemoLaunch.swift` (switch and
  demo storage), `StoreDemoRootView.swift` (the real `PixelHandShell` over a
  seeded session; drawn app icons), `StoreDemoDesktop.png` (1600 × 1000,
  drawn by `Scripts/store-demo/draw-desktop.py`: pixel style, no text, no
  logos, no real names).
- UI tests: `PixelHandUITests/StoreScreenshotTests.swift`,
  `testStore01_TrackpadAndScreen` … `testStore08_PadPortrait` and
  `testStorePaywall`.
- Lines in other lanes' files (all `#if DEBUG` except where noted):
  - `TrackpadSender`: `handle` is optional; `send` returns when it's `nil`
    (not `#if`: a nil handle only comes from the demo).
  - `ControlSessionModel`: stored `loomConnection: LoomConnectionHandle?`,
    computed `connection` (force-unwrapped, used only from `run(settings:)`
    or after a Mac message); init takes an optional; `applyStoreDemo(…)` at
    the end of the file (`#if DEBUG`). `+Mirror` (loupe key frame, Bring
    here), `+PiP` (key frame), `+Audio` (sound on/off) skip the send with no
    connection; `+MultiMac.macDeviceID` falls back to the demo ID. Real
    sessions behave exactly as before.
  - `DeckStore.defaultFileURL`, `NowHabitStore.shared`,
    `ShortcutUsageStore.shared`, `PaletteModel.shared`, `AskModel`'s and
    `AppSearchRecents`' defaults: demo storage when the demo runs.
    `NowHabitStore.habitsKey` and `ShortcutUsageStore.defaultsKey` lost
    `private`.
  - `MacSwitcher.listings`: the demo's two Macs.
  - `SubscriptionStore.entitlement`: Pro in the demo (not in the paywall
    shot).
  - `DeckHandApp`: prepares demo storage, shows `StoreDemoRootView`,
    skips `IntentBridge.start()` in the demo (`!StoreDemoLaunch.isActive`,
    always true in Release).
  - `project.yml`: Release `EXCLUDED_SOURCE_FILE_NAMES: StoreDemoDesktop.png`.
  - `Scripts/linux-typecheck/run.sh`: adds `StoreDemoLaunch.swift`.

## The Release guard

1. `StoreDemo.isEnabled(environment:isDebugBuild:)` returns `false` for any
   non-Debug build; only exactly `PH_DEMO_STORE=1` turns it on (tested).
2. The app calls it only inside `#if DEBUG`; in Release
   `StoreDemoLaunch.isActive` is the constant `false`, and every other demo
   file is one `#if DEBUG` block. A Core test reads the app's files and
   checks this shape, so a future edit that leaks demo code into Release
   fails `swift test`.
3. The picture is excluded from Release (`project.yml`), also tested.

A test can't build the iOS app in Release here, so (2) is a source check,
not a binary one. To confirm on the Mac, archive and check that no demo
view is in the app and no picture is bundled (Core's `StoreDemo` content is
linked either way; it's inert without the app side):

```bash
nm "Pixel Hand.app/Pixel Hand" | grep -c StoreDemoRootView   # 0
ls "Pixel Hand.app" | grep -c StoreDemoDesktop               # 0
```

## Character counts

| Field | Limit | Count |
| --- | --- | --- |
| Name "Pixel Hand: Remote for Mac" | 30 | 26 |
| Subtitle "Trackpad, screen & shortcuts" | 30 | 28 |
| Keywords | 100 | 99 |
| Promotional text | 170 | 155 |
| Description | 4,000 | 3,880 |
| Review notes | 4,000 | 3,721 |
| Screenshot captions | 30 | 21–29 |

Counted with Python `len()` on the exact text (Unicode characters, as App
Store Connect counts; keywords are ASCII so bytes = characters). To
re-count after an edit, paste the text into `python3 -c 'import sys;
print(len(sys.stdin.read().rstrip("\n")))'`.

## Capture commands

See `AppStore/Screenshots.md` (erase, light appearance, status bar
override, then `xcodebuild test -only-testing:PixelHandUITests/StoreScreenshotTests`
with `TEST_RUNNER_PH_STORE_OUT`). The paywall review shot is
`StoreScreenshotTests/testStorePaywall`.

## Tests run here

- `swift test --package-path DeckHand/Core`: 1,971 tests pass (9 new in
  `StoreDemoTests`).
- `DeckHand/Scripts/linux-typecheck/run.sh`: clean, with
  `StoreDemoLaunch.swift` added and the edited stores, `TrackpadSender`,
  `MacSwitcher`, `AskModel`, `PaletteModel` and `SubscriptionStore`
  type-checked in their Debug form.

## Compile risks (Mac build)

Not type-checked here (UIKit/SwiftUI): `ControlSessionModel*.swift`,
`DeckHandApp.swift`, `AppSearchSheet.swift`, `StoreDemoRootView.swift`,
`StoreScreenshotTests.swift`.

- `static let shared: T = { #if DEBUG … #endif; return T() }()` on
  `@MainActor` classes (`NowHabitStore`, `ShortcutUsageStore`,
  `PaletteModel`): the closure should inherit main-actor isolation; if
  Swift 6 complains, mark it `{ @MainActor in … }()`.
- `@State private var session = StoreDemoRootView.makeSession()` calls a
  `@MainActor` static from a property initializer (fine with `View` being
  `@MainActor`).
- `ControlSessionModel.applyStoreDemo` sets `private(set)` state from an
  extension in the same file (allowed) and calls
  `frontAppTarget.frontAppChanged` as the message handler does.
- `if case let .adopt(app) = …` mirrors the existing handler; if
  `FrontAppTarget`'s result type differs, copy that handler's shape.
- UI tests: element IDs are the shell's existing ones (`ph.tab.*`,
  `ph.deck.tab.*`, `ph.dock.keyboard`, `ph.ask.field`, `ph.palette`,
  `ph.header.macPill`, `ph.paywall.subscribe`). A capture that lands on the
  wrong surface (for example a remembered scene surface) fails with
  `missing-<id>`, so look at the attachment and adjust.

## Mac checks

1. `xcodegen generate`, build Debug and Release for iOS.
2. Run `StoreScreenshotTests` on the iPhone 17 Pro Max and iPad Pro 13"
   simulators; look at every shot for anything real (none expected).
3. Archive Release and run the three checks under "The Release guard".
4. Normal connect walk (`test04_ConnectAndPointer`, `test06_Screen`): real
   sessions unchanged.

Lane: READY TO MERGE
