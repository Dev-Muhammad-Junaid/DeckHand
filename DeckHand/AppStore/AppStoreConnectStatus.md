# App Store Connect status: Pixel Hand

Snapshot from 2026-11-20, created with the `asc` CLI on the owner's Mac.
Team: **Mega Creations LLC (`DD5AWPLT2V`)**. These identifiers supersede the
`deckhand` ones in the other files in this folder.

The old `com.deckhand.ios`, `com.deckhand.mac` and
`iCloud.com.deckhand.shared` still exist and were left untouched.

## Created

| What | Identifier | Portal / ASC ID |
| --- | --- | --- |
| iOS/iPadOS bundle ID ("Pixel Hand iOS") | `com.widgetsflow.pixelhand` | `C3YKAM98MT` |
| Mac bundle ID ("Pixel Hand Mac") | `com.widgetsflow.pixelhand.mac` | `V8D37Q8822` |
| iCloud container ("Pixel Hand") | `iCloud.com.widgetsflow.pixelhand` | `7Q2HUZYS22` |
| iOS app record | "Pixel Hand: Remote for Mac", SKU `pixelhand-ios`, en-US | Apple ID `6835622962` |
| Subscription group | "Pixel Hand Pro" | `22597533` |
| Subscription, level 1 | `com.widgetsflow.pixelhand.pro.yearly` | `6836997343` |
| Subscription, level 2 | `com.widgetsflow.pixelhand.pro.monthly` | `6836997313` |

- Both bundle IDs have **iCloud with CloudKit support** on, with
  `iCloud.com.widgetsflow.pixelhand` assigned (and nothing else). Apple adds In-App
  Purchase to every App ID by default; nothing else is enabled. Apple lists
  both as platform "Universal", as it does for every App ID.
- No tests bundle ID was registered (not needed).
- No Mac App Store record: the Mac app ships as a Developer ID download.

App record, version 1.0 (Prepare for Submission):

