# Pixel Hand Pro: subscription setup and copy

For the iPhone/iPad app `com.widgetsflow.pixelhand` (Apple ID 6835622962).
Decided 2026-11-17 (`Integration/DECISIONS.md`); §2–§5 refreshed 2026-12-09
against the current paywall and gating. The Mac app stays free and is not
sold anywhere.

## 1. App Store Connect setup (owner)

Needs the **Paid Applications agreement** to be active (bank and tax were
submitted 2026-11-17; products can be created before it's approved, but
sandbox purchases and review need it).

**Monetization → Subscriptions → Subscription Groups → +**

| Field | Value |
| --- | --- |
| Reference name | `Pixel Hand Pro` |
| Group display name (localization, English (U.S.)) | `Pixel Hand Pro` |
| App name display | Use app name |

**Two subscriptions in that group:**

| | Yearly | Monthly |
| --- | --- | --- |
| Reference name | `Pixel Hand Pro Yearly` | `Pixel Hand Pro Monthly` |
| Product ID | `com.widgetsflow.pixelhand.pro.yearly` | `com.widgetsflow.pixelhand.pro.monthly` |
| Duration | 1 year | 1 month |
| Level (rank in group) | **1** | **2** |
| Price (US) | $19.99 | $2.99 |
| Other storefronts | Apple's automatic equalisation | same |
| Family Sharing | **On** (can't be turned off later) | **On** |
| Display name | `Pixel Hand Pro (Yearly)` | `Pixel Hand Pro (Monthly)` |
| Description (55 max) | `Every Pro feature, billed once a year.` | `Every Pro feature, billed monthly.` |
| Introductory offer | Free, 2 weeks, all countries, new subscribers | same |
| Review screenshot | the paywall (§4) | the paywall |
| Review notes | see §5 | see §5 |

Why yearly is level 1: moving monthly → yearly is then an upgrade that
starts at once (Apple refunds the unused month pro rata); yearly → monthly
waits for the year to end. Both plans unlock the same features.

Other settings:

- **App Information → License Agreement:** leave Apple's standard EULA.
  The paywall links to it as "Terms of Use".
- **App Information → Privacy Policy URL:** `https://pixelhand.app/privacy`.
- **Billing grace period** (Subscriptions page, group settings): **On, 16
  days**, all renewals, production and sandbox. The app treats grace and
  billing retry as Pro.
- **App Store Server Notifications:** not needed (no server).
- Submit both subscriptions **with the first app version that includes
  the paywall**: first-time subscriptions must be reviewed together with
  a binary.

## 2. Product page copy

The whole listing is in `StoreListing.md`; this is the subscription's part
of it.

**Subtitle:** "Trackpad, screen & shortcuts" (28).

**Promotional text** (155):

> Trackpad and keyboard for your Mac, free. Pro adds the live screen, a Deck that follows the app in front, Ask, and sending files. Try Pro free for 2 weeks.

**Description:** the last three sections of `StoreListing.md`'s
description, in this order, are the subscription's: "Free, with Pixel Hand
Pro when you want more", the auto-renewal terms with the Terms of Use and
privacy links, then "Requires the free Pixel Hand app for Mac". Guideline
3.1.2 needs the Terms of Use link in the description (or a custom EULA in
App Store Connect; we use Apple's standard EULA).

What each plan includes is the table in `StoreListing.md` ("Free and Pro"),
from `ProFeature` and `.requiresPro(_:)` in the code. In short:

- **Free:** the trackpad, the keyboard and Type panel (live text sync and
  secure entry included), media keys, one Mac.
- **Pro:** the Screen (mirror, window mirror, picture pointer, PiP, the
  Mac's sound, the Type panel's zoom to the field), the Deck (Now, Pages,
  Actions, the Mac group, dialog buttons), Ask and the ⌘K palette, Send and
  Inbox with clipboard sharing, capture and text recognition, every Mac, and
  Deck keys in widgets, Control Center and Shortcuts.

## 3. In-app copy

All strings live in `Core/Sources/PixelHandCore/Store/SubscriptionCopy.swift`
and are tested. The paywall (`DeckHandiOS/Store/PaywallView.swift`) shows,
before purchase: the PRO mark and a headline (the locked feature that opened
it, or "Get more from Pixel Hand"), "Free forever: trackpad, keyboard and
media keys with one Mac.", the feature list, the two plans with each plan's
billed price and period most prominent ("$19.99 / year", "2 weeks free, then
$19.99 per year · save N%"), the purchase button ("Start your free 2 weeks",
or "Subscribe" after a trial), the auto-renewal disclosure with the 24-hour
rule and how to cancel, Restore Purchases, and links to the Terms of Use and
the privacy policy. Settings › Subscription opens it from "Try Pixel Hand Pro
free for 2 weeks" (or "See Pixel Hand Pro").

**Drift from the gating (for the owner; this lane changed no copy or
behaviour):**

1. The paywall lists five features: Deck and Actions, Screen, Capture and
   text recognition, All your Macs, Clipboard sharing. It leaves out
   **Ask**, because `PaywallView.listedFeatures` filters `.ai` as "not built
   yet", but Ask is built and is Pro (`.requiresPro(.ai)` on the Ask field,
   which is also the ⌘K palette's). Suggest listing `.ai` with the title
   "Ask" and the detail "Say what you want done; nothing runs until you tap
   Run." (`SubscriptionCopy.title/detail(.ai)` still read "AI commands").
2. `.sharing` is titled "Clipboard sharing", but it also gates Send and
   Inbox, the Share extension and the Type panel's Paste. Suggest "Send and
   clipboard" with the detail "Send photos, files and links to your Mac,
   and copy on one device to paste on the other."
3. `SubscriptionCopy.freePlanDetail` (Settings) should then name Ask too.

If those change, the review notes below and `StoreListing.md` already
describe the gating as it is, so only the paywall's list moves.

## 4. Review screenshot

One screenshot of the paywall goes on each subscription (App Store Connect
asks for at least 640 × 920 px; a 6.9" iPhone shot is 1320 × 2868). Take it
with the store demo mode, so no real Mac or name is on screen:

```bash
DeckHand/Scripts/store-screenshots.sh --only iphone
```

`testStorePaywall` launches with `PH_DEMO_STORE=1 -storeDemo.paywall YES`:
the free plan, the paywall open over the sample Mac, prices from the
scheme's StoreKit configuration (`PixelHand.storekit`). At the default text
size the renewal terms and links are below the fold of the first view, so
the test scrolls to the end and takes a second shot, `paywall-terms`, with
both plans and prices, the free trial, the purchase button, the
auto-renewal terms and the Terms of Use and Privacy Policy links all on
screen (it fails if any is off screen). Upload
`upload/subscription-review/paywall-terms.png` to both subscriptions.
Full setup: `Screenshots.md`.

## 5. App Review notes for the subscriptions

Paste into each subscription's **Review Notes**:

> Pixel Hand is free with an optional auto-renewable subscription, Pixel
> Hand Pro (monthly or yearly, 2-week free trial; both plans unlock the
> same features). Free: the trackpad, the keyboard and Type panel, and
> media keys, with one Mac. Pro adds the live Screen (mirror and Picture in
> Picture), the Deck and Actions, Ask, Send and Inbox with clipboard
> sharing, capture and text recognition, and more than one Mac. Locked
> controls show a small lock and open the paywall; the paywall is also in
> Settings › Subscription, with Restore Purchases. The app needs the free
> Pixel Hand app for Mac on the same network; see the app's review notes
> for setup and a demo video. No account or sign-in is needed. Nothing is
> unlocked outside the App Store, and the Mac app has no purchases.

The app's own review notes (`ReviewNotes.md`) cover pairing and the
sandbox steps.
