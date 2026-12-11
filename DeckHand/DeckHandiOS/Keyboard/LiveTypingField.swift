//
//  LiveTypingField.swift
//  DeckHandiOS
//
//  The Type panel's text field (owner testing, build 24, OT-3). One
//  `UITextView` serves both modes, so switching Live ⇄ Compose never hands
//  the keyboard to another view (and never drops it, OT-2):
//
//  Live: every committed change is typed on the Mac. It keeps a small
//  local buffer so the system keyboard works fully: autocorrect, QuickPath,
//  dictation, and the input methods that compose text (Chinese, Japanese,
//  Korean, …). Nothing is sent while the input method is composing (marked
//  text); when the text is committed, Core's `TypingEdit` diffs it against
//  the last commit and the Mac replays it as Backspaces plus text at its
//  own cursor. Build 31 (bug 5): the caret is free inside what was typed
//  here (`BlindCaretBuffer`): the panel's arrows, the joystick, a
//  space-bar drag (sent to the Mac as arrows, like the joystick) and taps
//  move it, and edits are replayed relative to the Mac's caret; a move it
//  can't follow starts the field fresh. Hardware keyboards: arrows, Escape, Tab, Home/End, Page
//  Up/Down, Forward Delete and any ⌘ / ⌃ chord go to the Mac as key
//  presses instead of editing the local buffer. Backspace in an empty field
//  still deletes on the Mac.
//
//  Synced Live (protocol 17, live text sync Phase 1): when the Mac can read
//  its focused field (native, non-secure; `LiveTextSync`), the field shows
//  the Mac's text, a window around the caret, with the caret at the Mac's
//  selection. Edits go out as anchored range edits with local echo, one in
//  flight (Core's `TextSyncReconciler`); the caret is free: taps, the
//  keyboard's space-bar trackpad and the selection handles move the Mac's
//  caret too (`textSelect`). Without the keyboard (hidden, the numpad's
//  line, the joystick driving) the field marks the Mac's caret and
//  selection itself (`SyncedCaretMark`, build 31 bug 5). Keyboard (owner decision 2): autocorrect and
//  predictions on, smart quotes and dashes off, the spell-check underline
//  off, and no local undo: undo (shake, three-finger swipe, ⌘Z) goes to the
//  Mac. Nothing goes while an input method composes. When the field can't
//  be read, it falls back to the blind buffer above; the header chip says
//  why (build 31 bug 2: never over the field).
//
//  Secure entry (build 31 bug 1, P1): when the Mac's target is secure (a
//  password field, the lock screen, an auth prompt, System Settings;
//  Core's `SecureEntryPolicy`), Live and Compose show dots only. The
//  keyboard is locked down (`SecureEntryTraits`: secure text entry, no
//  autocorrect, spell check, predictions, smart punctuation, Writing Tools
//  or AutoFill guess), the text never enters the text view (each change is
//  taken in `shouldChangeTextIn` and the view shows dots), Live keeps a
//  count and no text, there's no undo and no copy, and leaving secure
//  entry clears the field and Compose's draft.
//
//  Compose: an ordinary local field (caret, selection, paste, dictation),
//  up to a few lines. Return sends (the keyboard's key reads "Send");
//  ⇧Return adds a line. Nothing reaches the Mac until Send.
//
//  Focus is driven from outside: the field takes the keyboard when
//  `wantsFocus` is on and `focusRequest` changes, and gives it up when
//  `wantsFocus` goes off (the Numpad tab, the panel closing).
//

import os
import SwiftUI
import UIKit

struct LiveTypingField: UIViewRepresentable {
    var mode: TypeMode = .live
    var placeholder: String
    /// Modifiers latched in the key row: the next typed letter goes as a
    /// chord with them (⌘ + C), and they're used up.
    var latchedModifiers: [KeyModifier]
    /// Compose's draft, kept by the panel's model.
    var draft: Binding<String>? = nil
    var wantsFocus = true
    var focusRequest = 0
    /// Lines Compose may grow to before it scrolls.
    var composeLines = 2
    /// Take the height the parent proposes (the Type panel's field fills
    /// its band, OT-11) instead of sizing to the text; scrolls past it.
    var fillsHeight = false
    /// Blind Live: what to send so the Mac follows the field (arrows,
    /// Backspaces and text, in order; build 31 bug 5).
    var onBlindSteps: ([BlindTypingStep]) -> Void
    var onKey: (RemoteKey, [KeyModifier]) -> Void
    var onChord: ([String]) -> Void
    var onModifiersUsed: () -> Void
    /// Compose: Return (or ⌘Return) asked to send.
    var onSubmit: () -> Void = {}
    /// The field took focus (a tap while the numpad shows, OT-7).
    var onFocus: () -> Void = {}
    /// Live text sync: the Mac's text, when it can be read (`nil` in the
    /// classic layout: always blind).
    var sync: LiveTextSync? = nil
    /// The Mac's target is secure: dots only, nothing kept or learned
    /// (build 31 bug 1).
    var secure = false
    /// Lets the panel tell the field about keys it sent (blind Live's
    /// caret follows them).
    var relay: LiveFieldRelay? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastFocusRequest = -1
        var lastMode: TypeMode?
    }

    func makeUIView(context: Context) -> LiveTypingTextView {
        let view = LiveTypingTextView()
        view.accessibilityIdentifier = "ph.type.field"
        apply(to: view, context: context)
        return view
    }

    func updateUIView(_ view: LiveTypingTextView, context: Context) {
        apply(to: view, context: context)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LiveTypingTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        if fillsHeight, let height = proposal.height, height.isFinite, height > 0 {
            let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            uiView.isScrollEnabled = fitted > height + 0.5
            return CGSize(width: width, height: height)
        }
        let lineHeight = uiView.font?.lineHeight ?? 20
        let lines = mode == .compose ? CGFloat(max(1, composeLines)) : 1
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let maxHeight = lineHeight * lines + uiView.textContainerInset.top + uiView.textContainerInset.bottom
        let minHeight = lineHeight + uiView.textContainerInset.top + uiView.textContainerInset.bottom
        uiView.isScrollEnabled = fitted > maxHeight + 0.5
        return CGSize(width: width, height: min(max(fitted, minHeight), maxHeight).rounded(.up))
    }

    private func apply(to view: LiveTypingTextView, context: Context) {
        view.placeholder = placeholder
        view.latchedModifiers = latchedModifiers
        view.onBlindSteps = onBlindSteps
        relay?.field = view
        view.onKey = onKey
        view.onChord = onChord
        view.onModifiersUsed = onModifiersUsed
        view.onSubmit = onSubmit
        view.onFocus = onFocus
        view.onDraftChange = { text in draft?.wrappedValue = text }
        if view.sync !== sync {
            view.sync = sync
        }
        if mode == .live { sync?.display = view }

        // Secure entry first, so a mode switch below already shows dots.
        view.setSecureEntry(secure, draft: draft?.wrappedValue ?? "")

        if context.coordinator.lastMode != mode {
            context.coordinator.lastMode = mode
            view.setMode(mode, draft: draft?.wrappedValue ?? "")
        } else if mode == .compose, let draft, view.secureEntry {
            // Send cleared the draft, or the numpad added to it: dots.
            view.secureDraftChanged(draft.wrappedValue)
        } else if mode == .compose, let draft, view.text != draft.wrappedValue, view.markedTextRange == nil {
            // The model changed the draft (Send cleared it, Paste or the
            // numpad added to it).
            view.text = draft.wrappedValue
            view.refreshPlaceholder()
        }

        view.syncStateChanged()
        view.refreshCaretMark()

        if wantsFocus {
            if context.coordinator.lastFocusRequest != focusRequest {
                context.coordinator.lastFocusRequest = focusRequest
                // After this layout pass, so the view is in a window.
                DispatchQueue.main.async {
                    if !view.isFirstResponder { view.becomeFirstResponder() }
                }
            }
        } else {
            context.coordinator.lastFocusRequest = focusRequest
            if view.isFirstResponder {
                DispatchQueue.main.async { view.resignFirstResponder() }
            }
        }
    }
}