- **Price: Free**, available in all 175 territories and new ones.
- Categories: Utilities (primary), Productivity (secondary).
- Age rating: every answer None / No (4+).
- Apple silicon Mac availability: off. Vision Pro availability left on.
- Subtitle and keywords as in `StoreListing.md`. Promotional text and
  description as in `Subscription.md` §2 (description = `StoreListing.md`
  with the subscription section before "Requires the free Pixel Hand app for
  Mac").
- URLs: support `https://pixelhand.app/support`, marketing
  `https://pixelhand.app`, privacy policy `https://pixelhand.app/privacy`.
- App Privacy: Crash Data, Performance Data, Other Diagnostic Data, each
  App Functionality, not linked to the user, no tracking. Published.

Pixel Hand Pro (per `Subscription.md` §1):

- Yearly $19.99 and monthly $2.99 (US), other storefronts from Apple's
  equalisation, available in all 175 territories and new ones.
- Family Sharing on for both (permanent).
- English (U.S.) display names "Pixel Hand Pro (Yearly)" / "(Monthly)" and
  descriptions; group display name "Pixel Hand Pro".
- Introductory offer on both: free trial, 2 weeks, all 175 territories.
- Billing grace period: on, 16 days, all renewals, production and sandbox.
- State: **Missing Metadata** until the paywall review screenshot is added.

## Round 2 (2026-12-11)

Followed `BRIEF-asc-round2.md` with the `asc` CLI on the owner's Mac, from
`claude/pixelhand-integration` at `60c6c68`. Everything below was read back
after it was set. Nothing was submitted and no build was uploaded.

**1. State before.** Everything matched round 1, except two questions Apple
added to the age rating after round 1 ("Dating and relationships", "Shared
location"), which were unanswered.

**2. Version 1.0 metadata (en-US),** from the refreshed `StoreListing.md`:

| Field | Value |
| --- | --- |
| Name | Pixel Hand: Remote for Mac (unchanged) |
| Subtitle | Trackpad, screen & shortcuts |
| Keywords | the `StoreListing.md` set (99 bytes) |
| Promotional text | the `StoreListing.md` text (155) |
| Description | the `StoreListing.md` text (3880), line breaks kept |
| Copyright | © 2026 Mega Creations LLC |
| Support / marketing / privacy URLs | unchanged; all three return 200 |

`https://pixelhand.app/mac` (in the description and the review notes)
returns **404**. It has to serve the Mac download before submission.

**3. Age rating.** Every question None / No, including the two new ones
(set through the API: the CLI doesn't know them yet). Result: **4+**
(Brazil: L, self-rated). No age-rating override.

**4. App Privacy.** Unchanged and not republished. `PrivacyInfo.xcprivacy`
(iOS) still declares only Crash, Performance and Other Diagnostic Data, for
App Functionality, not linked, no tracking; the only third-party packages
are Sentry (both apps) and Sparkle (Mac).

**5. Subscriptions.** Both match `Subscription.md` §1: levels 1/2, $19.99 /
$2.99 US, en-US names and descriptions, group name "Pixel Hand Pro", a 2-week
free trial in all 175 territories, Family Sharing on, grace period 16 days
(all renewals, production and sandbox).

- Review note: the `Subscription.md` §5 text on both.
- Review screenshot: the demo-mode paywall
  (`iphone-17-pro-max/paywall-portrait.png`, 1320 × 2868) on both.
- State: **Ready to Submit** (both). Not submitted: they go in with the
  first build.

**6. App Review information.** Created: sign-in not required, the
`ReviewNotes.md` notes (3721 characters) with the Mac download link and the
demo video still marked as placeholders. Contact name, phone and email: left
empty for the owner to type.

**7. Screenshots** (store demo mode, `PH_DEMO_STORE=1`, Debug build of
`60c6c68`, freshly erased simulators, 9:41 status bar, light mode). Uploaded
to version 1.0, en-US:

| Set | Files (upload order) |
| --- | --- |
| iPhone 6.9" (`APP_IPHONE_67`, 1320 × 2868) | 01-trackpad, 02-screen, 03-now, 04-deck-pages, 05-type-panel, 06-palette, 07-macs (all portrait) |
| iPad 13" (`APP_IPAD_PRO_3GEN_129`) | 01-trackpad (L), 02-screen (P), 03-now (L), 04-deck-pages (P), 05-type-panel (L), 06-palette (L), 07-macs (L), 08-portrait (P) |

iPad 11" was skipped (optional; Apple scales the 13" set). No captions or
frames yet: these are the app's pixels only.

Files: `~/Developer/DeckHand-review-notes/store-screenshots/`. The raw test
output is in `iphone-17-pro-max/` and `ipad-pro-13-inch--m5-/`; what was
uploaded is in `upload/iphone-6.9/` and `upload/ipad-13/`.

How they were made, and what a code lane should fold in:

- The landscape iPad PNGs come out portrait-sized (2064 × 2752) with an
  EXIF/XMP orientation of 8. The upload copies were rotated 90°
  anticlockwise with `sips -r 270` and their `eXIf` and XMP chunks removed,
  giving 2752 × 2064 with no orientation tag.
- The first run showed the Pointer's first-run gesture tip ("Got it") on
  01, 02 and 07, and iOS's QuickPath keyboard intro over 05. The uploaded
  run used a local, uncommitted test change adding
  `-pixelhand.pointer.coachMarkSeen YES` to the launch arguments in
  `StoreScreenshotTests`, and set
  `DidShowContinuousPathIntroduction` to true in `com.apple.Preferences` and
  `com.apple.keyboard.preferences` on each simulator before the run. Both
  belong in the test and the `Screenshots.md` capture script.
- Still visible, for a code lane to fix and then re-shoot:
  - 04 (Pages): a "Reading Editor's menus…" banner that never finishes,
    because demo mode has no connection. On iPhone the floating Screen tile
    also covers part of the key grid.
  - 06 (palette): one "Try" suggestion is "Open Safari and make a new tab"
    (`AskModel.swift`), a real app name in a demo shot.
  - The paywall review shot ends at the purchase button; the renewal terms
    and links are below the fold at the default text size.

**8. Export compliance.** `DeckHandiOS/Info.plist`:
`ITSAppUsesNonExemptEncryption` = NO. `DeckHandMac/Info.plist` has no key,
which is correct per `ExportCompliance.md` (the Mac app never goes through
App Store Connect).

**9. Pricing and availability.** Free, all 175 territories, new territories
on. Re-checked in App Store Connect on 2026-12-12: Apple silicon Mac
availability **off**, Apple Vision Pro availability **on** (the page says
version 1.0 is "not compatible" until a build is attached), distribution
Public. Business (2026-12-12): Paid Apps and Free Apps agreements, bank
account, U.S. W-9 and Digital Services Act all **Active**.

## Still manual

1. ~~App Review contact~~ done 2026-12-12: copied, at the owner's request,
   from the owner's other apps (same name, email and phone as Distract).
2. **Mac download** at `https://pixelhand.app/mac` (release prep), then
   replace the two placeholders in the review notes: the download link and
   the **demo video**.
3. ~~Re-check Apple silicon Mac / Vision Pro~~ done 2026-12-12: Mac off,
   Vision Pro on.
4. **Screenshot fixes** above (menus banner, Safari suggestion, paywall
   disclosure), then re-shoot and replace; optional captions/frames.
5. ~~Paid Applications agreement~~ done: Active (bank, tax and DSA Active
   too), checked 2026-12-12.
6. ~~Sentry projects~~ done: DSNs are in `DeckHand/project.yml`.
7. **CloudKit schema**: run Debug builds of both apps signed into iCloud,
   then deploy the schema of `iCloud.com.widgetsflow.pixelhand` to
   Production before release (see `AppStoreConnectSetup.md` §6).
8. **Build and submission** (release prep): upload the build, attach it,
   submit the version together with both subscriptions.
