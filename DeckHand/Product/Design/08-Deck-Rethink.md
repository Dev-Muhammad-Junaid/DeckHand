# 08 · Deck rethink: shortcuts, Actions, Now page, layout

Approved by the owner on 2026-11-30 (`Integration/DECISIONS.md`). The visual
proposal with mockups is `rd-deck-rethink/index.html`, published at
https://claude.ai/artifact/PN8hPaS1TcmnhgUt6aP23g. Read both.

## 1. Diagnosis (from the code)

- `AppShortcutsSheet.importFromApp()` asks the Mac for every menu binding
  (`deck.requestAppMenuShortcuts`). `ControlSessionModel` passes the reply
  straight to `ShortcutStore.importBindings` → `DeckDocument.importChips`
  with **no filtering**. The Apple menu (Force Quit, Lock Screen, Log Out)
  and the app menu (Hide, Quit, Settings) land on every app's page.
- `DeckSuggestionRanker` (Deck › Suggest) already excludes most of these
  (`excluded`, `isExcluded`, `genericEditing`, `menuPrior`,
  `wellKnownCommands`), but import doesn't use it.
- Imported names keep the menu path ("Apple › Force Quit Claude"), shown
  as-is on keys and chips.
- `DeckDocument.chipBindings(for:)` returns curated + page keys in insertion
  order. The strip and the app's Deck pages show that unranked list (the
  owner's WhatsApp app page has 11 pages).

## 2. Shelves

| Shelf | Contents | Where |
|---|---|---|
| Mac | Lock Screen, Log Out, Force Quit (and Force Quit <app>), Settings…, Spotlight, Mission Control, Show Desktop, Sleep display | One Mac group: the last Deck page and the header ⋯ menu. Never on an app page or the strip |
| Essentials | At most 6 chips in the strip, 12 keys on the app's first Deck page | Ranked (§3) |
| More | Everything else imported or curated | "More…" chip → the Shortcuts sheet, grouped by menu, searchable; and the ⌘K palette |

A title + chord shared by 3+ apps' imports (⌘Q Quit, ⌘H Hide, ⌘, Settings,
⌘W Close) is generic: it goes to Mac (if a system action) or More.

## 3. Ranking (Core, pure, tested)

Score = usage (local presses per app per key, 14-day half-life; biggest
weight) + the app's own menu prior (not File, Edit, Window, Help) + the
known-useful list (reuse `DeckSuggestionRanker.wellKnownCommands`) + chord
difficulty (3+ modifiers small boost) − generic (shared across apps,
keyboard-covered editing like Copy, Paste, Undo). Pinned keys always come
first. Usage counts stay on the device (App Group defaults or the deck
store), never synced to the Mac, never in diagnostics.

## 4. Labels

Strip the menu path and the app's name ("Quit WhatsApp" → "Quit"). Show the
menu as a caption only when two keys on the same page would read the same.
A category glyph per key (tab, window, find, send, run, navigate, view,
share, edit) from the title and menu; never the same dotted placeholder on
every key. The chord stays, smaller, under the name.

## 5. Cleanup migration (one time, on first launch of the build)

For every app page: system keys move to the Mac group (deduplicated), keys
that rank below the top 12 move to More (they stay in the document, just
hidden from the page and strip), labels get shortened. Nothing is deleted;
a user-pinned or hand-made key never moves. Covered by `DeckMigration`
tests.

## 6. Actions (wave 2)

Built on `Action.sequence(steps:)`. A library of ready-made Actions for about
15 common apps (Chrome, Safari, Finder, WhatsApp, Slack, Claude, Mail,
Notes, Xcode, VS Code, Zoom, Spotify, Music, Messages, Terminal) and a few
Mac ones (Focus, Start a call), offered as suggestions on each app's page.
New step: `ask(prompt:)` shows a small text field on the device and types
the answer in the next step. An Action editor (reorder, delete, add a
step). Ask can create Actions from a sentence (reviewed before saving).
The ⌘K palette searches keys, Actions, menu commands and Mac keys and runs
one with a tap.

## 7. Now page (wave 2)

The Deck column's tabs become Now · Pages · Ask. Now's top row is the front
app's 6 essentials, Actions first. Its second row is habits (the app usually
opened next, Actions used often at this time of day) and Mac keys. Each
suggested key has a small reason line ("used 9× this week"). Any key can be
pinned so it stops moving. Learned on the device only.

## 8. Layout A + C

- No left or right sidebar button in the header.
- One thin edge handle per side (landscape iPad): tap or swipe in to open,
  swipe out to close; the same component on both sides.
- Tapping the Mac pill opens the left sidebar (Macs list). With 2+ Macs
  paired, a horizontal swipe on the pill switches to the previous/next Mac
  (haptic, the pill's name slides), with an accessibility action for the
  same. With one Mac, no swipe and no chevron.
- The header ⌘K button reads "✦ Ask" and opens the right column on the Ask
  tab with the field focused (opening the column if it is closed).
- Portrait (and iPhone) keep the bottom-right column button; no handles
  there.

## 9. Motion

- `LivePixel` (`Shared/PixelArt.swift`): the repeating `phaseAnimator`
  leaks into the dot's position when it appears inside a sliding sidebar or
  sheet. Animate only opacity and shadow (for example
  `.geometryGroup()` before the animator, or a `TimelineView`-driven
  opacity), and start breathing after the container settles.
- Surface switches (`PixelHandShell`, `.pixelDissolve`): a 0.16 s fade on
  every device. Keep the dissolve and power-on for onboarding, connected,
  pairing success and Pro unlocked.
