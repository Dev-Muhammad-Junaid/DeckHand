# Lane: live text sync, Phase 2 — web and Electron text, per-app opt-in (live-sync-web)

Branch `claude/pixelhand-lane-live-sync-web`, from `origin/claude/pixelhand-integration`
at `ea307c9` (build 34). It builds Phase 2 of
`Product/Design/RD-live-sync-and-caret.md` (§1.1, §1.3, "Phase 2") as the
owner approved it (`DECISIONS.md` 2026-11-27, item 1) under the secure-entry
rules of 2026-11-29. The space-bar floating-cursor trackpad for blind fields
was already built (owner31-typepanel) and isn't touched.

**Protocol bump 17 → 18.** No `project.yml`, Info.plist, entitlement or Loom
change; new files are picked up by the folder sources (`DeckHandMac/WebText/`
is a new folder under the `DeckHandMac` group). Written in a Linux container
(Swift 6.2): Core built and tested here; `WebTextAccess`, `FocusTextSync`,
the Mac handlers, `DeviceAuthorizationManager`, `LiveTextSync`,
`QAFakeWebMac` and `TrackpadSender` are type-checked against stubs; the
Accessibility, AppKit, SwiftUI and UIKit files are parse-checked.
**The Mac and iOS apps were not compiled, and nothing here was measured on
a Mac**: the engine table below is what Apple's, WebKit's, Chromium's and
Electron's documented or widely relied-on behaviour says, with every
[measure] item in the Mac checklist.

## What each engine gives, and what this lane chose