final class LiveTypingTextView: UITextView, UITextViewDelegate, LiveTextDisplay {
    var placeholder = "" {
        didSet { placeholderLabel.text = placeholder }
    }
    var latchedModifiers: [KeyModifier] = []
    var onBlindSteps: ([BlindTypingStep]) -> Void = { _ in }
    var onKey: (RemoteKey, [KeyModifier]) -> Void = { _, _ in }
    var onChord: ([String]) -> Void = { _ in }
    var onModifiersUsed: () -> Void = {}
    var onSubmit: () -> Void = {}
    var onFocus: () -> Void = {}
    var onDraftChange: (String) -> Void = { _ in }
    /// Live text sync (protocol 17).
    weak var sync: LiveTextSync?
    /// The Mac's text is being put in the field: not an edit.
    private var applyingRemote = false
    /// Whether the keyboard is set up for synced text (owner decision 2).
    private var configuredSynced = false
    /// Undo in synced Live goes to the Mac (⌘Z / ⇧⌘Z).
    private lazy var macUndo = MacUndoManager(
        undo: { [weak self] in self?.onChord(["cmd", "z"]) },
        redo: { [weak self] in self?.onChord(["cmd", "shift", "z"]) }
    )

    /// Live, and the Mac's field is readable: the field holds its text.
    /// Never in secure entry.
    var isSynced: Bool { mode == .live && !secureEntry && (sync?.isSynced ?? false) }

    // MARK: Secure entry state (build 31 bug 1)

    /// The Mac's target is secure: dots only.
    private(set) var secureEntry = false
    /// How many dots show. Live keeps nothing else.
    private var secureBuffer = SecureEntryBuffer()
    /// Compose's draft while secure (what Send types), never in the view.
    private var secureDraft = ""
    /// No undo in secure entry: its history would hold the typed text.
    private let secureUndo: UndoManager = {
        let manager = UndoManager()
        manager.disableUndoRegistration()
        return manager
    }()
    /// Re-taking the keyboard for a trait change isn't a new focus.
    private var refocusing = false

    override var undoManager: UndoManager? {
        if secureEntry { return secureUndo }
        return isSynced ? macUndo : super.undoManager
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became, !refocusing { onFocus() }
        // b37 bug B: UIKit may scroll to the caret as the field takes the
        // keyboard; a field still showing the Mac's text from the top goes
        // back there (the caret, if it's the person's, stays in view).
        if became, isSynced { settleSyncedScrollSoon() }
        refreshCaretMark()
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        refreshCaretMark()
        return resigned
    }

