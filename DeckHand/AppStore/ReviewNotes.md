# App Review notes

For the iPhone/iPad app `com.widgetsflow.pixelhand` (Apple ID 6835622962),
version 1.0. Paste the block below into App Store Connect → the version →
**App Review Information → Notes** (limit 4,000 characters; this block is
3,721). Written 2026-12-09 for build 38 and later.

Before submitting, replace the two placeholders:

- **Mac download link:** `https://pixelhand.app/mac` must serve the
  notarized DMG (release prep). The iOS app already shows this address in
  onboarding (`MacAppLink`).
- **Demo video:** an unlisted video of the real flow: install on the Mac,
  grant Accessibility and Screen Recording, open the iPad app, Allow on the
  Mac, then the trackpad, the Screen, the Deck, the Type panel, the paywall
  and its trial. Reviewers often can't set up a Mac; the video is what gets
  apps like this approved the first time.

Other App Review Information fields:

- **Sign-in required:** No.
- **Contact name, phone and email:** the owner types these in App Store
  Connect. Never fill them from the repository or from memory.
- **Attachment:** none needed (the video link is in the notes).

## Notes (paste)

> Pixel Hand turns an iPhone or iPad into a remote for the user's own Mac: a multi-touch trackpad and keyboard (free), and with the optional Pixel Hand Pro subscription a live view of the Mac's screen, a deck of shortcut keys that follow the app in front, Ask (on-device), sending files, screen capture and more than one Mac.
>
> IT NEEDS THE FREE MAC APP
> The iPhone/iPad app controls a Mac running the free companion app, Pixel Hand for Mac, like a remote needs the device it controls. Download: https://pixelhand.app/mac [PLACEHOLDER until release]. The Mac app is a free, notarized Developer ID download, not on the Mac App Store, because it moves the pointer and types through macOS Accessibility and reads the screen through Screen Recording, which the Mac App Store sandbox doesn't allow. It has no purchases and no account. The iOS app says where to get it during onboarding and on the Mac list.
>
> Video of the whole flow on real devices: [DEMO VIDEO LINK, unlisted, PLACEHOLDER]
>
> HOW TO TEST
> 1. On a Mac with macOS 14 or later, open Pixel Hand for Mac. It lives in the menu bar. When its panel asks, allow Accessibility and Screen Recording (System Settings > Privacy & Security).
> 2. Put the iPhone or iPad on the same Wi-Fi network. Open Pixel Hand, go through the short intro, tap Find my Mac, and allow Local Network access.
> 3. Tap the Mac in the list, then click Allow on the Mac. Every new device must be allowed on the Mac. Or pair with a code: on the Mac choose Menu bar > Pixel Hand > Pair a device; in the app tap Pair and scan the QR code or type the code.
> 4. Free: move the pointer, click, scroll, and open the keyboard (the Type panel) to type into a Mac app.
> 5. Pro: tap any control with a small lock (for example the Screen tab or the Deck), or go to Settings > Subscription > Try Pixel Hand Pro free for 2 weeks. A sandbox account gets the 2-week trial. Restore Purchases is on the paywall and in Settings > Subscription.
>
> NO SIGN-IN
> There is no account and no login. The app talks to the Mac directly over the local network (or a USB cable, or the user's own VPN for a Mac already paired).
>
> PERMISSIONS
> - Local Network and Bonjour (_pixelhand._tcp): to find the user's Macs and connect to them. Nothing is sent to us.
> - iCloud (CloudKit, the user's private database): lets the user's own iPhone, iPad and Mac recognise each other. No sign-in in the app; it uses the device's iCloud account if there is one and works without it.
> - Camera: only to scan the pairing QR code the Mac shows. Typing the code works without it.
> - Photos (add only): to save a screenshot of the Mac, or a photo the Mac sent, when the user taps Save. Photos to send are chosen with the system picker; the library is never read.
> - Background mode "Audio, AirPlay, and Picture in Picture": the Mac's screen in Picture in Picture and, if turned on, the Mac's sound while mirroring.
>
> GUIDELINE NOTES
> - 4.2 and 4.2.3: the app is the remote half of a pair. With the free Mac app it is a full trackpad, keyboard and Mac controller; without one it explains what is needed and where to get it.
> - 2.5.1 and 2.5.2: the iOS app uses public APIs only and downloads no code. The Mac app (outside the App Store) does the system work.
> - 3.1.1 and 3.1.2: Pro is sold only through In-App Purchase. The paywall shows each plan's price and period, the trial, auto-renewal terms, Restore Purchases, the Terms of Use (Apple's standard EULA) and the privacy policy.
> - 5.1.1: the only data collected is crash and performance reports (Sentry), not linked to the user, which can be turned off in Settings > Privacy. Habits the Deck learns stay on the device.
> - The store screenshots show the real app connected to a sample Mac with a drawn desktop picture.

## Why each claim holds (for whoever edits this)

| Claim | Where it's true |
| --- | --- |
| Free = trackpad, keyboard/Type panel, media keys, one Mac; the rest Pro | `ProFeature`, `.requiresPro(_:)`, `FreeMacPolicy`; table in `StoreListing.md` |
| Locked controls show a lock and open the paywall | `DeckHandiOS/Store/RequiresPro.swift` |
| "Try Pixel Hand Pro free for 2 weeks" in Settings › Subscription, Restore Purchases | `SettingsSubscriptionSection.swift`, `PaywallView.swift` |
| Every new device is allowed on the Mac; pairing by code or QR | `DeckHandHandshakeTrustProvider`, `Pairing/` on both sides |
| Local network, USB cable, or the user's VPN for a paired Mac | `LinkKind`, `RemoteHostsStore` (S13, S15) |
| iCloud: private database, no sign-in | `Shared/DeckHandCloud.swift` (`LoomCloudKit`) |
| Camera only for the pairing QR | `Pairing/PairingQRScannerView.swift`; `NSCameraUsageDescription` |
| Photos add-only; sending uses the system picker | `PHPhotoLibrary.requestAuthorization(for: .addOnly)` in `ScreenshotPreviewView` and `InboxPanel`; `PhotosPicker` in `TransferSheet` |
| Background audio mode is for PiP and the Mac's sound | `UIBackgroundModes: audio`; `Mirror/MirrorPiPController.swift`, `Audio/` |
| Public APIs only on iOS | `DECISIONS.md` 2026-11-17 (private API in the Mac app only, through `dlsym`) |
| Crash reports only, not linked, can be turned off | `AppPrivacy.md`, `Shared/DeckHandDiagnostics.swift`, Settings › Privacy |
| Ask runs nothing until Run | `AskModel`, `AskFlow` |
| Screenshots use a sample Mac | `Screenshots.md`, `PH_DEMO_STORE` |

## Usage strings (checked 2026-12-09)

Every purpose string in both apps, as shipped after this lane. App Review
reads these against what the app does (guideline 5.1.1).

**iOS app (`DeckHandiOS/Info.plist`):**

| Key | String | Used by |
| --- | --- | --- |
| `NSLocalNetworkUsageDescription` | Pixel Hand uses the local network to find your Macs and connect to them. | Loom discovery and connections |
| `NSBonjourServices` | `_pixelhand._tcp` | the same |
| `NSCameraUsageDescription` | Pixel Hand uses the camera only to scan the pairing code your Mac shows. | the pairing QR scanner (unchanged) |
| `NSPhotoLibraryAddUsageDescription` | Pixel Hand saves screenshots of your Mac, and photos your Mac sends you, to your Photos library when you tap Save. | add-only saves |
| `NSPhotoLibraryUsageDescription` | Pixel Hand only adds to your Photos library, when you save a screenshot or a photo from your Mac. It never reads your library. | none: the app asks for add-only access; kept so an older iOS that maps add-only to full access still shows an accurate reason |

- Changed: the local network string named "nearby Macs" (it reaches a
  paired Mac over a VPN too); the two Photos strings didn't say the access
  is add-only and on the user's tap.
- `NSPhotoLibraryUsageDescription` could be removed (nothing requests read
  access, and `PhotosPicker` needs none). It's kept to avoid a behaviour
  change in this docs lane; remove it in a code lane if wanted.

**Mac app (`DeckHandMac/Info.plist`, Developer ID; not reviewed by App
Review, but the same rules make the prompts clear):**

| Key | String |
| --- | --- |
| `NSLocalNetworkUsageDescription` | Pixel Hand uses the local network to find your iPhone and iPad and accept their connections. |
| `NSAccessibilityUsageDescription` | Pixel Hand needs Accessibility to move the pointer, click and type for your iPhone or iPad, and to read the app in front for its shortcuts. |
| `NSScreenCaptureUsageDescription` | Pixel Hand shows your Mac's screen on your iPhone or iPad, only while you have the Screen open or take a screenshot. |
| `NSAppleEventsUsageDescription` (added) | Pixel Hand asks System Events to show the desktop when the Show Desktop key can't be sent another way. |

- The old strings said "iPads" / "your iPad" only, and "preview it on
  demand".
- `NSAppleEventsUsageDescription` was missing although the Mac app has the
  `automation.apple-events` entitlement and its last-resort Show Desktop
  path runs `osascript` against System Events
  (`SystemActionTrigger.swift`). Without the string macOS can't show the
  Automation prompt with a reason.
