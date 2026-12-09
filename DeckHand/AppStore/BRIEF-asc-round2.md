# Brief: App Store Connect, round 2 (finish the store setup)

Owner request (2026-12-09): "set up the App Store for this app… subscriptions
and other stuff, and complete the basic info in App Store Connect."

Round 1 (2026-11-20, `AppStoreConnectStatus.md`) already created:
- the bundle IDs, the iCloud container and the app record;
- the free price in all territories, the categories, the 4+ age rating and
  the URLs;
- App Privacy, published;
- the "Pixel Hand Pro" group: yearly $19.99 and monthly $2.99, a 2-week
  trial, Family Sharing and a grace period.

This round finishes everything that can be done **before** a build is
submitted.

## Who
The App Store Connect steps run on the **owner's Mac**, where the `asc` CLI
and its API key live. Use the session that did round 1, or any local Claude
session in the DeckHand repo. **Never paste or print the API key, and never
read the `.p8`.** Use the existing `asc` auth only.

A cloud lane, `store-listing`, refreshes the copy and adds a screenshot demo
mode first. Its output is in this folder: `StoreListing.md`,
`Subscription.md`, `ReviewNotes.md` and `Screenshots.md`.

## Do (the owner's Mac, `asc` CLI)
1. **Read first:** `asc` state for app `6835622962` and group `22597533`.
   Note anything that differs from `AppStoreConnectStatus.md`.
2. **Version 1.0 metadata, en-US:**
   - the name, subtitle, keywords, promotional text and description from
     the refreshed `StoreListing.md`;
   - copyright "© 2026 Mega Creations LLC";
   - the support, marketing and privacy URLs, which are already set; check
     them.
3. **Age rating:** re-answer Apple's current questionnaire (the 2025 update
   added questions and the 13+/16+/18+ tiers). Pixel Hand has no
   user-generated content, no web browsing inside the app and no chat, so
   expect the lowest tier. Record the answers.
4. **App Privacy:** re-check it against the current app. It still collects
   only Sentry crash, performance and diagnostics data, not linked to the
   user, with no tracking. Deck habits ("Now") stay on the device, and
   synced text is never collected. Update and republish only if something
   changed.
5. **Subscriptions:**
   - Check that both products, the group's localisation, the prices, the
     trial, Family Sharing and the grace period match `Subscription.md` §1.
   - **Review screenshot:** capture the paywall from the build 38 (or later)
     simulator, using the demo mode described in `Screenshots.md`. Upload it
     to both subscriptions.
   - Add the subscription review notes from `Subscription.md` §5.
   - Do **not** submit the subscriptions yet. They go in with the first
     build that's submitted.
6. **App Review information:**
   - sign-in not required;
   - the notes from `ReviewNotes.md`, with the Mac download link and the demo
     video marked as placeholders until release prep;
   - the review contact fields: **ask the owner to type their name, phone and
     email themselves.** Don't fill them in from memory or the repo.
7. **Screenshots:** iPhone 6.9" and iPad 13" (required), plus iPad 11" if
   wanted.
   - Use the shot list in `Screenshots.md`, from the simulators in demo mode
     (`PH_DEMO_STORE=1`): a sample Mac picture, never the real Mac screen.
   - Upload them to the 1.0 version.
   - Save the files in `~/Developer/DeckHand-review-notes/store-screenshots/`
     and list them in the status file.
8. **Export compliance:** check that `ITSAppUsesNonExemptEncryption` matches
   `ExportCompliance.md` in both Info.plists.
9. **Pricing and availability:** free, all territories, as round 1 set it.
   Check that the Vision Pro and Apple-silicon Mac settings match the
   owner's earlier choice.
10. **Record** everything in `AppStoreConnectStatus.md` (a "Round 2" section)
    on `claude/pixelhand-integration`, docs only, and push.

## Owner only (never do these for the owner)
- The **Paid Applications agreement**: banking and tax. Never enter bank or
  tax details.
- The review contact name, phone and email.
- Uploading a build to TestFlight and App Store review: this is release prep,
  after the owner's final iPad testing.