    /// No copy, cut, share, look up or translate of a secure field (the
    /// clipboard syncs to other devices); paste and select stay.
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if secureEntry {
            return action == #selector(paste(_:))
        }
        return super.canPerformAction(action, withSender: sender)
    }

    /// VoiceOver and the UI walks hear how many characters, never which.
    override var accessibilityValue: String? {
        get { secureEntry ? SecureEntryPolicy.accessibilityValue(count: secureBuffer.count) : super.accessibilityValue }
        set { super.accessibilityValue = newValue }
    }

    private(set) var mode: TypeMode = .live
    /// Blind Live: what was typed here and where the Mac's caret is in it
    /// (build 31 bug 5).
    private var blind = BlindCaretBuffer()
    /// A space-bar drag in blind Live: arrows for the Mac.
    private var floatingStepper = FloatingCaretStepper()
    private var floatingBlind = false
    /// A space-bar drag in synced Live: UIKit scrolls the field itself.
    private var floatingSynced = false
    /// The Mac's text came while the field had marked text the reconciler
    /// didn't know of (b34 bug E): shown once it's gone.
    private var deferredShow = false
    /// The size and text height the synced field last scrolled for.
    private var scrollPlannedFor: (bounds: CGSize, content: CGFloat)?
    /// Build 39: the person dragged the synced field to scroll it; the
    /// layout pin leaves it where they put it until the next show, caret
    /// move or edit.
    private var handScrolled = false
    /// Synced Live without the keyboard: the Mac's caret or selection,
    /// drawn here (UIKit draws neither for a field without focus).
    private let caretMarkLayer = CAShapeLayer()
    /// Presses handled here (sent to the Mac), so their ends aren't
    /// passed to UIKit either.
    private var handledPresses: Set<ObjectIdentifier> = []
    private let placeholderLabel = UILabel()
    /// Build 38, bug B on the iPad: a single tap in synced Live is checked
    /// after UIKit has handled it (`TextSyncTapPlacement`). Watches only:
    /// never cancels or delays UIKit's own touches.
    private let tapWatch = UITapGestureRecognizer()
    private let tapWatchDelegate = LiveFieldTapWatchDelegate()

    init() {
        super.init(frame: .zero, textContainer: nil)
        delegate = self
        // VG-036 (build 37): body text that scales, but capped (like the
        // key caps) so at AX sizes a line still fits the field the layout
        // sizes for ~22 pt lines, instead of being sliced in half.
        font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: .systemFont(ofSize: 17),
            maximumPointSize: TypePanelLayout.fieldMaximumPointSize
        )
        adjustsFontForContentSizeCategory = true
        backgroundColor = .clear
        isScrollEnabled = false
        // b34 bug B: no automatic insets (safe area) above the first line;
        // the field's own plan decides where it scrolls.
        contentInsetAdjustmentBehavior = .never
        textContainerInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        // What the Mac receives should be what the person typed: no
        // curly quotes or em dashes behind their back. Autocorrect and
        // predictions stay on; their replacements are diffed and replayed.
        autocapitalizationType = .none
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        accessibilityLabel = "Type on the Mac"

        placeholderLabel.font = font
        placeholderLabel.adjustsFontForContentSizeCategory = true
        placeholderLabel.textColor = .placeholderText
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        placeholderLabel.isAccessibilityElement = false
        // Build 31 bugs 2 and 10: one line, cut at the field's width (it
        // ran past the field, under +⏎, until the panel was resized). The
        // frame guide, not the scroll content, so it stays put.
        placeholderLabel.numberOfLines = 1
        placeholderLabel.lineBreakMode = .byTruncatingTail
        placeholderLabel.adjustsFontSizeToFitWidth = true
        placeholderLabel.minimumScaleFactor = 0.85
        addSubview(placeholderLabel)
        NSLayoutConstraint.activate([
            placeholderLabel.leadingAnchor.constraint(equalTo: frameLayoutGuide.leadingAnchor, constant: textContainer.lineFragmentPadding),
            placeholderLabel.trailingAnchor.constraint(lessThanOrEqualTo: frameLayoutGuide.trailingAnchor, constant: -textContainer.lineFragmentPadding),
            placeholderLabel.topAnchor.constraint(equalTo: frameLayoutGuide.topAnchor, constant: textContainerInset.top),
        ])
        caretMarkLayer.zPosition = -1
        layer.addSublayer(caretMarkLayer)
        tapWatch.numberOfTapsRequired = 1
        tapWatch.cancelsTouchesInView = false
        tapWatch.delaysTouchesBegan = false
        tapWatch.delaysTouchesEnded = false
        tapWatch.delegate = tapWatchDelegate
        tapWatch.addTarget(self, action: #selector(tapWatched(_:)))
        tapWatchDelegate.onTouchDown = { [weak self] point in self?.tapTouchedDown(at: point) }
        addGestureRecognizer(tapWatch)
        panGestureRecognizer.addTarget(self, action: #selector(scrollPanWatched(_:)))
        setMode(.live, draft: "")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Switches mode without giving up the keyboard: Live starts from an
    /// empty buffer (nothing typed here is on the Mac yet); Compose shows
    /// the kept draft.
    func setMode(_ newMode: TypeMode, draft: String) {
        mode = newMode
        blind.reset()
        textContainer.maximumNumberOfLines = newMode == .live ? 1 : 0
        textContainer.lineBreakMode = newMode == .live ? .byTruncatingHead : .byWordWrapping
        returnKeyType = newMode == .compose ? .send : .default
        accessibilityLabel = newMode == .live ? "Type on the Mac" : "Compose text for the Mac"
        accessibilityHint = newMode.spokenHint
        // Secure entry never puts the draft's text in the view, even for a
        // moment.
        text = newMode == .compose && !secureEntry ? draft : ""
        if secureEntry {
            // Live starts empty; Compose shows the draft as dots.
            secureDraft = newMode == .compose ? draft : ""
            secureBuffer = SecureEntryBuffer(count: secureDraft.count)
            text = secureBuffer.display
        } else if newMode == .live, let sync, sync.isSynced {
            applyingRemote = true
            text = sync.text
            selectedRange = Self.nsRange(sync.selection, in: text)
            applyingRemote = false
        }
        configuredSynced = !isSynced // force the next call to apply
        syncStateChanged()
        refreshPlaceholder()
        if isFirstResponder { reloadInputViews() }
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        if isSynced {
            // b34 bug B: when the field's size or text height changes,
            // it shows from the top again (as far as the caret allows).
            let sizes = (bounds: bounds.size, content: contentSize.height)
            if scrollPlannedFor?.bounds != sizes.bounds || scrollPlannedFor?.content != sizes.content {
                settleSyncedScroll(byLayout: true)
            } else {
                // Build 39, bug B on the iPad: UIKit scrolls a first
                // responder to its caret by itself (as it takes the
                // keyboard, when the keyboard's frame changes), after the
                // field last settled. A scroll is a layout pass, so a field
                // that must show from the top goes back there here
                // (`TextSyncScrollPin`).
                pinSyncedScroll()
            }
        } else if contentSize.height <= bounds.height + 0.5, abs(contentOffset.y + adjustedContentInset.top) > 0.5 {
            // Build 31 bug 2: text that fits starts at the top, never
            // scrolled part-way up (the first line was clipped at the top).
            contentOffset = CGPoint(x: contentOffset.x, y: -adjustedContentInset.top)
        }
        refreshCaretMark()
    }

    /// Synced Live (b34 bug B): the field shows the Mac's text from the
    /// top, and scrolls only as many whole lines as the caret needs
    /// (Core's `TextSyncFieldScroll`). UIKit's `scrollRangeToVisible`
    /// kept a short, wrapping document a line up: its first line was out
    /// of view, so a tap at the field's visible start put the caret on
    /// the second line. Never while the person scrolls it or drags the
    /// space bar.
    func settleSyncedScroll(byLayout: Bool = false) {
        guard isSynced, !isTracking, !isDragging, !isDecelerating, !floatingSynced,
              bounds.width > 0, bounds.height > 0 else { return }
        // A size change keeps a hand scroll only as far as the plan
        // allows; any other settle (a show, a caret move, an edit) ends it.
        if !byLayout { handScrolled = false }
        scrollPlannedFor = (bounds: bounds.size, content: contentSize.height)
        guard let planned = plannedSyncedOffset() else { return }
        if TextSyncFieldScroll.needsMove(from: Double(contentOffset.y), to: planned) {
            setContentOffset(CGPoint(x: contentOffset.x, y: CGFloat(planned)), animated: false)
        }
    }

    /// Build 39: back to the plan when UIKit scrolled a field that must
    /// show from the top (`TextSyncScrollPin`).
    private func pinSyncedScroll() {
        guard isSynced, !floatingSynced, bounds.width > 0, bounds.height > 0 else { return }
        let follows = sync?.scrollFollow.followsCaret ?? true
        // Not following the caret, the plan is the top (Core's
        // `TextSyncFieldScroll.offset` with no caret is 0), so nothing is
        // measured here: this runs on every scroll frame.
        let planned = 0.0
        guard TextSyncScrollPin.restores(
            followsCaret: follows,
            personScrolling: isTracking || isDragging || isDecelerating,
            handScrolled: handScrolled,
            current: Double(contentOffset.y),
            planned: planned
        ) else { return }
        DeckHandLog.input.notice("Live caret: field scrolled to \(TextSyncCaretTrace.points(Double(self.contentOffset.y)), privacy: .public) without the person; back to \(TextSyncCaretTrace.points(planned), privacy: .public)")
        setContentOffset(CGPoint(x: contentOffset.x, y: CGFloat(planned)), animated: false)
    }

    /// Where the synced field should be scrolled now (Core's
    /// `TextSyncFieldScroll`), or `nil` before it has a size.
    private func plannedSyncedOffset() -> Double? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let contentHeight = sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
        var caretMinY: Double?
        var caretMaxY: Double?
        // b37 bug B: a field the Mac's text was just shown in stays at its
        // top until the caret is the person's (or the Mac's text changes);
        // the Mac's caret at the end of a wrapping document scrolled line
        // 1 out of view, and a tap at the visible start hit line 2.
        if sync?.scrollFollow.followsCaret ?? true, let end = selectedTextRange?.end {
            let rect = caretRect(for: end)
            if !rect.isNull, !rect.isInfinite, rect.minY.isFinite, rect.maxY.isFinite {
                caretMinY = Double(rect.minY)
                caretMaxY = Double(rect.maxY)
            }
        }
        let metrics = TextSyncFieldScroll.Metrics(
            contentHeight: Double(contentHeight),
            viewportHeight: Double(bounds.height),
            insetTop: Double(textContainerInset.top),
            insetBottom: Double(textContainerInset.bottom),
            lineHeight: Double(font?.lineHeight ?? 20)
        )
        return TextSyncFieldScroll.offset(metrics, caretMinY: caretMinY, caretMaxY: caretMaxY)
    }

    /// Build 39: the person scrolls the synced field by hand (the scroll
    /// view's own pan, watched); the layout pin leaves their offset alone.
    @objc private func scrollPanWatched(_ recognizer: UIPanGestureRecognizer) {
        if recognizer.state == .began, isSynced { handScrolled = true }
    }

    /// After UIKit's own caret scroll for this change has run.
    private func settleSyncedScrollSoon() {
        DispatchQueue.main.async { [weak self] in self?.settleSyncedScroll() }
    }

    // MARK: - Live text sync

    /// Applies the keyboard and line settings for synced or blind Live.
    func syncStateChanged() {
        let synced = isSynced
        guard synced != configuredSynced else { return }
        configuredSynced = synced
        if mode == .live {
            textContainer.maximumNumberOfLines = synced ? 0 : 1
            textContainer.lineBreakMode = synced ? .byWordWrapping : .byTruncatingHead
        }
        // Owner decision 2: autocorrect and predictions stay on; smart
        // punctuation stays off (set in init); the spell-check underline
        // goes in synced Live (the Mac app checks its own spelling).
        if !secureEntry {
            spellCheckingType = synced ? .no : .default
            autocorrectionType = synced ? .yes : .default
            // b34 bug E: no inline (grey) predictions in synced Live. They
            // sit in the field as marked text the Mac doesn't have, which
            // holds the Mac's states (Accept ⇥'s result didn't show), and
            // the grey text Accept takes is the Mac app's own suggestion.
            // The suggestion bar stays (owner decision 2).
            inlinePredictionType = synced ? .no : .default
        }
        if isFirstResponder { reloadInputViews() }
    }

    // MARK: - Secure entry (build 31 bug 1)

    /// Turns secure entry on or off. Either way the field empties of
    /// anything typed before: on, the blind buffer (Compose's draft shows
    /// as dots); off, the dots and Compose's draft (nothing typed in secure
    /// entry is kept).
    func setSecureEntry(_ on: Bool, draft: String) {
        guard on != secureEntry else { return }
        secureEntry = on
        applyingRemote = true
        blind.reset()
        if on {
            secureDraft = mode == .compose ? draft : ""
            secureBuffer = SecureEntryBuffer(count: secureDraft.count)
            text = secureBuffer.display
        } else {
            if mode == .compose, !(secureDraft.isEmpty && draft.isEmpty) {
                let clear = onDraftChange
                DispatchQueue.main.async { clear("") }
            }
            secureDraft = ""
            secureBuffer.clear()
            text = ""
        }
        applyingRemote = false
        applySecureTraits()
        // Back out: the blind or synced settings again.
        configuredSynced = !isSynced
        syncStateChanged()
        if !on, mode == .live, let sync, sync.isSynced {
            showSynced(text: sync.text, selection: sync.selection)
        }
        refreshPlaceholder()
        if isFirstResponder {
            reloadInputViews()
            // The keyboard switches into (or out of) its secure mode, which
            // stops learning and predictions, reliably only on a new first
            // responder; after this update pass.
            DispatchQueue.main.async { [weak self] in self?.refocus() }
        }
    }

    /// Compose's model changed the draft while secure (Send cleared it,
    /// the numpad typed): keep it and show its dots.
    func secureDraftChanged(_ draft: String) {
        guard secureEntry, mode == .compose, draft != secureDraft else { return }
        secureDraft = draft
        secureBuffer = SecureEntryBuffer(count: draft.count)
        text = secureBuffer.display
        refreshPlaceholder()
    }

    private func refocus() {
        guard isFirstResponder else { return }
        refocusing = true
        _ = resignFirstResponder()
        _ = becomeFirstResponder()
        refocusing = false
    }

    /// `SecureEntryTraits.secure` on, or the field's own settings back.
    private func applySecureTraits() {
        if let traits = SecureEntryTraits.forSecure(secureEntry) {
            isSecureTextEntry = traits.secureTextEntry
            autocorrectionType = traits.autocorrection == .off ? .no : .yes
            spellCheckingType = traits.spellChecking == .off ? .no : .yes
            inlinePredictionType = traits.inlinePrediction == .off ? .no : .yes
            smartQuotesType = traits.smartQuotes == .off ? .no : .yes
            smartDashesType = traits.smartDashes == .off ? .no : .yes
            smartInsertDeleteType = traits.smartInsertDelete == .off ? .no : .yes
            autocapitalizationType = traits.autocapitalization == .off ? .none : .sentences
            // An empty content type: no AutoFill guess (see the traits).
            textContentType = UITextContentType(rawValue: traits.textContentType ?? "")
            if #available(iOS 18.0, *) {
                writingToolsBehavior = traits.writingTools == .off ? .none : .default
                mathExpressionCompletionType = traits.mathCompletion == .off ? .no : .default
            }
            allowsEditingTextAttributes = false
        } else {
            isSecureTextEntry = false
            textContentType = nil
            inlinePredictionType = .default
            if #available(iOS 18.0, *) {
                writingToolsBehavior = .default
                mathExpressionCompletionType = .default
            }
            // As set in `init`; autocorrect and spell check come from
            // `syncStateChanged`.
            smartQuotesType = .no
            smartDashesType = .no
            smartInsertDeleteType = .no
            autocapitalizationType = .none
        }
    }

    /// A change the keyboard asked for in secure entry: Live sends it at
    /// once (Backspaces, then text), Compose keeps it for Send; the view
    /// only ever shows dots.
    private func takeSecureChange(_ range: NSRange, replacement: String) {
        // A latched modifier turns the next letter into a chord (⌘A).
        if mode == .live, !latchedModifiers.isEmpty, range.length == 0, replacement.count == 1,
           let character = replacement.first {
            let name = String(character).lowercased()
            if KeyTable.keyCode(for: name) != nil {
                onChord(KeyModifier.pressOrder.filter(latchedModifiers.contains).map(\.wireName) + [name])
                onModifiersUsed()
                return
            }
        }
        let edit = secureBuffer.apply(rangeStart: range.location, rangeLength: range.length, replacement: replacement)
        switch mode {
        case .live:
            if !edit.isEmpty { onBlindSteps([.edit(edit)]) }
        case .compose:
            var characters = Array(secureDraft)
            characters.removeLast(min(edit.deletes, characters.count))
            secureDraft = String(characters) + edit.insert
            // A pasted line break stays text in Compose (Return sends).
            secureBuffer = SecureEntryBuffer(count: secureDraft.count)
            onDraftChange(secureDraft)
        }
        applyingRemote = true
        text = secureBuffer.display
        selectedRange = NSRange(location: (text as NSString?)?.length ?? 0, length: 0)
        applyingRemote = false
        refreshPlaceholder()
    }

    func showSynced(text newText: String, selection: TextRange) {
        // Secure entry shows dots only, never the Mac's text (a stale
        // state racing the lock).
        guard mode == .live, !secureEntry else { return }
        guard markedTextRange == nil else {
            // The reconciler holds the Mac's states while an input method
            // composes, so this is marked text it doesn't know of (b34 bug
            // E): show the Mac's text once it's gone, not never.
            deferredShow = true
            return
        }
        deferredShow = false
        applyingRemote = true
        if text != newText { text = newText }
        selectedRange = Self.nsRange(selection, in: newText)
        applyingRemote = false
        syncStateChanged()
        refreshPlaceholder()
        // b34 bug B: from the top, as far as the caret allows (was
        // `scrollRangeToVisible`); again after UIKit's own caret scroll.
        settleSyncedScroll()
        settleSyncedScrollSoon()
        undoManager?.removeAllActions()
        refreshCaretMark()
    }

    /// The marked text that put off a `showSynced` is gone: show the
    /// Mac's text now (b34 bug E).
    private func showDeferredSynced() -> Bool {
        guard deferredShow, markedTextRange == nil, isSynced, let sync else { return false }
        showSynced(text: sync.text, selection: sync.selection)
        return true
    }

    func becameBlind() {
        // Secure entry's dots stay: they count what the Mac's field holds.
        guard mode == .live, !secureEntry else { return }
        deferredShow = false
        applyingRemote = true
        blind.reset()
        if markedTextRange == nil { text = "" }
        applyingRemote = false
        syncStateChanged()
        refreshPlaceholder()
        refreshCaretMark()
    }

    /// Synced Live without the keyboard: marks the Mac's caret or
    /// selection (Core's `SyncedCaretMark`).
    func refreshCaretMark() {
        let length = (text as NSString?)?.length ?? 0
        let mark = SyncedCaretMark.mark(isSynced: isSynced, fieldHasFocus: isFirstResponder, selection: currentSelection, textLength: length)
        let accent = tintColor ?? .systemBlue
        switch mark {
        case .none:
            caretMarkLayer.path = nil
        case let .caret(offset):
            guard let position = position(from: beginningOfDocument, offset: offset) else {
                caretMarkLayer.path = nil
                return
            }
            let rect = caretRect(for: position)
            caretMarkLayer.fillColor = accent.cgColor
            caretMarkLayer.path = UIBezierPath(rect: CGRect(x: rect.minX, y: rect.minY, width: 2, height: rect.height)).cgPath
        case let .selection(range):
            guard let start = position(from: beginningOfDocument, offset: range.start),
                  let end = position(from: start, offset: range.length),
                  let textRange = textRange(from: start, to: end) else {
                caretMarkLayer.path = nil
                return
            }
            let path = UIBezierPath()
            for rect in selectionRects(for: textRange).map(\.rect) where !rect.isEmpty {
                path.append(UIBezierPath(rect: rect))
            }
            caretMarkLayer.fillColor = accent.withAlphaComponent(0.28).cgColor
            caretMarkLayer.path = path.cgPath
        }
    }

    // MARK: - Blind caret (build 31 bug 5)

    /// The panel sent keys or text to the Mac's caret in blind Live (its
    /// arrows, the joystick, ⌫, the numpad, a hardware key): the field's
    /// caret follows, or the field starts fresh.
    func blindInputSent(_ input: TextSyncRawInput) {
        guard mode == .live, !isSynced, markedTextRange == nil else { return }
        switch input {
        case let .keys(chord): blind.keysSent(chord)
        case let .text(typed): blind.textSent(typed)
        }
        showBlind()
    }

    /// Puts the buffer's text and caret in the field (not an edit).
    private func showBlind() {
        guard markedTextRange == nil else { return }
        applyingRemote = true
        let shown = blind.text
        if text != shown { text = shown }
        selectedRange = Self.nsRange(characters: blind.selection, in: shown)
        applyingRemote = false
        refreshPlaceholder()
    }

    /// The field's selection in characters (blind Live counts characters,
    /// as the Mac's ← and ⌫ do).
    private var characterSelection: CharacterSpan {
        let current = text ?? ""
        let utf16 = current.utf16
        func characters(at offset: Int) -> Int {
            let clamped = min(max(0, offset), utf16.count)
            let index = String.Index(utf16Offset: clamped, in: current)
            return current[..<index].count
        }
        let start = characters(at: selectedRange.location)
        let end = characters(at: selectedRange.location + selectedRange.length)
        return CharacterSpan(start: start, length: max(0, end - start))
    }

    private static func nsRange(characters span: CharacterSpan, in text: String) -> NSRange {
        let count = text.count
        let start = text.index(text.startIndex, offsetBy: min(max(0, span.start), count))
        let end = text.index(start, offsetBy: min(span.length, text.distance(from: start, to: text.endIndex)))
        return NSRange(start..<end, in: text)
    }

    /// Sends what the Mac needs to follow the field.
    private func sendBlindPlan() {
        let steps = blind.plan(to: text ?? "", selection: characterSelection)
        if blind.trimmed() { showBlind() }
        if !steps.isEmpty { onBlindSteps(steps) }
    }

    // MARK: Space-bar drag

    /// The on-screen keyboard's space-bar trackpad. In blind Live the
    /// field can't see past what was typed here, so the drag drives the
    /// Mac's caret with arrows, like the joystick; the field's caret
    /// follows inside its text. Synced Live and Compose keep UIKit's own.
    override func beginFloatingCursor(at point: CGPoint) {
        guard mode == .live, !isSynced else {
            floatingBlind = false
            floatingSynced = isSynced
            super.beginFloatingCursor(at: point)
            return
        }
        floatingBlind = true
        let size = font?.pointSize ?? 17
        floatingStepper = FloatingCaretStepper(columnWidth: Double(size) * 0.55, lineHeight: Double(font?.lineHeight ?? 22))
        floatingStepper.begin(x: Double(point.x), y: Double(point.y))
    }

    override func updateFloatingCursor(at point: CGPoint) {
        guard floatingBlind else {
            super.updateFloatingCursor(at: point)
            return
        }
        for key in floatingStepper.move(x: Double(point.x), y: Double(point.y)) {
            onKey(key, [])
        }
    }

    override func endFloatingCursor() {
        guard floatingBlind else {
            super.endFloatingCursor()
            if floatingSynced {
                floatingSynced = false
                settleSyncedScrollSoon()
            }
            return
        }
        floatingStepper.end()
        // UIKit may still set a caret of its own as the drag ends: keep
        // the buffer's until this run loop is done.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.floatingBlind = false
            self.showBlind()
        }
    }

    private static func nsRange(_ range: TextRange, in text: String) -> NSRange {
        let length = (text as NSString).length
        let start = min(max(0, range.start), length)
        return NSRange(location: start, length: min(max(0, range.length), length - start))
    }

    private var currentSelection: TextRange {
        TextRange(start: selectedRange.location, length: selectedRange.length)
    }

    // MARK: - Tap placement (build 38, bug B on the iPad)

    /// The selection when the watched tap's touch went down.
    private var tapStartSelection: TextRange?

    fileprivate func tapTouchedDown(at point: CGPoint) {
        tapStartSelection = isSynced ? currentSelection : nil
        guard isSynced else { return }
        // Build 39: where the touch was, and whether the field was where
        // its plan puts it (offsets and points only, never text).
        let line = TextSyncCaretTrace.touch(
            x: Double(point.x),
            y: Double(point.y),
            offsetY: Double(contentOffset.y),
            plannedY: plannedSyncedOffset() ?? -1,
            followsCaret: sync?.scrollFollow.followsCaret ?? true,
            selection: currentSelection
        )
        DeckHandLog.input.notice("\(line, privacy: .public)")
    }

    @objc private func tapWatched(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let before = tapStartSelection else { return }
        tapStartSelection = nil
        let point = recognizer.location(in: self)
        // After UIKit's own tap has placed (or not placed) the caret.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.placeCaretAfterTap(at: point, before: before)
        }
    }

    /// `TextSyncTapPlacement`: puts the caret where the tap was when UIKit
    /// left it where it was, or put it on another line than the one tapped.
    private func placeCaretAfterTap(at point: CGPoint, before: TextRange) {
        guard isSynced, isFirstResponder, markedTextRange == nil, !floatingSynced,
              let position = closestPosition(to: point) else { return }
        let tapped = offset(from: beginningOfDocument, to: position)
        let insetTop = Double(textContainerInset.top)
        let lineHeight = Double(font?.lineHeight ?? 20)
        let tappedLine = TextSyncTapPlacement.line(atContentY: Double(point.y), insetTop: insetTop, lineHeight: lineHeight)
        var caretLine: Int?
        if let end = selectedTextRange?.end {
            let rect = caretRect(for: end)
            if !rect.isNull, !rect.isInfinite, rect.midY.isFinite {
                caretLine = TextSyncTapPlacement.line(atContentY: Double(rect.midY), insetTop: insetTop, lineHeight: lineHeight)
            }
        }
        let after = currentSelection
        let correction = TextSyncTapPlacement.correction(
            before: before,
            after: after,
            tapped: tapped,
            tappedLine: tappedLine,
            caretLine: caretLine
        )
        // Build 39: default level (the simulator drops info-level lines).
        let line = TextSyncCaretTrace.tap(tapped: tapped, line: tappedLine, after: after, caretLine: caretLine, corrected: correction)
        DeckHandLog.input.notice("\(line, privacy: .public)")
        guard let caret = correction else { return }
        selectedRange = NSRange(location: caret, length: 0)
        // The delegate may not hear a selection set in code: tell the
        // sync (a repeat is no move to it).
        textViewDidChangeSelection(self)
    }

    func refreshPlaceholder() {
        placeholderLabel.isHidden = !(text ?? "").isEmpty
    }

    // MARK: - Software keyboard

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText replacement: String) -> Bool {
        // Compose: the keyboard's Send key sends; a pasted or dictated
        // line break stays text.
        if mode == .compose, replacement == "\n" {
            onSubmit()
            return false
        }
        // Secure entry: the text never enters the view.
        if secureEntry {
            takeSecureChange(range, replacement: replacement)
            return false
        }
        return true
    }

    func textViewDidChange(_ textView: UITextView) {
        refreshPlaceholder()
        // Secure entry takes every change in `shouldChangeTextIn`; anything
        // that reached the view some other way (AutoFill, an input method)
        // is wiped, never sent or kept.
        if secureEntry {
            if text != secureBuffer.display {
                applyingRemote = true
                text = secureBuffer.display
                applyingRemote = false
                refreshPlaceholder()
            }
            return
        }
        if mode == .compose {
            onDraftChange(text ?? "")
            return
        }
        if isSynced, let sync {
            guard !applyingRemote else { return }
            // The Mac's text came while marked text the reconciler didn't
            // know of was up (bug E): the Mac is the source of truth, so it
            // shows now rather than this change going back as an edit.
            if showDeferredSynced() { return }
            let current = text ?? ""
            // A latched modifier turns the next letter into a chord (⌘C).
            let change = TextEdit.between(sync.text, current)
            if markedTextRange == nil, !latchedModifiers.isEmpty, change.range.length == 0,
               change.replacement.count == 1, let character = change.replacement.first {
                let name = String(character).lowercased()
                if KeyTable.keyCode(for: name) != nil {
                    showSynced(text: sync.text, selection: sync.selection)
                    onChord(KeyModifier.pressOrder.filter(latchedModifiers.contains).map(\.wireName) + [name])
                    onModifiersUsed()
                    return
                }
            }
            // Composing (marked text): the reconciler holds it until commit.
            sync.localChange(text: current, selection: currentSelection, composing: markedTextRange != nil)
            macUndo.removeAllActions()
            if markedTextRange == nil { settleSyncedScrollSoon() }
            return
        }
        // An input method is composing: wait for the commit.
        guard markedTextRange == nil, !applyingRemote else { return }
        let current = text ?? ""
        guard current != blind.text else { return }

        // A latched modifier turns the next letter into a chord (⌘C).
        let change = TextEdit.between(blind.text, current)
        if !latchedModifiers.isEmpty, change.range.length == 0, change.replacement.count == 1,
           let character = change.replacement.first {
            let name = String(character).lowercased()
            if KeyTable.keyCode(for: name) != nil {
                showBlind()
                onChord(KeyModifier.pressOrder.filter(latchedModifiers.contains).map(\.wireName) + [name])
                onModifiersUsed()
                return
            }
        }

        // Build 31 bug 5: replayed relative to the Mac's caret (arrows,
        // Backspaces, text, arrows back), wherever the caret is.
        sendBlindPlan()
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        // Synced Live: the caret is free. A tap, the space-bar trackpad or
        // the selection handles move the Mac's caret too.
        if isSynced, let sync {
            guard !applyingRemote, markedTextRange == nil else { return }
            // Marked text the reconciler didn't know of went away without a
            // text change: the Mac's text it put off shows now (bug E).
            if showDeferredSynced() { return }
            // UIKit reports a typed character's caret before the text
            // (`textViewDidChangeSelection` before `textViewDidChange`):
            // with the field's text, the reconciler tells a caret move
            // from the start of an edit (build 29 bug 9).
            sync.localSelection(currentSelection, fieldText: text ?? "")
            // b34 bug B: back to the top when the caret's line allows, so
            // the field's visible start is the text's start.
            settleSyncedScrollSoon()
            return
        }
        // Secure entry keeps the caret at the end in both modes: its
        // dots are a count, so edits always apply at the end (build 31
        // bug 1).
        if secureEntry {
            guard markedTextRange == nil else { return }
            let end = (text as NSString?)?.length ?? 0
            if selectedRange.location != end || selectedRange.length != 0 {
                selectedRange = NSRange(location: end, length: 0)
            }
            return
        }
        // Blind Live (build 31 bug 5): a tap or the handles move the
        // caret inside what was typed here, and the Mac's with arrows. A
        // typed character's caret comes before its text: the text change
        // carries it.
        guard mode == .live, markedTextRange == nil, !applyingRemote else { return }
        guard (text ?? "") == blind.text else { return }
        if floatingBlind {
            // A space-bar drag drives the Mac; UIKit's own caret doesn't.
            showBlind()
            return
        }
        sendBlindPlan()
    }

    /// Build 30 bug 1: a tap at the caret (or where it lands) in Live puts
    /// the caret there and shows no menu. iOS shows Select / Select All /
    /// AutoFill when a focused field is tapped at its caret, which took
    /// the walk's first tap at the field's start (and covers the field).
    /// A selection still gets the system's menu; Live has its own Paste.
    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard mode == .live, range.length == 0 else { return nil }
        return UIMenu(children: [])
    }

    override func deleteBackward() {
        // Live, nothing before the caret here: delete on the Mac anyway
        // (what's before the text typed here).
        if mode == .live, !isSynced, markedTextRange == nil, selectedRange.location == 0, selectedRange.length == 0 {
            onKey(.delete, latchedModifiers)
            if !latchedModifiers.isEmpty { onModifiersUsed() }
            return
        }
        super.deleteBackward()
    }

    // MARK: - Hardware keyboard

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        for press in presses {
            if let key = press.key, handle(key) {
                handledPresses.insert(ObjectIdentifier(press))
            } else {
                unhandled.insert(press)
            }
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { handledPresses.remove(ObjectIdentifier($0)) == nil }
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { handledPresses.remove(ObjectIdentifier($0)) == nil }
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }

    /// Live: sends `key` to the Mac if it isn't text. Compose: only ⌘Return
    /// (send) is taken; the rest edits the draft. Returns whether it did.
    private func handle(_ key: UIKey) -> Bool {
        let modifiers = Self.modifiers(key.modifierFlags)
        if mode == .compose {
            if key.keyCode == .keyboardReturnOrEnter, modifiers == [.command] {
                onSubmit()
                return true
            }
            // ⇧Return: a new line in the draft.
            if key.keyCode == .keyboardReturnOrEnter, modifiers == [.shift] {
                insertText("\n")
                return true
            }
            return false
        }
        if let remote = Self.remoteKey(for: key.keyCode) {
            onKey(remote, modifiers)
            return true
        }
        // ⌘ / ⌃ chords (⌘C, ⌘Z, ⌃A …) are the Mac's, not this field's.
        guard modifiers.contains(.command) || modifiers.contains(.control) else { return false }
        let name: String
        switch key.keyCode {
        case .keyboardReturnOrEnter: name = RemoteKey.return.wireName
        case .keyboardDeleteOrBackspace: name = RemoteKey.delete.wireName
        case .keyboardSpacebar: name = "space"
        default: name = key.charactersIgnoringModifiers.lowercased()
        }
        guard KeyTable.keyCode(for: name) != nil else { return false }
        onChord(KeyModifier.pressOrder.filter(modifiers.contains).map(\.wireName) + [name])
        return true
    }

    private static func remoteKey(for code: UIKeyboardHIDUsage) -> RemoteKey? {
        switch code {
        case .keyboardLeftArrow: .left
        case .keyboardRightArrow: .right
        case .keyboardUpArrow: .up
        case .keyboardDownArrow: .down
        case .keyboardEscape: .escape
        case .keyboardTab: .tab
        case .keyboardHome: .home
        case .keyboardEnd: .end
        case .keyboardPageUp: .pageUp
        case .keyboardPageDown: .pageDown
        case .keyboardDeleteForward: .forwardDelete
        default: nil
        }
    }

    private static func modifiers(_ flags: UIKeyModifierFlags) -> [KeyModifier] {
        var out: [KeyModifier] = []
        if flags.contains(.command) { out.append(.command) }
        if flags.contains(.shift) { out.append(.shift) }
        if flags.contains(.alternate) { out.append(.option) }
        if flags.contains(.control) { out.append(.control) }
        return out
    }
}