| Engine | Reading | Writing | Why |
|---|---|---|---|
| **AppKit** (TextEdit, Notes…) | Unchanged (Phase 1). | Unchanged. | — |
| **WebKit `<input>` / `<textarea>`** (Safari, Mail, `WKWebView`) | **Control path**: `AXValue` + `AXSelectedTextRange` + `AXNumberOfCharacters`, read like a native field, used only when the element is a text role and value, length and selection agree. | Select, then type (Phase 1). `AXSelectedTextRange` where `AXUIElementIsAttributeSettable` says so [measure], else ←/→ from the caret it read, each step confirmed by a fresh read. | The simplest path; WebKit's AX tree is always on. |
| **WebKit `contenteditable`** (Gmail in Safari, Mail's body) | **Text markers**: `AXTextMarkerRangeForUIElement` (the field), `AXStringForTextMarkerRange` (its text), `AXSelectedTextMarkerRange` (on the element, else on its `AXWebArea`), and `AXTextMarkerRangeForUnorderedTextMarkers` from the field's start to the selection for UTF-16 offsets. The offsets count only when the field's text really has that prefix and that selected text there. Over 20 000 units: the caret's paragraph (`AXParagraphTextMarkerRangeForTextMarker`, offset by `AXLengthForTextMarkerRange`), typed at the caret. | Arrow keys from the marker caret (`canSetSelection = false`, `canEdit = true`), confirmed by reads (`TextSelectionPlacement`, Phase 1's build 29 fix). A text-marker selection is **never set**. | `contenteditable` indexes aren't stable; markers are what VoiceOver uses. Setting a marker selection would need building markers for an index, which isn't dependable across engines. Arrows in WebKit's editor move by character as on any Mac text. |
| **Electron** (Claude, Slack, VS Code, Discord, Notion) | `AXManualAccessibility` on the app element — **only for allowed apps, only while Live is open** — then the same two paths. VS Code's Monaco exposes a hidden `<textarea>` holding the lines near the caret: that is what shows. | `<textarea>` with a settable `AXSelectedTextRange` [measure]: select, then type. **Anything else (every `contenteditable` composer): mirrored read-only, typing at the Mac's caret** (`canEdit = false`). | Arrow keys aren't trusted in rich web editors: Slack's ↑ in an empty box edits your last message; Notion's arrows move between blocks. This is the brief's fallback: "blind typing for writes while still mirroring the text read-only". |
| **Chrome and Chromium browsers** (Chrome, Edge, Arc, Brave, Vivaldi, Opera, Chromium) | `unsupported`, "Google Chrome doesn't share its text". Not offered, can't be put on the list (even a tampered stored list is cleaned). | Keys only, as today. | Their tree needs `AXEnhancedUserInterface`, which is **never set** (window-manager side effects). |
| **Field caret not readable** (any web engine) | The text, with a stand-in caret at the end. | Read-only mirror, typing at the caret. | Never type at a guessed position (build 29 bug 9). |

**No private API.** Every web attribute is read by name through the public
`AXUIElementCopyAttributeValue` / `AXUIElementCopyParameterizedAttributeValue`;
no `dlsym`, no private symbol. `AXValue` is never set; `AXEnhancedUserInterface`
is never set.

### Typing at the Mac's caret (`canEdit == false`)

Core `TextSyncAtCaret.plan`: a change made on the iPad goes as keys at the
Mac's caret when it can: text typed at the caret, ⌫ for characters just
before it, ⌦ just after it, or typing over the Mac's own selection (typed
whole). Autocorrect of the word just before the caret becomes ⌫ × n and the
new word. Anything else (an edit elsewhere) can't be done without moving
the caret: the field shows the Mac's text again with the note "Here typing
goes in at the Mac's caret: move it with the arrows". A tap in the field
puts the field's caret back at the Mac's. The arrows, the joystick, Accept
⇥ and the key row work as keys, in the same ordered outbox. The reconciler
keeps the local echo while the Mac types (a raw flight whose base is the
expected text), settles when the Mac shows it, or adopts the Mac's text at
the raw timeout (its autocorrect, a dropped key). A typed Return goes
through the panel's Return guard.

## Protocol 18 (`Core/PROTOCOL.md`, history line 18)

- `TextReadability.webOff(app:)` → `webOff(app:bundleID:denied:)`. `bundleID`
  is what the remote may ask about (`nil` when the app can't be allowed);
  `denied` = a Don't Allow is remembered, so the iPad offers no Allow.
- `FocusedTextState` gains `engine` (`native`, `webKit`, `electron`). A
  readable state with `canEdit == false` is the read-only mirror
  (`typesAtCaret`).
- Remote → Mac: `system.allowTextReading(app:)` (a bundle ID).
- Mac → remote: `system.textReadingAnswer(answer: TextReadingAnswer)`:
  `asking`, `allowed`, `denied`, or `refused(reason:)` (`notInFront`,
  `unsupported`, `locked`, `busy`, `timedOut`), sent to every remote that
  asked about that app.
- `RemoteInputValidation`: `allowTextReading` needs a reverse-DNS bundle ID
  (letters, digits, `.`, `-`, `_`, a dot, ≤ 255 bytes); a `textReadingAnswer`
  from a remote is dropped.
- `LockPolicy`: `allowTextReading` is admitted while locked and answered
  `refused(locked)` (nothing is shown or decided while locked).
- `DisplayWakePolicy`: `allowTextReading` is a person action (the Mac's
  confirmation needs a lit screen).
- Fixtures: every fixture and `MANIFEST` re-recorded for `v: 18`; new
  `system.allowTextReading`, `system.textReadingAnswer` (+ `.allowed`,
  `.denied`, `.refused`), `system.textState.webOff.denied`,
  `system.textState.electron`, `system.textState.webKit`. 66 cases.
- **Old peers:** a 17 and an 18 can't decode each other's envelopes, so
  `PeerCompatibility` says "Please update Pixel Hand on your Mac/iPad"
  before dialling (tested). There's no half-working mix.

## Core (pure, tested here)

- `Models/TextReadingRequest.swift`: `TextReadingRefusal`, `TextReadingOutcome`,
  `TextReadingAnswer`.
- `System/WebTextPolicy.swift`:
  - `WebTextPolicy`: `isValidBundleID`, `canAllow` (never Chromium,
    terminals, auth processes, System Settings), `isElectron` (bundled
    framework or a known bundle ID), `engine`, `writeAccess` (the table
    above), `decide` (the Mac's answer to a request: locked → unsupported →
    remembered → only the app whose web text is off now → one confirmation
    at a time (`join` for the same app, `busy` for another) → ask);
  - `WebTextAllowList`: off by default, allowed and denied both remembered,
    Remove forgets; unallowable entries are never recorded or loaded;
    names trimmed and capped; 200 apps at most; JSON in `UserDefaults`
    (`privacy.webTextAllowList`), holding bundle ID, name, decision and
    date only;
  - `ManualAccessibilityClaims`: on for the first holder, off after the
    last, only where Pixel Hand turned it on;
  - `WebTextPromptCopy`: the Mac's confirmation and Settings words.
- `System/TextSyncPolicy.swift`: `readability(…, webText:isElectron:isEditable:)`.
  Order: locked → `SecureFieldPolicy` (secure input, auth apps, System
  Settings, secure roles, password labels) → an Electron app that isn't
  allowed reads `webOff` even with no focused element → no focus → secure
  role → terminal → web: Chromium `unsupported`, not allowed `webOff`,
  allowed: text roles and editable elements `.yes`, others `.noField` →
  native as before. `TextRevisionTracker.Reading` carries `engine`.
  `TextSyncLog` gains `describe(TextReadingAnswer)` and `describeWebRead`
  (outcomes, engines and sizes only).
- `Input/TextSyncAtCaret.swift`: `TextSyncAtCaret.plan`; `TextEngineLimits`
  (the status's plain-words note: "Slack's text, allowed on your Mac. Here
  typing goes in at the Mac's caret: move it with the arrows or the
  joystick. Tapping elsewhere in the field doesn't move it." / "…the Mac
  moves its caret with arrow keys here, so a tap far away takes a moment.").
- `Input/TextSyncReconciler.swift`: the at-caret mode (above); badge
  SENDING while keys at the caret are out; `TextSyncNote.typeAtCaret`.
- `Input/WebTextAllowFlow.swift`: the iPad's Allow flow and its words
  (offer, waiting "Check your Mac to allow Claude.", answers, no answer in
  8 s / 70 s, answers fade after 6 s, Allow again where it can help).
- `Input/TypeStatusChip.swift`: `engineNote` appended to the Sync /
  Sending explanation.

## Mac

- **`WebText/WebTextAccess.swift`** (new, main actor, type-checked): the
  allow list (`UserDefaults`), requests (`WebTextPolicy.decide`), the one
  confirmation at a time with a 60 s expiry (not remembered), answers to
  every remote that asked, Allow / Don't Allow / Remove / Allow-again. A
  change to the list makes text sync read again at once, and Remove or
  Don't Allow releases the app's `AXManualAccessibility` claim — **turning
  an app off stops reading it immediately** (the iPad goes blind on the
  next state).
- **`WebText/WebTextPrompter.swift`** (new, parse-checked): the confirmation
  as a notification, the way pairing asks: title "Show Claude's text on
  “iPad Air”?", body naming who asks, that password fields stay hidden and
  where to change it; **Allow / Don't Allow** actions; the app's icon as an
  attachment. Its category is registered with pairing's; pairing's
  notification delegate hands this category's actions over
  (`DeviceAuthorizationManager`, a few lines).
- **`WebText/WebTextViews.swift`** (new, parse-checked):
  `WebTextRequestRow` at the top of the menu-bar panel while asking (icon,
  words, Don't Allow / Allow; `ph.mac.webText.*`); `MacSettingsView` ›
  **Privacy** › "Show text from web apps" (each allowed app's icon, name and
  **Remove**; a "Not allowed" section with Allow and Remove).
- `MacHostApp.swift`: the `Settings` scene shows `MacSettingsView` (it was
  `EmptyView`). `MacMenuBarView.swift`: the request row, and a **Settings**
  button (`SettingsLink`) in the footer. `DeckHandAppDelegate.swift`: a
  waiting web-text request counts on the menu-bar icon like a pairing
  request; `WebTextPrompter.start()`; `ManualAccessibility.resetLeftovers()`.
- **`ManualAccessibility.swift`** (new, parse-checked): one registry for
  `AXManualAccessibility` shared by the focus reader (`.focusGeometry`) and
  text sync (`.liveText`), lock-protected, 0.1 s AX timeouts, over Core's
  claims. Crash safety (`RD` §5): bundle IDs it turned on are kept in
  `UserDefaults` until turned off; the next launch turns them off.
- `FocusTextObserver.swift`: `Front.isElectron`; `read(…, allowList:)`; the
  allowed Electron app is claimed (`.liveText`) before the look; web
  ancestry, `isEditable` and the permission go to `readability` before any
  value is read; allowed web fields go to `lookWeb`, and a secure input that
  came on during the read drops it; `span` answers from the last marker
  reading (`AXStringForRange` doesn't work on a `contenteditable`). AX
  helpers lost `private` so the extension can use them.
- **`FocusTextObserver+Web.swift`** (new, parse-checked): the control and
  marker paths above.
- `FocusTextSync.swift`: hands the allow list to every read;
  `currentReadability` (a request may only name the app whose web text is
  off now); `webTextListChanged()`; releases every `.liveText` claim when
  the last remote stops wanting text; forwards disconnects to
  `WebTextAccess`; `front()` fills `isElectron`.
- `Handlers/SystemHandler.swift`: `allowTextReading` → `WebTextAccess`.
- `FocusReader.swift` (the loupe's reader, **minimal**): its own
  `AXManualAccessibility` bookkeeping is replaced by the shared registry
  (`claim(.focusGeometry…)` / `releaseAll(.focusGeometry)`), so neither the
  loupe nor Live turns it off under the other. Its behaviour is otherwise
  unchanged: it still enables the tree for any Electron app while a loupe
  or Live watches (OT-12's geometry) and never reads web text for the
  loupe's readout.

## iPad

- `Keyboard/LiveTextSync.swift`: `receive(TextReadingAnswer)`,
  `allowWebText()`, published `webAllow` (the offer) and `engineFacts`; the
  flow's deadlines join the reconciler's; at-caret text with a Return goes
  through the panel's Return guard.
- `Keyboard/TypePanel.swift`: the status's explanation popover shows the
  offer under the reason: "Web text is off for Claude" + **Allow**
  (`ph.type.webText.allow`), then "Check your Mac to allow Claude." with a
  spinner, then the answer (`ph.type.webText.detail`). A remembered Don't
  Allow says where to change it, with no button. The Sync explanation adds
  the engine's limit (`TextEngineLimits`), and the pointer tooltip (`.help`)
  carries the same words.
- `Control/ControlSessionModel+MacSystem.swift`: routes `textReadingAnswer`.
- `TrackpadSender.swift`: `sendAllowTextReading(_:)`.
- An allowed web field is a synced field: Sync chip, MAC WINS, anchored
  edits (WebKit) or typing at the caret (Electron `contenteditable`).
- **`Keyboard/QAFakeWebMac.swift`** (new, walks only): `-qa.fakeWebText
  allow|deny` fakes the Mac's side (see the walk). Never on otherwise; the
  real Mac's secure and locked states always stand.

## Safety (unchanged rules, re-checked)

- Secure first inside an allowed app: `AXSecureTextField` (role or
  subrole), secure role descriptions, password labels, `IsSecureEventInputEnabled`
  (checked before any AX call, again before the readability decision and
  again after a web read), the lock screen and auth prompts, System
  Settings: all `.secure`, before the allow list is even consulted. Tests:
  `WebReadabilityTests.secureStillWins`.
- Locked Mac: `.locked`, nothing read; `allowTextReading` answered
  `refused(locked)`.
- Text goes over the authenticated session only while Live is open
  (`wantsText`), as Phase 1.
- Never logged, never in Sentry or diagnostics: log lines name outcomes,
  engines, paths and sizes — no text, no app name, no bundle ID
  (`WebTextLogTests`, extending `TextSyncLogTests`). The allow list stores
  bundle IDs, names, decisions and dates only (tested). Sentry gets no new
  breadcrumbs or attachments. The Mac's notification is local.

## Tests

- `swift test --package-path DeckHand/Core`: **1753 / 1753 pass** (322
  suites; 1704 before, 49 new in `LiveSyncWebTests.swift`):
  `WebTextPolicyTests` (bundle IDs, which apps can be allowed, Electron,
  write access table, the Mac's decision), `WebTextAllowListTests`
  (remember, refuse unallowable, sorting and names, storage and tampering,
  the cap), `WebReadabilityTests` (off by default, Electron with no tree,
  allowed roles, Chrome, secure inside an allowed app, native unchanged,
  `allowableApp`), `ManualAccessibilityClaimsTests`,
  `WebTextAllowFlowTests` (offer, remembered deny, allowed, outcomes, no
  answer, another app), `TextSyncAtCaretTests`, `WebReconcilerTests` (syncs,
  typing at the caret, Backspace, edit elsewhere, tap snaps back, keys
  behind text, the Mac's autocorrect, WebKit anchored edits, WebKit MAC
  WINS, turned off → blind), `TextEngineLimitsTests`, `WebTextGateTests`
  (lock, validation, display wake, version 18 and "Please update"),
  `WebTextLogTests`, `WebTextPromptCopyTests`. `ProtocolContractTests` (66
  cases) and the existing live-sync and secure-entry tests updated for the
  new `webOff` shape.
- `DeckHand/Scripts/linux-typecheck/run.sh`: **Build complete**. It now also
  checks `DeckHandMac/WebText/WebTextAccess.swift` and
  `DeckHandiOS/Keyboard/QAFakeWebMac.swift` (stubs: `ManualAccessibility`,
  `WebTextPrompter`, `FocusTextObserver.Front.isElectron` and
  `read(…allowList:)`, `UNNotificationContent.categoryIdentifier`).
- `swiftc -parse` clean: `FocusTextObserver.swift`,
  `FocusTextObserver+Web.swift`, `ManualAccessibility.swift`,
  `FocusReader.swift`, `WebText/WebTextPrompter.swift`,
  `WebText/WebTextViews.swift`, `MacMenuBarView.swift`, `MacHostApp.swift`,
  `DeckHandAppDelegate.swift`, `TypePanel.swift`,
  `ControlSessionModel+MacSystem.swift`, `PixelHandUITests.swift`.
- **UI walk `test60_WebTextAllowFlow`**, only with `PH_QA_WEB_TEXT=1` (or
  `deny`); any app in front on the Mac; the real Mac's list is untouched
  and nothing is typed on the Mac after Allow:
  1. Live: the status's value says "Web text is off for Claude";
  2. tap the status: the explanation and **Allow**; tap Allow: "Check your
     Mac…";
  3. allowed: the status reaches "In sync with the Mac", the field reads
     "Hello from Claude", the explanation names "typing goes in at the
     Mac's caret"; a tap mid-text, then "!": the field reads "Hello from
     Claude!" (typed at the caret, not at the tap);
  4. `deny`: "Not allowed on your Mac", no Allow.
  Typing in the blind field before Allow would reach the real Mac, so the
  walk doesn't.

## Mac by-hand checklist (report the macOS version and app versions)

Start with Live open on the iPad and Console filtered on `Focus text` and
`Web text`. Before each app: Mac › Settings › Privacy shows the lists.

1. **Safari `<input>`** (any search box) and **`<textarea>`** (e.g. a
   comment box): Live says Blind, "Web text is off for Safari". Tap the
   status → **Allow** → the Mac shows the notification and the panel row
   with Safari's icon → Allow. Within a second the iPad shows the field's
   text, badge Sync. Type on the iPad, tap mid-text, type: lands where
   tapped. With Accessibility Inspector, note whether `AXSelectedTextRange`
   is settable [measure]; if not, the caret should still land (arrows).
   Console: no "caret not placed".
2. **Safari `contenteditable`** (Gmail compose in Safari, or any rich editor
   page): text shows (markers path); typing at the end and mid-text lands
   (arrows from the marker caret); select a word on the iPad and type over
   it. Note the latency and whether paragraph breaks show as new lines
   [measure].
3. **Claude desktop** (composer): Allow → the composer's text shows; the
   status explanation says typing goes in at the Mac's caret. Type, ⌫,
   Accept ⇥, joystick ←/→: all land at Claude's caret; a tap mid-text puts
   the field's caret back. Confirm VS Code-style prompts don't appear, and
   that Claude's window still moves and resizes normally (no
   `AXEnhancedUserInterface`).
4. **Slack** (message box): as Claude. ↑ is never sent by the field itself
   (only by your own arrow key). Empty composer: typing works.
5. **VS Code**: Allow → the editor shows the lines near the caret (Monaco's
   textarea) [measure: VS Code may offer its screen-reader mode, OT-12];
   typing lands at the caret; arrow keys move the caret as in the editor.
6. **Chrome stays unsupported**: Chrome in front: "Google Chrome doesn't
   share its text", no Allow offered. (A crafted `allowTextReading` for
   Chrome is answered `refused(unsupported)` and never shown.)
7. **A password field in Safari stays secure** after Safari is allowed:
   `<input type=password>` → dots on the iPad, "Password field: the text
   stays on the Mac"; nothing read (no web read lines).
8. **Turning an app off stops reading immediately**: with Claude's text
   showing, Mac › Settings › Privacy › Remove Claude → the iPad goes Blind
   with "Web text is off for Claude" at once, and Allow is offered again.
   Then **Don't Allow** from a fresh request → the iPad says "Not allowed on
   your Mac…" with no button; Settings lists Claude under "Not allowed";
   its Allow there brings the text back.
9. **`AXManualAccessibility`**: close Live (and the loupe): Console shows
   "AXManualAccessibility off for pid …" for the allowed Electron app.
   With only the loupe open, Claude's tree is still turned on for geometry
   (as before) but no web text is read. Kill Pixel Hand while Live shows
   Claude, relaunch: "left on by an earlier run, off for pid …".
10. **Timeout and busy**: ask from the iPad and don't answer for 60 s: the
    iPad says "Nobody answered on your Mac. Try again."; nothing remembered.
    Ask about Claude, leave the Mac's confirmation up, bring Slack to the
    front and ask about Slack: "Your Mac is already asking about another
    app." (Only the app in front can be asked about at all.)
11. **Locked**: lock the Mac, tap Allow on a stale card: "Unlock your Mac
    first."; nothing shows on the lock screen.
12. **CPU** [measure]: Claude's composer with a long draft, Live open,
    typing for a minute: Pixel Hand stays under ~5 % (the marker path reads
    the whole field ≤ 20 000 units, up to 30 times a second).
13. **Old peers**: an iPad on build 34 (protocol 17) sees "Please update
    Pixel Hand on your Mac" and doesn't connect.

## iPad checks

1. The Allow popover fits portrait and landscape on the iPad Air 11" and
   on the iPhone (compact popover); the spinner and words don't truncate.
2. Synced web field: Sync / Sending / Mac wins as for TextEdit; the tooltip
   (pointer hover) shows the engine note.
3. Run `test60` with `PH_QA_WEB_TEXT=1`, then with `deny`.

## Compile risks (most likely first)

1. **`FocusTextObserver+Web.swift`** (parse only): `[fieldStart, selStart]
   as CFArray` with two `CFTypeRef`s; `AXUIElementCopyParameterizedAttributeValue`
   with a `CFTypeRef` parameter (the element itself for
   `AXTextMarkerRangeForUIElement`); `Self.element(…)` / `self.element(…)`
   inside static functions whose parameter is also named `element`;
   `text[0..<start].elementsEqual(beforeText.utf16)`; the `Reading`
   memberwise init with `selectionKnown:`; the tuple-typed `lastWebText`
   stored property on an `@unchecked Sendable` class, set from an extension
   in another file.
2. **`FocusTextObserver.swift`**: `element.map(Self.isWebEditable)` (a static
   method reference); the activation observer's `Front(…, isElectron:)`;
   helpers now `static` (internal) instead of `private static`.
3. **`ManualAccessibility.swift`**: `NSRunningApplication.runningApplications(withBundleIdentifier:)`;
   `kCFBooleanTrue`/`kCFBooleanFalse` as `CFTypeRef`; `AXError.rawValue` in
   logs.
4. **`WebTextPrompter.swift`**: `nonisolated static` constants on a
   `@MainActor` class; `UNNotificationAttachment(identifier:url:options:)`
   (throws; `try?`); `NSBitmapImageRep(data:)?.representation(using: .png,
   properties: [:])`.
5. **`WebTextViews.swift` / `MacMenuBarView.swift`**: `SettingsLink { Text }`
   (macOS 14) with `.buttonStyle(.macSecondary)` and a
   `simultaneousGesture` to activate the app (an accessory app's Settings
   window can open behind others otherwise: if it does, call
   `NSApp.activate()` in `WebTextSettingsView.onAppear` too);
   `Form { Section { … } header: { … } }.formStyle(.grouped)`;
   `ForEach(access.list.allowed)` (`Entry: Identifiable`).
6. **`WebTextAccess.swift`** (type-checked against stubs): the real
   `LoomConnectionHandle.peer.name` (as `MacTransferService` uses it);
   `let name: String = if case let .webOff(app, _, _) = current { app } else { bundleID }`.
7. **`TypePanel.swift`**: `.buttonStyle(.borderedProminent).tint(…)` and
   `ProgressView().controlSize(.small)` inside the popover's `VStack`;
   `liveSync?.webAllow` read in the popover closure.
8. **`DeviceAuthorizationManager.swift`**: the early `return` after
   `completionHandler()` in the nonisolated delegate method.

## Out-of-lane edits

- Mac system lane: `FocusReader.swift` (the `AXManualAccessibility` lines
  only, see above), `Handlers/SystemHandler.swift` (one case),
  `DeckHandAppDelegate.swift` (icon count, two launch calls),
  `MacHostApp.swift` (the Settings scene), `MacMenuBarView.swift` (the
  request row, the Settings button).
- Pairing lane: `DeviceAuthorizationManager.swift` (the category set and
  the hand-over of this category's actions).
- Core shared: `System/LockPolicy.swift`, `System/DisplayWakePolicy.swift`,
  `Input/RemoteInputValidation.swift`, `Protocol/SystemMessage.swift`,
  `Protocol/PixelHandProtocol.swift`, `Core/PROTOCOL.md`, the fixtures.
- iOS interaction lane: `TrackpadSender.swift`, `Keyboard/TypePanel.swift`
  (the popover's content, the chip's engine note).
- `Scripts/linux-typecheck/Stubs.swift` and `run.sh`;
  `PixelHandUITests.swift` (`test60` and `dismissPopover()` after `test59`;
  the header's env line).

## Coordination

- **`live-sync-loupe`** (loupe tap/drag): this lane didn't touch the
  loupe's view, its geometry or the mirror. The only shared file is
  `FocusReader.swift`, where `enableElectronAccessibilityIfNeeded` and
  `endWatch` now call `ManualAccessibility`; if that lane edits those two
  functions, keep the shared calls.
- **Protocol:** this lane takes **18**. A lane that also bumped rebases,
  takes 19 and re-records (`PROTOCOL.md`, "Changing the protocol").

## Behaviour notes

- The loupe's one-line readout (`focusState.text`) still never shows web
  text, allowed or not; only the Live field does.
- The Mac's confirmation is one at a time; a second iPad asking about the
  same app joins it and hears the same answer.
- Allow and Don't Allow are remembered per app on this Mac, for every
  paired iPad and iPhone; Remove in Settings forgets either.

Lane: READY TO MERGE
