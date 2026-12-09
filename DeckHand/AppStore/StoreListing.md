# App Store listing

For the iPhone/iPad app `com.widgetsflow.pixelhand` (Apple ID 6835622962).
Refreshed 2026-12-09 for the current app (build 38 and later): the Type
panel and live text sync, the Deck rethink (Now · Pages · Ask, the Mac
group, Actions, the ⌘K palette), Ask, Send and Inbox, PiP, several Macs,
widgets and controls. `Integration/DECISIONS.md` wins where this file
disagrees.

App Store Connect's limits: name and subtitle 30 characters, keywords 100
bytes, promotional text 170, description 4,000. Every count below is the
text's exact length (the counting script is in
`Integration/LANE-store-listing.md`); the description is plain text, because
the App Store shows no Markdown.

## Name: **Pixel Hand: Remote for Mac** (26)

Unchanged. Why this form:

- The app was called Deck Hand until November 2026. About ten US apps
  already used "Deckhand" (among them **DeckHand for CyberDeck**, also an
  iPad control surface), and the registered US mark **DECKHAND** (Reg.
  6629861, class 9) was close. The owner chose **Pixel Hand** instead: the App
  Store had no apps called Pixel Hand or Pixelhand when it was checked, and
  the name fits the icon's dot-matrix hand.
- "Remote for Mac" follows Apple's own guidance on its trademarks: say an app
  works *with* an Apple product ("for Mac") rather than making "Mac" part of
  the product's name. "Pixel Hand – Mac Remote" (23) reads more like a product
  called "Mac Remote" and is likelier to draw a guideline 5.2.5 question at
  review. If you still prefer it, it fits.
- A trademark search for "Pixel Hand" hasn't been done. A one-hour clearance
  opinion from a trademark attorney before launch is cheap insurance. This
  isn't legal advice.

Home-screen name stays **Pixel Hand** (`CFBundleDisplayName`); only the store
name carries the descriptor.

## Subtitle: **Trackpad, screen & shortcuts** (28)

"Screen" replaces "mirror": the app calls it the Screen everywhere (the tab,
the paywall), and "mirror" moves to the keywords, so both are still indexed.
Alternative: "Trackpad, screen and shortcuts" (30).

## Keywords (99)

```
mouse,keyboard,touchpad,mirror,deck,macro,launcher,presenter,wireless,cursor,typing,desktop,control
```

- Commas only, no spaces, nothing repeated. Words already in the name or
  subtitle ("pixel", "hand", "remote", "mac", "trackpad", "screen",
  "shortcuts") are indexed already, so they aren't repeated.
- New since November: "deck", "macro", "typing", "control" (the Deck,
  Actions, the Type panel). Dropped: "shortcuts" (now in the subtitle).
- **No trademarks**, Apple's included: no "MacBook", "iMac", "iPad",
  "Keynote", "Sidecar", "Universal Control", "Siri", "Spotlight"; and no
  "Stream Deck" or other competitors' names. "deck" alone is a plain word.
- Once live, check rankings after two weeks in App Store Connect →
  Analytics and swap the weakest words.

## Promotional text (155)

Can change any time without review.

> Trackpad and keyboard for your Mac, free. Pro adds the live screen, a Deck that follows the app in front, Ask, and sending files. Try Pro free for 2 weeks.

## Description (3880)

> Pixel Hand turns your iPhone or iPad into a trackpad, keyboard and control deck for your Mac.
>
> Sit back from the desk, present from across the room, or keep controls beside your keyboard. Pixel Hand connects straight to your Mac over your local network: no account, no sign-in, no server of ours in the middle.
>
> TRACKPAD AND KEYBOARD (FREE)
> • Multi-touch pointer with clicks, drag and two-finger scrolling with natural momentum.
> • The Type panel, with live text sync: see the Mac field you're typing into. It works in native Mac apps; web and Electron apps can be turned on one app at a time, confirmed on the Mac.
> • Secure entry: password fields and the Mac's lock screen show dots only, with no autocorrect, predictions or keyboard learning.
> • Function keys, modifier chips, a numpad and media keys.
>
> SEE YOUR MAC'S SCREEN (PRO)
> • A live mirror of a whole display or one window.
> • The Mac's pointer is drawn on the picture, and you can drive it right there, like a trackpad.
> • Picture in Picture keeps the screen up while you use other apps.
> • Zoom to the field you're typing in, from the Type panel.
>
> THE DECK (PRO)
> • Now: the keys for the app in front on your Mac, plus the ones you use at this time of day. It learns on this device only.
> • Pages: your own pages of keys, and one per app with its real menu shortcuts, ranked so the useful ones come first.
> • The Mac group: Lock Screen, Mission Control, Show Desktop and Spotlight, in one place.
> • Actions run several steps with one tap, and a ready-made library covers common apps.
> • The ⌘K palette finds any key, Action or menu command as you type.
> • When a dialog opens on the Mac, its buttons appear in Pixel Hand.
>
> ASK (PRO)
> Say what you want done, like "new layer, then export". Ask drafts the steps on your device and runs nothing until you tap Run. Save a plan as a key.
>
> SEND AND INBOX (PRO)
> Send photos, files, links and text to your Mac, or from the Share sheet. On the Mac, Send to iPhone or iPad puts files in Pixel Hand's Inbox. Copy on one device and paste on the other.
>
> CAPTURE (PRO)
> Grab the full screen, a region or one window. Mark it up, pull out the text, or save it to Photos.
>
> ALL YOUR MACS (PRO)
> Pair every Mac you own and switch with a swipe or ⌘1 to ⌘4. Reach a paired Mac over your own VPN when you're away.
>
> WIDGETS, SHORTCUTS AND CONTROL CENTER
> Put Deck keys on the Home Screen, Lock Screen or in Control Center (Pro). Run keys, type text and open the trackpad from Siri and the Shortcuts app.
>
> PRIVATE BY DESIGN
> Your screen, keystrokes, text and files travel only between your own devices, and every new device has to be allowed on the Mac. iCloud only helps your devices recognise each other, in your private database. The one thing sent to us is crash reports, without your name, and you can turn them off.
>
> FREE, WITH PIXEL HAND PRO WHEN YOU WANT MORE
> Free: the trackpad, keyboard, Type panel and media keys with one Mac. Pixel Hand Pro adds the screen, the Deck and Actions, Ask, Send and Inbox, capture and text recognition, and all your Macs. New subscribers get a 2-week free trial.
>
> Pixel Hand Pro is an auto-renewable subscription: $2.99 per month or $19.99 per year (prices in your currency are shown in the app). Payment is charged to your Apple Account when you confirm the purchase, or when the free trial ends. It renews automatically unless cancelled at least 24 hours before the end of the current period, and your account is charged for the renewal within the 24 hours before the period ends. Manage or cancel it in your Apple Account settings. Family Sharing is supported.
>
> Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
> Privacy policy: https://pixelhand.app/privacy
>
> REQUIRES THE FREE PIXEL HAND APP FOR MAC
> Download it from https://pixelhand.app/mac. It needs macOS 14 or later. Your iPhone or iPad and your Mac need to be on the same network.

