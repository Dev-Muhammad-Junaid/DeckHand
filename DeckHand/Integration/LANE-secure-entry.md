# Lane: secure entry for passwords (build 31 bug 1, P1 security)

Branch `claude/pixelhand-lane-secure-entry`, from
`origin/claude/pixelhand-integration` at `19f3a22` ("Record the owner's
build 31 decisions"). It implements the first bullet of `DECISIONS.md`,
"2026-11-29 — Owner testing build 31: decisions", and fixes `STATUS.md`,
"Owner testing (build 31)", bug 1 and the last point of bug 3 (Return while
unlocking).

**Protocol unchanged (17).** No bump: the Mac reports the existing
`TextReadability.secure` for the new secure fields, and keeps `.locked`
while the Mac is locked; the iPad treats **both** as secure entry. No
`project.yml`, Info.plist, entitlement, fixture or Loom change. Written in
a Linux container (Swift 6.2): Core built and tested here; the iPad's
`LiveTextSync` and `TypingTarget` are type-checked against stubs; the Mac
readers, `LiveTypingField`, `TypePanel`, the session model file and the UI
tests are parse-checked. **The Mac and iOS apps weren't compiled.**

## The bug

Unlocking the Mac from the iPad, the typed Mac password showed in the
iPad's Live field and in the iOS keyboard's suggestion bar, so iOS may have
learned it. The System Settings › Users & Groups password box showed typed
text in plain too. Safari's password field already said "Password field:
the text stays on the Mac", but the same thing was underneath it: Live's
blind field showed whatever was typed.

## Cause

1. **The iPad had no secure entry at all.** Blind Live (any field the Mac
   doesn't sync) keeps a local buffer of what was typed. That's how the
   keyboard's autocorrect and IME work, and it showed every character in
   plain. The field kept autocorrect and predictions on (`.default`),
   so the suggestion bar offered the typed text back, and the keyboard
   could learn it. `TextReadability.secure` only changed the placeholder
   text. Safari "worked" only in that its reason line was right.
2. **A locked Mac reported `.locked`, not a secure field.** `FocusTextSync`
   and `FocusTextObserver` send one `.locked` state while the Mac is locked
   (correctly reading nothing). The iPad treated `.locked` as an ordinary
   blind field, so the lock screen's password was typed into a plain,
   learning field.
3. **The Mac's classifier knew only roles.** `TextSyncPolicy.readability`
   checked `IsSecureEventInputEnabled()` and an `AXSecureTextField` role or
   subrole. It didn't know the lock screen (`loginwindow`), `SecurityAgent`
   and the Touch ID / password sheets, or System Settings. Users & Groups'
   password boxes live in a pane-extension process and don't always report
   a secure role. Secure event input isn't always on when Accessibility is
   asked (it comes on with focus, after the focus notification).
4. **The loupe's text readout skipped the secure input check.**
   `FocusReader` (protocol 16's `focusState.text`) read native text when the
   role and subrole weren't secure. It never asked `IsSecureEventInputEnabled()`,
   the owner process or the labels, so the same System Settings box could
   be read for the loupe.
5. **Return while unlocking** went through the "Send Return to …?" check,
   since `loginwindow` counts as a new front app.

## Fix

### Core (pure, tested here)

- **`System/SecureFieldPolicy.swift` (new):** `SecureFieldFacts` (lock,
  secure input, front app, the focused element's owner process, role,
  subrole, role description, labels: **never the value**), and
  `SecureFieldPolicy.isSecure` / `reason`. A field is secure when any of
  these is true:
  1. secure event input is on;
  2. the Mac is locked or off console;
  3. the field's owner or the front app is an auth process:
     - `loginwindow`;
     - `SecurityAgent`;
     - `coreautha` / CoreAuthUI (Touch ID and password sheets);
     - the account and keychain dialogs, `authorizationhost`,
       ScreenSaverEngine and `UserNotificationCenter`.

     Matched by bundle ID and by executable name.
  4. it's in System Settings or one of its pane extensions. Every text
     input there counts **except the search field**.
  5. `AXSecureTextField`, or a role, subrole or role description that
     names "secure" or "password" (macOS: "secure text field");
  6. its description, title, placeholder, identifier or help names a
     password, passcode, passphrase or PIN (PIN only as a whole word, so
     "Spinner" and "Pinned" don't count);
  7. it's a field of unknown type while the Mac is locked or a secure
     input session is on. Rules 1 and 2 already cover this; it's stated
     on its own so a later change to them can't drop it.
- **`System/TextSyncPolicy.swift`:** `readability(…)` takes the new facts
  (`ownerBundleID`, `ownerName`, `axRoleDescription`, `labels`; they
  default, so existing callers are unchanged). After `.locked` it runs
  `SecureFieldPolicy` before anything else, before the no-focus, web and
  terminal checks, so the lock screen with no focus, and Safari's
  password field, both read `.secure`.
- **`Input/SecureEntryPolicy.swift` (new), the iPad's rules:**
  - **`SecureEntryPolicy.isSecure(readability:lock:frontBundleID:frontApp:)`:**
    secure entry when any one of these holds, so a late or missing
    `textState` can never leave a password in plain:
    - the Mac's field is `.secure` or `.locked`;
    - the Mac reported itself locked or off console;
    - `loginwindow` or an auth prompt is in front.
  - **`returnSkipsConfirmation(lock:frontBundleID:frontApp:)`:** true
    while locked or at the lock screen.
  - **`SecureEntryTraits.secure`:** the trait set, below.
    `locksDownKeyboard` checks every switch.
  - **`SecureEntryBuffer`:** a count of dots and nothing else.
    `apply(rangeStart:rangeLength:replacement:)` gives the `TypingEdit` to
    send (Backspaces from the end, then the text, so the dots always match
    the Mac's field). A line break clears it.
  - `accessibilityValue(count:)` gives "Secure entry, N characters" (never
    the text). `placeholder` is "Password: dots only, nothing is kept".
- `Input/TextSyncReconciler.swift`: `readability` (the Mac's last
  `TextReadability`; read-only accessor).

### Mac

- **`FocusTextObserver.look`:** before any value is read, it gathers the
  focused element's owner (`AXUIElementGetPid` → `NSRunningApplication`:
  bundle ID and executable name), `AXRoleDescription`, and `AXDescription`
  / `AXTitle` / `AXPlaceholderValue` / `AXIdentifier` / `AXHelp`. It checks
  secure input again at that moment, and passes all of it to
  `readability`. Locked still sends `.locked`. Secure input on before the
  look still sends `.secure` without any Accessibility call.
- **`FocusReader.look` (the loupe):** text is read only when
  `SecureFieldPolicy` says the field isn't secure. That covers secure
  input, the owner process, the front app, System Settings, roles and
  labels.
- Edits, selections and caret moves were already refused for any
  unreadable state (`FocusTextSync`), and typed keys still reach the
  secure field as keys, so unlocking works as before.

### iPad

- **`TypingTarget`:** `macLockState` (the session writes it with
  `system.lockState`). `requiresSecureEntry(readability:)` and
  `returnSkipsConfirmation`. `noteField(_:)` remembers the last field Live
  heard about and the app it was in. Compose stops the Mac's text reads,
  so a password field stays secure in Compose until another app is in
  front. `.locked` isn't remembered, since the lock state covers it.
- **`LiveTextSync`:** publishes `readability` and notes it on the target.
- **`TypePanel`:**
  - `secureEntry` is passed to the field;
  - the placeholder falls back to `SecureEntryPolicy.placeholder`;
  - `guardReturn` lets Return straight through while
    `returnSkipsConfirmation`;
  - a secure Compose draft is cleared when the panel disappears.

  **No layout change.** The status display (badge, reason) is untouched for
  the other lane.
- **`LiveTypingField` / `LiveTypingTextView`, secure entry:**
  - `setSecureEntry(_:draft:)`, called first on every update. Turning it
    on or off empties the field: on, the blind buffer goes (Compose's draft
    shows as dots); off, the dots and Compose's draft go.
  - Traits from `SecureEntryTraits.secure`, then `reloadInputViews()`, then
    a resign-and-become first responder after the update pass, so the
    keyboard really switches into its secure mode.
  - **The text never enters the text view.** `shouldChangeTextIn` takes
    every change (`takeSecureChange`) and returns false:
    - Live sends it at once as a `TypingEdit`; a latched modifier still
      makes a chord;
    - Compose applies it to a private `secureDraft` and the model's draft,
      for Send;
    - either way the view's text is set to dots, with the caret at the
      end.

    `textViewDidChange` wipes anything that reached the view some other
    way (AutoFill, an input method). `showSynced` and `becameBlind` do
    nothing in secure entry, so a stale synced state racing the lock can't
    put the Mac's text in the field.
  - `isSynced` is false in secure entry.
  - **No undo:** `undoManager` returns an `UndoManager` with registration
    disabled.
  - **No copy:** `canPerformAction` allows only `paste(_:)`.
  - `accessibilityValue` is "Secure entry, N characters", which the UI walk
    reads.

## The `UITextInputTraits` and why

These are the settings applied in secure entry (`SecureEntryTraits.secure`).

| Trait | Value | Why |
|---|---|---|
| `isSecureTextEntry` | `true` | The keyboard's secure mode: no learning, no predictions, dictation off. A third-party keyboard is replaced by the system's. Screen capture and the app-switcher snapshot get dots. |
| `autocorrectionType` | `.no` | No corrections, and no typed word offered back in the suggestion bar. |
| `spellCheckingType` | `.no` | No underline or replacement menu holding the word. |
| `inlinePredictionType` | `.no` | iOS 17's inline completion. |
| `smartQuotesType`, `smartDashesType`, `smartInsertDeleteType` | `.no` | What's sent is exactly what was typed. |
| `autocapitalizationType` | `.none` | Same. |
| `textContentType` | `UITextContentType("")` | With `nil`, iOS guesses "password" for a secure field and may offer AutoFill from the **iPad's** keychain (and later offer to save). An empty content type turns that guess off. **`.password` is never used:** it would fill or save iPad credentials into the Mac. |
| `writingToolsBehavior` | `.none` (iOS 18) | Apple Intelligence's Writing Tools never see the field. |
| `mathExpressionCompletionType` | `.no` (iOS 18) | Math completion never suggests from it. |
| `allowsEditingTextAttributes` | `false` | No formatting menu. |
| Undo | none | Undo history would hold the text. |
| Copy / cut | refused | The clipboard (and Universal Clipboard) would carry it. |
| Plain text kept | none in Live; Compose until Send | Live holds a count. Compose's draft is cleared after Send, when secure entry ends and when the panel goes away. |

Belt and braces: the view itself only ever holds `•` characters. The
keyboard reads the document around the caret (`UITextInput`), so even if a
trait didn't take on some iOS version, all it could see or learn is dots.
`UITextView` doesn't reliably draw dots for `isSecureTextEntry` on its own;
the dots are drawn here, not left to UIKit.

## Every path the typed text takes (audit)

| Path | Before | Now |
|---|---|---|
| iPad Live field view (`UITextView.text`) | plain | dots only (`SecureEntryBuffer.display`) |
| Keyboard suggestion bar, autocorrect, learning | on | off (`isSecureTextEntry` and traits), and the document holds dots |
| AutoFill / password saving | possible guess | content type `""` |
| Undo stack | UIKit's | disabled manager |
| Copy / cut / share / look up / translate | allowed | refused (`canPerformAction`) |
| Compose draft (`TypePanelModel.draft`, memory only, never persisted) | plain until Send | still needed for Send; cleared after Send, on leaving secure entry and on panel close; shown as dots |
| `TrackpadSender.sendTypingEdit` / `typeText` → `input.typeText` over the authenticated Loom session | sent | sent (the only place it goes); nothing logged (`send` logs only an error's description) |
| `LiveTextSync` outbox / reconciler | n/a for blind | not used in secure entry (`isSynced` false) |
| Mac `InputHandler` → `TypingQueue` → `CGEvent` keys | typed | typed (that's the unlock); logs only byte counts (`Typing: dropped N B`) |
| Mac `FocusTextObserver` / `FocusTextSync` | read when role not secure | never read: `.secure` / `.locked` before any value |
| Mac `FocusReader` loupe text (`focusState.text`) | read when role not secure | never read when `SecureFieldPolicy` says secure |
| `os_log` (`DeckHandLog`) on both sides | no text (`TextSyncLog` tested) | unchanged; checked with grep: no log line interpolates typed text, drafts or edits. Settings › Export logs (`OSLogStore`) therefore can't carry it. |
| `print` | Mac `InputInjector` prints an **unknown** chord key in DEBUG builds only | unchanged. The iPad only sends chord letters that `KeyTable` knows, and a secure field's text never goes as a chord, so no typed character reaches it. |
| Sentry | no breadcrumbs added by the app; network breadcrumbs off; no screenshots, view hierarchy or replay | unchanged. Automatic touch breadcrumbs carry view classes and identifiers, not text. No attachments. |
| Ask history, deck keys ("Saved as a key"), intents | separate flows; the Type panel never feeds them | unchanged (checked with grep: no `typeText` key or Ask step is made from the panel's field) |
| Clipboard sync (`RemoteClipboard`, `MacClipboardSync`) | only explicit Paste / Mac copies | unchanged. The panel's text never touches a pasteboard (iPad copy refused; the Mac types keys, never pastes). |
| Accessibility value / UI tests | the text | "Secure entry, N characters" |

## Tests

- `swift test --package-path DeckHand/Core`: **1475 / 1475 pass** (269
  suites; 17 new in `SecureEntryTests.swift`).
  - `SecureFieldPolicyTests`:
    - `loginwindow` by front app, owner, executable name, with no focus,
      and with an unknown role;
    - locked and off console;
    - SecurityAgent over another app, and `coreautha`;
    - System Settings: the Users & Groups extension field, the main app,
      an unknown role, and the search field staying readable;
    - `AXSecureTextField` as role or subrole, the "secure text field"
      role description, a password subrole;
    - password, passcode, PIN and French labels; look-alike words don't
      count;
    - secure event input on, over a TextEdit area and with no focus;
    - unknown type: secure while locked or under secure input, and not
      otherwise;
    - Safari's password field: secure before it's web content; its
      ordinary fields stay `webOff`;
    - a normal TextEdit field stays `.yes`, with no reason.
  - `SecureEntryPolicyTests`:
    - secure for `.secure`, `.locked`, the lock state alone, `loginwindow`
      or SecurityAgent in front, and a stale `.yes` while locked;
    - not secure for `.yes`, `webOff`, `unsupported`, terminal and
      `noField`;
    - the traits lock the keyboard down, and the content type is `""`, not
      `nil`;
    - the buffer: dots only, each keystroke sent, Backspace, Return clears,
      a short range, clamping, an emoji is one dot;
    - the buffer holds one `Int` and no text;
    - Return goes straight through at the lock screen and while locked,
      but still asks for an ordinary app switch.
- `DeckHand/Scripts/linux-typecheck/run.sh`: passes. `TypingTarget.swift`
  is added to its default list, since `LiveTextSync` now uses it.
- `swiftc -parse` clean: `FocusTextObserver.swift`, `FocusReader.swift`,
  `LiveTypingField.swift`, `TypePanel.swift`,
  `ControlSessionModel+MacSystem.swift`, `PixelHandUITests.swift`.
- **UI walk `test31_SecureEntryWhenTargetSecure`**, only with
  `PH_QA_SECURE_FIELD=1` and a password field focused on the Mac (Safari
  `<input type=password>`, or the Users & Groups password sheet). It:
  1. opens Live and waits for the field's value to start "Secure entry";
  2. types `PhQa-s3cret`;
  3. asserts the value is exactly "Secure entry, 11 characters", and that
     no element in the app shows the text;
  4. asserts there's no Undo;
  5. deletes it on the Mac with Backspaces, and asserts "Secure entry, 0
     characters".

  The suggestion bar is outside the app's tree: check its screenshots by
  eye.

## Mac re-checks (report the macOS version)

1. **Lock screen:** lock the Mac (⌃⌘Q) with Live open. The iPad field is in
   secure entry (dots, "Mac is locked"). Type the password and Return: it
   unlocks, with **no "Send Return to …?"**. Console filter `Focus text`:
   no read lines while locked.
2. **System Settings › Users & Groups**, "Change password…" (or Add
   User): each password box reads `.secure` (iPad: dots, "Password field:
   the text stays on the Mac"). The sidebar search field still syncs.
3. **SecurityAgent:** run something that asks "… wants to make changes"
   (installing a package, unlocking a Settings pane). The prompt's
   password box is secure. **Touch ID sheet** (e.g. Safari AutoFill,
   `sudo` with `pam_tid`): its password fallback is secure.
4. **Safari** `<input type=password>`: secure, as before. An ordinary
   Safari field: "Web text is off for Safari".
5. **TextEdit:** still syncs (badge SYNC). Notes, Mail too.
6. **Loupe:** with the loupe on a System Settings password box, no text
   readout. On TextEdit, the readout as before.
7. If a System Settings field that **isn't** a password now reads secure
   (computer name, for example), that's the intended conservative rule:
   only the search field is exempt. Report it if the owner wants an
   exception list.

## iPad re-checks (iPad Air 11" M3, both orientations; then iPhone)

1. With any secure target above: the Live field shows **dots only**, one a
   character, and the placeholder says why.
2. **The suggestion bar shows no typed characters and no predictions**,
   and the keyboard has no dictation key. Type a made-up word several
   times in secure entry, then type its first letters in Notes on the
   iPad: it's **never suggested** (nothing learned).
3. **No AutoFill:** no "Passwords" or key icon in the bar, and no "Save
   password?" prompt afterwards. If iOS still shows the Passwords bar,
   report the iOS version. The empty content type is the documented way to
   turn the guess off, and it's the one item that can only be checked on a
   device.
4. Long-press or select-all in the field: no Copy or Cut. Shake: no "Undo
   Typing".
5. Backspace deletes one dot and one character on the Mac. Return in Live
   clears the dots.
6. **Compose** with a secure target: dots. Send types the password and
   empties the field. Switch to TextEdit on the Mac before sending: the
   draft is cleared, and the field is ordinary again.
7. Leave secure entry (unlock, or click into TextEdit): the field empties,
   autocorrect and predictions come back, and Live syncs TextEdit again.
8. A hardware keyboard: typing goes to the Mac; the field shows dots.
9. Run `test31_SecureEntryWhenTargetSecure` with `PH_QA_SECURE_FIELD=1`.
10. **The owner's advice stands:** change the Mac password, and reset the
    iPad keyboard dictionary (Settings › General › Transfer or Reset iPad ›
    Reset › Reset Keyboard Dictionary).

## Compile risks (most likely first)

1. **`LiveTypingField.swift`** (parse-checked only):
   - `override var accessibilityValue: String?` with get/set calling
     `super`;
   - `override func canPerformAction(_:withSender:)` with
     `#selector(paste(_:))`;
   - `UITextContentType(rawValue: "")`;
   - `inlinePredictionType` (iOS 17, the deployment target is 17.4);
   - `writingToolsBehavior` and `mathExpressionCompletionType` behind
     `#available(iOS 18.0, *)` (Xcode 16's SDK);
   - `NSRange` from `(text as NSString?)?.length`;
   - `SecureEntryBuffer` / `SecureEntryTraits` from PixelHandCore;
   - the `Switch` enum compared with `.off`.
2. **`FocusTextObserver.swift`**: `AXUIElementGetPid(element, &pid)` with
   `pid_t`; `NSRunningApplication(processIdentifier:)` off the main
   thread (documented as thread-safe); the new static helpers used from
   `look`.
3. **`FocusReader.swift`**: `import Carbon` for
   `IsSecureEventInputEnabled()` (as in `FocusTextObserver`);
   `SecureFieldFacts` init labels; `string(_:_:)` is the file's own
   helper.
4. **`TypePanel.swift`**: `secureEntry` read in `.onDisappear` and in the
   field's arguments; `SecureEntryPolicy.placeholder`.
5. **`TypingTarget.swift`** (type-checked): `@Observable` with a nested
   `FieldNote` struct property.

## Out-of-lane edits

- iOS interaction lane: `Keyboard/LiveTypingField.swift`,
  `Keyboard/TypePanel.swift` (secure flag, placeholder fallback, Return
  rule, clear on close; no layout change), `Keyboard/TypingTarget.swift`.
- Live sync lane: `Keyboard/LiveTextSync.swift` (publishes `readability`),
  Core `Input/TextSyncReconciler.swift` (one accessor),
  `System/TextSyncPolicy.swift` (`readability` parameters),
  Mac `FocusTextObserver.swift`.
- Mac system lane: `FocusReader.swift`,
  `Control/ControlSessionModel+MacSystem.swift` (one line).
- `PixelHandUITests.swift` (`test31`, after `test30`; header env line),
  `Scripts/linux-typecheck/run.sh` (one file).
- **Coordination with the Type panel status lane:** this lane adds no view
  and moves nothing. If that lane rewrites the field's placeholder or the
  reason line, keep the `secureEntry` fallback
  (`SecureEntryPolicy.placeholder`) and the `secure:` argument to
  `LiveTypingField`.

Lane: READY TO MERGE
