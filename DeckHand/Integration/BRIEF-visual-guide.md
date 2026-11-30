# Brief: the major visual guide pass (end-user usability, build 35+)

Owner request (2026-11-30): "one major visual guide test… screenshots… find
any gaps in usability, icons, actions, ease of use; all the features, from an
end user's point of view, could be easily accessed, learned and used…
especially for the iPad." It runs **after build 35** (live sync phases 2 and
3) is built, so it covers the finished feature set.

This is bigger than the earlier VISUAL-QA passes (builds 18–26). Those checked
findings one by one. This one walks the product as a **new user** and judges
the whole design: is it consistent, learnable, and is every feature reachable?

## Who does what
- **The Mac build session** captures the screenshots (simulators plus the
  Mac app) and writes the findings, since the screenshots live on the Mac.
  Publish a private gallery Artifact, as in build 26, and blur mirror
  pictures that show the Mac's screen.
- **A cloud lane, `design-audit`**, does the code side in parallel (see below)
  and doesn't need screenshots.
- The coordinator merges both reports into one finding list and starts fix
  lanes.

## Devices and states (screenshots)
- **iPad, the main focus:**
  - iPad Pro 13" and iPad Pro 11", landscape and portrait, full screen;
  - Split View ½ and ⅓, and a Stage Manager window at the smallest size;
  - iPad mini, portrait;
  - with and without a hardware keyboard (simulator: connect the hardware
    keyboard).
- **iPhone 17 Pro**, portrait and landscape, plus the smallest supported
  iPhone.
- **The Mac app:** the menu-bar panel, Settings (every tab), pairing, the
  permission prompts, the web-text confirmation (phase 2), the update UI,
  and the menu-bar icon in light and dark.
- **Every screen:** light and dark, Dynamic Type default and AX3 (iPad and
  iPhone), and Reduce Motion on (one pass). VoiceOver isn't a target
  (DECISIONS 2026-11-29), but colour must never be the only signal.
- **Free and Pro** (DeveloperUnlock off and on).

## Walk it as a new user
For each, record the screenshots, what a first-time user would understand,
and where they would get stuck.
1. First launch to onboarding to pairing a Mac, and the Mac's side of
   pairing and its permissions.
2. Home and shell: the header, the Mac pill, the edge handles, the dock, app
   search, Pointer · Screen · Deck, and the right column (Now · Pages · Ask).
3. Pointer: trackpad, scroll, gestures, the keyboard row, modifiers, the
   numpad, media keys.
4. Screen (mirror): zoom, the picture pointer (OR-16), PiP, the status line.
5. The Type panel:
   - Live and Compose, Sync, Blind and Secure, the header chip and its
     tap-to-explain;
   - the joystick, the space-bar caret, the loupe and its tap or drag
     (phase 3), "Allow web text" (phase 2), Accept ⇥, Send and +⏎;
   - moving and resizing the panel.
6. Deck:
   - Now (the reason lines, Pin), Pages, editing a key, the Mac group,
     "More…", the ⌘K palette;
   - Actions: the library, the editor, the Ask me step;
   - "Save as key" from Ask.
7. Ask: plan, run, steps, drafting an Action.
8. Send, Inbox and sharing: the clipboard, files, photos, Duo, a second device.
9. Multi-Mac: add a second Mac, switch Macs (pill swipe and sidebar), and the
   offline, in-use and update-needed states.
10. Settings, the subscription paywall, restore, Family Sharing copy,
    Diagnostics, About.
11. Widgets, Control Center controls, Shortcuts and App Intents, and the Lock
    Screen.
12. Errors and empty states: no Mac, Mac asleep or locked, no permission,
    lost network, a protocol mismatch ("Please update"), and an empty Deck.

## Judge against
- **Our own specs:** `Product/Design/06-Pixel-Identity.md`,
  `07-Polish-Spec.md`, `08-Deck-Rethink.md` and `02-Design-System.md`.
  Flag drift: tokens, glyphs, radii, type, spacing and motion.
- **Heuristics:**
  - discoverability (could a new user find it without being told?);
  - learnability (does it say what it does?);
  - consistency (the same action looks and behaves the same everywhere);
  - feedback (every tap answers within 100 ms);
  - error recovery;
  - touch targets ≥ 44 pt;
  - labels and icon meaning (does each glyph read without its label?);
  - the information hierarchy;
  - thumb reach on the iPad in landscape;
  - Apple HIG fit for iPadOS 26 (the pointer, keyboard shortcuts, the ⌘
    menu, multitasking sizes).
- **A feature reachability matrix:** every feature (from `ROADMAP` and the
  DECISIONS entries) against how a user discovers it, the taps from home, and
  whether it's taught in onboarding or has a hint, empty state or tooltip.
  Mark features that are **hidden** (gesture-only with no visible
  affordance) or **orphaned** (no entry point).

## Output
`DeckHand/Integration/VISUAL-GUIDE-build35.md`:
- a summary;
- the reachability matrix;
- findings `VG-001…`, each with a severity (P1 blocks use, P2 confusing or
  inconsistent, P3 polish), the area, device and orientation, the
  screenshot name, what's wrong from a user's point of view, and a proposed
  fix.

Plus the gallery Artifact link. End with the line `Visual guide: DONE (N
findings)`.

## The cloud `design-audit` lane (code side, runs in parallel)
- Find hard-coded colours, fonts, paddings, radii and animation durations
  that bypass `PixelHandTheme` tokens, and SF Symbols used where the pixel
  glyph set should be. List repeated "near duplicate" components that should
  share one.
- Check every user-facing string for tone and consistency (the same noun for
  the same thing) and for truncation risk at AX3.
- Check that every interactive element has a `ph.<area>.<name>` ID and a
  44 pt hit area.
- Build the feature inventory from code (entry points per feature) to feed
  the reachability matrix.
- Write `LANE-design-audit.md` with findings `DA-…`. Make only safe
  mechanical fixes (token substitutions) in the lane, with tests passing;
  propose everything else.