Before submitting:

- `https://pixelhand.app/mac` must serve the Mac download (the site's
  release prep). Until then the link is a placeholder.
- Re-read the list against the build being submitted. If a feature is
  switched off or moved to Free/Pro, change its line here, in
  `Subscription.md` §2 and in `ReviewNotes.md` together.
- Apple names in the description are used only to say what Pixel Hand works
  with (macOS, the Share sheet, Siri, Shortcuts, Control Center, Mission
  Control, Spotlight, iCloud, Family Sharing), which Apple's guidelines
  allow. Never in the name, subtitle or keywords.

## Free and Pro

Matches the gating in code: `ProFeature` (Core), `.requiresPro(_:)` on each
control (`DeckHandiOS/Store/RequiresPro.swift`), `RemoteCommand.feature` for
widgets, controls and Shortcuts. Everything is unlocked during the trial.

| Feature | Plan | Gate in code |
| --- | --- | --- |
| Trackpad: pointer, clicks, drag, scrolling | Free | `trackpad` |
| Keyboard, Type panel, live text sync, secure entry, fn keys, numpad | Free | `keyboard` |
| Media keys | Free | `mediaKeys` |
| One Mac | Free | `FreeMacPolicy` |
| Shortcuts: type text, Mac actions, media, open the trackpad; the Mission Control and Trackpad controls | Free | `RemoteCommand.feature` |
| The Screen: mirror, window mirror, picture pointer, PiP, the Mac's sound | Pro | `mirror` |
| The Type panel's zoom to the field (loupe) | Pro | `mirror` |
| The Deck: Now, Pages, app chips, dialog buttons, Actions, the Mac group | Pro | `decks` |
| Ask and the ⌘K palette (both live in the Ask field) | Pro | `ai` |
| Send and Inbox, the Share extension, clipboard sharing, the Type panel's Paste | Pro | `sharing` |
| Capture and text recognition | Pro | `capture` |
| More than one Mac | Pro | `multipleMacs` |
| Deck keys in widgets, Control Center and Shortcuts | Pro | `decks` |

## Categories, age rating, pricing

- **Primary category:** Utilities. **Secondary:** Productivity.
- **Age rating:** the lowest tier (answer "None"/"No" to every content
  question; the app has no web browser, user-generated content or chat).
  Re-answer Apple's 2025 questionnaire in round 2
  (`BRIEF-asc-round2.md` §3).
- **Price:** free download with the Pixel Hand Pro subscription
  ($2.99/month, $19.99/year, 2-week free trial). Setup and copy:
  `Subscription.md`. The Mac app is free.
- **Availability:** all territories is fine export-wise (see
  `ExportCompliance.md`).
- **Devices:** iPhone and iPad. Under "Apple silicon Mac availability" leave
  "Make this app available" **off**: running the remote *on* a Mac makes no
  sense, and the build sets `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD: NO`.

## URLs

- **Support URL:** `https://pixelhand.app/support` (a web page with
  support@pixelhand.app, not a `mailto:` link).
- **Marketing URL:** `https://pixelhand.app`.
- **Privacy Policy URL:** `https://pixelhand.app/privacy`.
- **Copyright:** © 2026 Mega Creations LLC.

## App Review notes

Moved to `ReviewNotes.md`.

## Screenshots

Moved to `Screenshots.md` (shot list, captions, sizes and the capture
commands, using the store demo mode).