/// Lets the Live field's tap watch run beside UIKit's own text gestures
/// (build 38, bug B on the iPad), and reports where each touch went down.
final class LiveFieldTapWatchDelegate: NSObject, UIGestureRecognizerDelegate {
    var onTouchDown: (CGPoint) -> Void = { _ in }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        onTouchDown(touch.location(in: gestureRecognizer.view))
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }
}

/// Synced Live's undo manager: the field keeps no undo of its own (the
/// Mac's text replaces it), so undo and redo, from the shake, the
/// three-finger swipe or the edit menu, go to the Mac as ⌘Z / ⇧⌘Z.
final class MacUndoManager: UndoManager {
    private let onUndo: () -> Void
    private let onRedo: () -> Void

    init(undo: @escaping () -> Void, redo: @escaping () -> Void) {
        onUndo = undo
        onRedo = redo
        super.init()
        groupsByEvent = true
    }

    override var canUndo: Bool { true }
    override var canRedo: Bool { true }
    override var undoActionName: String { "on the Mac" }
    override var redoActionName: String { "on the Mac" }
    override func undo() { onUndo() }
    override func redo() { onRedo() }
}

/// The Type panel's line to its field: keys the panel sent to the Mac in
/// blind Live, so the field's caret follows them (build 31 bug 5).
@MainActor
final class LiveFieldRelay {
    weak var field: LiveTypingTextView?

    func blindInputSent(_ input: TextSyncRawInput) {
        field?.blindInputSent(input)
    }
}
