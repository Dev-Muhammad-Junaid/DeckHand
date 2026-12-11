//
//  PixelHandUITests.swift
//  PixelHandUITests
//
//  Visual QA walk-through (build 18 onward). Each test drives one area of
//  the iOS app through its `ph.<area>.<name>` accessibility identifiers and
//  takes a screenshot at every step, so a later run can re-check the same
//  screens after a round of fixes.
//
//  These are capture tests, not assertions about layout: a missing control
//  is recorded as a screenshot named `…-missing-<id>` and the walk carries
//  on. Most screens need a live Mac (the Pixel Hand host on the same
//  network) that allows this simulator; the Mac's Allow click is outside
//  the test (the QA script clicks it, or a person does).
//
//  Run:
//    xcodebuild test -project DeckHand.xcodeproj -scheme DeckHandiOS \
//      -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
//      -only-testing:PixelHandUITests
//
//  With PH_QA_OUT set (via TEST_RUNNER_PH_QA_OUT), each screenshot is
//  also written there as `<device>[-tag]/<test>/<NN>-<name>.png`;
//  otherwise use the attachments in the .xcresult bundle.
//
//  Optional runner environment (prefix with TEST_RUNNER_ on xcodebuild):
//    PH_QA_FREE=1      run with "Unlock Pro for testing" off (free plan).
//    PH_QA_TAG=<tag>   suffix for the output folder (e.g. "dark", "ax3").
//    PH_QA_PAIRCODE_FILE=<path>  a file the QA script fills with the Mac's
//                      pairing code (from its "Pair a device" window). An
//                      unpaired simulator pairs with it from the picker's
//                      Pair sheet, and when the approval card offers "Enter
//                      pairing code" the walk uses it there too, so later
//                      runs connect without asking.
//    PH_QA_MAC_NAME=<name>  the start of the Mac's name: the walks use only
//                      that Mac (VQ-096).
//    (test60 passes -qa.fakeLoupeMirror YES itself: a drawn stand-in for
//    the mirror in the loupe; taps are recorded, never sent.)
//    PH_QA_SECURE_FIELD=1  test31: a password field is focused on the Mac;
//                      the walk checks the Type panel's secure entry.
//    PH_QA_WEB_TEXT=1  test60: the web text Allow flow against a fake Mac
//                      side inside the app (`deny` walks Don't Allow).
//    PH_QA_ALLOW_PROMPT=1  tap an unpaired Mac anyway and wait for someone
//                      to click Allow. Without it, and without a code file,
//                      the connect walks on an unpaired simulator are
//                      skipped (`skipped-unpaired`), and no request reaches
//                      the Mac (VQ-103).
//
//  Pass these as environment variables of xcodebuild itself, e.g.
//  `TEST_RUNNER_PH_QA_OUT=/tmp/shots xcodebuild test-without-building …`;
//  as build-setting arguments they don't reach the runner.
//

import XCTest

@MainActor
final class PixelHandUITests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() async throws {
        continueAfterFailure = true
        shot = 0
    }

    // MARK: - Onboarding

    func test01_Onboarding() {
        launch(onboarded: false)
        snap("welcome")
        for _ in 0..<8 {
            let next = element("ph.onboarding.continue")
            guard next.waitForExistence(timeout: 4) else { snap("missing-continue"); break }
            let label = next.label
            next.tap()
            sleep(1)
            snap("after-\(slug(label))")
            if label == "Find my Mac" { break }
        }
        sleep(3)
        snap("picker-after-onboarding")
    }

    func test02_OnboardingLandscape() {
        useFullScreenAppsIfAsked()
        XCUIDevice.shared.orientation = .landscapeLeft
        launch(onboarded: false)
        sleep(1)
        snap("welcome-landscape")
        // Six pages since build 38 (VG-024 added "Buttons, Ask and typing").
        for _ in 0..<6 {
            let next = element("ph.onboarding.continue")
            guard next.waitForExistence(timeout: 4) else { break }
            if next.label == "Find my Mac" { break }
            next.tap()
            sleep(1)
            snap("page-landscape")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Connect

    func test03_Picker() {
        launch()
        sleep(1)
        snap("picker-early")
        sleep(4)
        snap("picker-settled")
        if tapIfExists("ph.connect.pair") {
            sleep(2)
            snap("pairing-sheet")
            dismissSheet()
        }
        if tapIfExists("ph.connect.settings") {
            sleep(1)
            snap("settings-from-picker")
            dismissSheet()
        }
    }

    // MARK: - Shell and surfaces

    func test04_ConnectAndPointer() {
        launch()
        guard connect() else { return }
        snap("pointer")
        checkBannerBelowHeader()
        tapIfExists("ph.trackpad.click")
        snap("after-click-strip")
        if openTypePanel(required: false) {
            sleep(1)
            snap("keyboard")
            if app.keyboards.count > 0, ensureScratchFrontmost() {
                app.typeText("hello")
                sleep(1)
                snap("keyboard-typed")
            }
        }
        if tapIfExists("ph.header.more") {
            sleep(1)
            snap("more-menu")
            // Build 36 (iPad: "Disconnect's activation point is invalid"):
            // the walk only looks at the menu's items, by their IDs, and
            // closes it from the button that opened it; it never taps
            // through it.
            XCTAssertNotNil(menuItem("ph.header.settings", label: "Settings"), "The More menu has no Settings item on screen")
            XCTAssertTrue(element("ph.header.disconnect").exists, "The More menu has no Disconnect item")
            closeMenu(openedBy: "ph.header.more", item: "ph.header.disconnect")
            XCTAssertTrue(isConnected(), "Closing the More menu disconnected")
        }
        if tapIfExists("ph.header.layout") {
            sleep(1)
            snap("layout-presets")
            dismissMenu()
        }
        if tapIfExists("ph.strip.actions") {
            sleep(1)
            snap("strip-actions")
            dismissSheet()
        }
    }

    func test05_Deck() {
        launch()
        guard connect() else { return }
        // Build 30: a Deck tab that isn't there or can't be tapped fails the
        // walk (it used to stop early and pass). Build 34: iPhone's Deck
        // tab, or the iPad's Now · Pages · Ask (`openDeckPages`).
        guard openDeckPages() else { return }
        sleep(1)
        snap("deck")
        if tapIfExists("ph.deck.pageMenu") {
            sleep(1)
            snap("page-menu")
            dismissMenu()
        }
        if tapIfExists("ph.deck.suggestions") {
            sleep(3)
            snap("suggestions")
            dismissSheet()
        }
        if tapIfExists("ph.deck.edit") {
            sleep(1)
            snap("edit-mode")
            let add = app.buttons["Add key"].firstMatch
            if add.waitForExistence(timeout: 2), add.isHittable {
                add.tap()
                sleep(1)
                snap("add-key")
                dismissSheet()
            }
            let key = element("ph.deck.key")
            if key.exists, key.isHittable {
                key.tap()
                sleep(1)
                snap("key-inspector")
                dismissSheet()
            }
            // Edit mode ends with Done (its own identifier since build 18 QA).
            tapIfExists("ph.deck.done")
        }
        let key = element("ph.deck.key")
        if key.exists, key.isHittable {
            key.tap()
            sleep(1)
            snap("after-running-key")
        }
    }

    func test06_Screen() {
        launch()
        guard connect() else { return }
        guard tapIfExists("ph.tab.screen") else { return }
        // Choosing Screen starts the mirror (VQ-046); "Show screen" only
        // shows after it was stopped, or in the free plan.
        snap("screen-starting")
        let show = app.buttons["Show screen"].firstMatch
        if show.waitForExistence(timeout: 1), show.isHittable { show.tap() }
        snap("screen-0s")
        sleep(1)
        snap("screen-1s")
        sleep(3)
        snap("screen-4s")
        if tapIfExists("ph.mirror.displayPicker") {
            sleep(1)
            snap("display-picker")
            dismissSheet()
        }
        if tapIfExists("ph.mirror.sound") {
            sleep(1)
            snap("sound-toggled")
            tapIfExists("ph.mirror.sound")
        }
        // Picture in Picture: start it, go Home, come back.
        if tapIfExists("ph.mirror.pictureInPicture") {
            sleep(2)
            // iPhone simulators report no PiP: the button explains (VQ-060).
            let unavailable = app.alerts["Picture in Picture isn’t available"].firstMatch
            if unavailable.exists {
                snap("pip-unavailable")
                unavailable.buttons["OK"].tap()
                sleep(1)
            }
            snap("pip-started")
            XCUIDevice.shared.press(.home)
            sleep(3)
            snap("pip-on-home-screen")
            app.activate()
            sleep(2)
            snap("pip-returned")
        }
        tapIfExists("ph.mirror.close")
        sleep(1)
        snap("mirror-closed")
    }

    func test07_Ask() {
        launch()
        guard connect() else { return }
        guard openAsk() else { return }
        sleep(1)
        snap("ask-empty")
        let field = element("ph.ask.field")
        if field.waitForExistence(timeout: 3) {
            field.tap()
            field.typeText("Open Safari and go to apple.com")
            snap("ask-typed")
            tapIfExists("ph.ask.submit")
            snap("ask-planning")
            sleep(4)
            snap("ask-plan")
            sleep(6)
            snap("ask-plan-10s")
        } else if tapIfExists("ph.ask.example") {
            sleep(5)
            snap("ask-example-plan")
        }
        closeAsk()
    }

    func test08_Capture() {
        launch()
        guard connect() else { return }
        guard tapIfExists("ph.header.capture") else { return }
        sleep(2)
        snap("capture")
        dismissSheet()
    }

    func test09_Settings() {
        launch()
        guard openSettings() else { return }
        snap("settings-top")
        let list = app.collectionViews.firstMatch
        for i in 0..<14 {
            list.swipeUp()
            sleep(1)
            snap("settings-scroll-\(i)")
        }
        dismissSheet()
    }

    func test10_MyMacs() {
        launch()
        guard connect() else { return }
        guard tapIfExists("ph.header.macPill") else { return }
        sleep(1)
        snap("my-macs")
        dismissSheet()
    }

    func test11_Landscape() {
        useFullScreenAppsIfAsked()
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("pointer-landscape")
        if tapIfExists("ph.tab.deck") { sleep(1); snap("deck-landscape") }
        if tapIfExists("ph.tab.screen") { sleep(3); snap("screen-landscape") }
        if tapIfExists("ph.tab.pointer") { sleep(1); snap("pointer-landscape-again") }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    func test12_FreePlanAndPaywall() {
        launch(free: true)
        guard connect() else { return }
        snap("free-pointer")
        if tapIfExists("ph.tab.deck") { sleep(1); snap("free-deck") }
        if tapIfExists("ph.tab.screen") { sleep(2); snap("free-screen") }
        // OR-03: no upsell card; the field carries the small Pro lock.
        if openAsk() { sleep(1); snap("free-ask"); closeAsk() }
        if tapIfExists("ph.header.capture") { sleep(1); snap("free-capture"); dismissSheet() }
        guard openSettings() else { return }
        let subscribe = element("ph.settings.subscribe")
        let list = app.collectionViews.firstMatch
        for _ in 0..<14 where !(subscribe.exists && subscribe.isHittable) { list.swipeUp() }
        snap("subscription-section-free")
        if subscribe.exists, subscribe.isHittable {
            subscribe.tap()
            sleep(3)
            snap("paywall")
            app.swipeUp()
            sleep(1)
            snap("paywall-scrolled")
            tapIfExists("ph.paywall.close")
        }
        dismissSheet()
    }

    /// OR-06: the right column on iPad (landscape, then portrait):
    /// collapse it, bring it back, and switch Deck | Ask. Layout A: in
    /// landscape the column has no collapse button (swipe its Deck | Ask
    /// row toward the edge, bring it back with `ph.edge.right`); portrait
    /// keeps the collapse button and brings it back with the bottom-right
    /// button (`ph.column.expand`).
    func test13_RightColumn() {
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let tag = orientation == .portrait ? "portrait" : "landscape"
            guard element("ph.column.deck").waitForExistence(timeout: 3) else {
                snap("\(tag)-no-column")
                continue
            }
            snap("\(tag)-column-deck")
            if tapIfExists("ph.column.ask") { sleep(1); snap("\(tag)-column-ask") }
            if orientation == .portrait {
                if tapIfExists("ph.column.collapse") { sleep(1); snap("\(tag)-column-collapsed") }
                if tapIfExists("ph.column.expand") { sleep(1); snap("\(tag)-column-expanded") }
            } else {
                element("ph.column.deck").swipeRight()
                sleep(1)
                snap("\(tag)-column-collapsed")
                if tapIfExists("ph.edge.right") { sleep(1); snap("\(tag)-column-expanded") }
            }
            tapIfExists("ph.column.deck")
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    // MARK: - Build 19 fixes

    /// Bug 2 (build 19): on iPhone the floating screen tile covered the
    /// deck header, and `ph.deck.edit` wasn't hittable. Starts the mirror
    /// from the Screen tab, goes to Deck, and records whether the header's
    /// pin and Edit can be tapped (`not-hittable-…` screenshots if not).
    func test14_DeckWithMirror() {
        launch()
        guard connect() else { return }
        guard tapIfExists("ph.tab.screen") else { return }
        let show = app.buttons["Show screen"].firstMatch
        if show.waitForExistence(timeout: 1), show.isHittable { show.tap() }
        sleep(3)
        snap("mirror-running")
        guard tapIfExists("ph.tab.deck") else { return }
        showDeckPages()
        sleep(2)
        snap("deck-with-tile")
        for id in ["ph.deck.pin", "ph.deck.edit"] {
            let el = element(id)
            if el.waitForExistence(timeout: 2), !el.isHittable { snap("not-hittable-\(id)") }
        }
        if tapIfExists("ph.deck.edit") {
            sleep(1)
            snap("deck-edit-with-tile")
            tapIfExists("ph.deck.done")
        }
    }

    /// VQ-001 (build 19): an unpaired simulator pairs by code instead of
    /// being refused as "remote path (loopback)". Needs PH_QA_PAIRCODE_FILE
    /// and a simulator the Mac doesn't know (Forget it in the Mac panel, or
    /// erase the simulator). Records `refused` if the Mac still refuses.
    func test15_PairUnpairedSimulatorByCode() {
        guard pairingCode() != nil else {
            snap("skipped-no-PH_QA_PAIRCODE_FILE")
            return
        }
        launch()
        let refused = element("ph.authorization.dismiss")
        if connect() {
            snap("paired-and-connected")
        } else if refused.exists {
            snap("refused")
        }
    }

    /// OR-16: pointer control on the picture. The screen-only arrangement
    /// (iPad: the "Screen focus" preset; iPhone: the Screen tab in
    /// landscape, where the pad doesn't fit), toggle on, drive a little,
    /// pinch, toggle off. Captures both states.
    func test16_PicturePointer() {
        launch()
        guard connect() else { return }
        let screenFocus = app.buttons["Screen focus"].firstMatch
        let usesPreset = screenFocus.waitForExistence(timeout: 3) && screenFocus.isHittable
        if usesPreset {
            screenFocus.tap()
        } else {
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(2)
            // Build 30: fail, don't pass, when the Screen tab can't be tapped.
            guard requireTap("ph.tab.screen", "the Screen tab (iPhone landscape)") else {
                XCUIDevice.shared.orientation = .portrait
                return
            }
        }
        sleep(4)
        snap("screen-only")
        revealMirrorToolbar()
        if tapIfExists("ph.mirror.pointerControl") {
            sleep(1)
            snap("pointer-control-on")
            // VQ-093: the picture's input layer carries this ID while
            // pointer control is on (`MirrorPicturePointerLayer`).
            let surface = element("ph.mirror.pointerSurface")
            if surface.waitForExistence(timeout: 2) {
                // A finger anywhere moves the pointer relative to where it is.
                surface.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
                    .press(forDuration: 0.05, thenDragTo: surface.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45)))
                sleep(1)
                snap("pointer-control-moved")
                // Pinch still zooms the picture.
                surface.pinch(withScale: 2, velocity: 1)
                sleep(1)
                snap("pointer-control-zoomed")
            } else {
                snap("missing-ph.mirror.pointerSurface")
            }
            revealMirrorToolbar()
            if tapIfExists("ph.mirror.pointerControl") {
                sleep(1)
                snap("pointer-control-off")
            }
        }
        // Leave the arrangement as the other walks expect it.
        if usesPreset {
            let split = app.buttons["Split: screen over trackpad"].firstMatch
            if split.exists, split.isHittable { split.tap() }
        } else {
            XCUIDevice.shared.orientation = .portrait
        }
        sleep(1)
    }

    /// Build 22 (P2): Try again while the first start is still pending
    /// (no iCloud account: the account check takes about 45 s) must not
    /// break discovery. Taps Try again on the "Can’t find your Mac?" card,
    /// twice, then expects the Mac in the list. Records `stuck-searching`
    /// if it never shows. Best on a fresh simulator with no iCloud account.
    func test17_TryAgainDuringSlowStart() {
        launch()
        let pill = element("ph.header.macPill")
        if pill.waitForExistence(timeout: 6) {
            // Reconnected to a paired Mac by itself: the picker never showed.
            snap("skipped-already-connected")
            return
        }
        acceptSystemAlerts(timeout: 1)
        let checks = element("ph.connect.checks")
        let row = element("ph.connect.macRow")
        if checks.waitForExistence(timeout: 20) {
            snap("checks")
            tapIfExists("ph.connect.tryAgain")
            sleep(1)
            snap("after-try-again")
            // A second Try again, if the card came back, joins the same start.
            if checks.waitForExistence(timeout: 15) { tapIfExists("ph.connect.tryAgain") }
        }
        if row.waitForExistence(timeout: 75) {
            snap("mac-listed")
        } else {
            snap(element("ph.connect.retry").exists ? "start-failed" : "stuck-searching")
        }
    }

    // MARK: - Owner testing, build 24

    /// OT-2 (P1): in iPad landscape the dock's keyboard button opened the
    /// keyboard, the shell switched arrangement, the field was rebuilt and
    /// the keyboard dropped, round and round. Opens the Type panel in
    /// landscape and asserts that it, and the field's keyboard focus, stay
    /// put for 5 s and the arrangement doesn't change (the dock stays
    /// where it was). On a simulator with "Connect Hardware Keyboard" on,
    /// no on-screen keyboard shows; the field's focus is checked instead.
    func test18_KeyboardStaysOpenInLandscape() {
        useFullScreenAppsIfAsked()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch()
        guard connect() else { return }
        sleep(1)
        let dock = element("ph.dock")
        let dockFrame = dock.exists ? dock.frame : .zero
        guard openTypePanel() else { return }
        let panel = element("ph.type.panel")
        XCTAssertTrue(panel.waitForExistence(timeout: 3), "The Type panel didn't open")
        sleep(1)
        snap("type-panel-open")
        let field = element("ph.type.field")
        let hadKeyboard = app.keyboards.count > 0
        for tick in 0..<10 {
            usleep(500_000)
            XCTAssertTrue(panel.exists, "The Type panel closed by itself after \(Double(tick + 1) * 0.5) s")
            if hadKeyboard {
                XCTAssertTrue(app.keyboards.count > 0, "The keyboard dropped after \(Double(tick + 1) * 0.5) s")
            } else {
                XCTAssertTrue(hasKeyboardFocus(field), "The field lost focus after \(Double(tick + 1) * 0.5) s")
            }
            if dock.exists, dockFrame != .zero {
                // OT-2: the arrangement never moves for the keyboard. OT-11:
                // the dock may rise onto the keyboard bar (a hardware or
                // minimised keyboard's slim bar, under 120 pt), and only
                // straight up; build 28 measured 46 pt.
                let now = dock.frame
                XCTAssertEqual(now.size, dockFrame.size, "The dock changed size under the keyboard (arrangement changed)")
                XCTAssertEqual(now.minX, dockFrame.minX, accuracy: 1, "The dock moved sideways (arrangement changed)")
                let lift = dockFrame.minY - now.minY
                XCTAssertTrue(abs(lift) <= 1 || (lift > 0 && lift < 120), "The shell moved under the keyboard: the dock moved \(lift) pt (only the keyboard bar's lift is allowed)")
            }
        }
        snap("type-panel-after-5s")
        // Build 28 bug 6 (P1): in landscape the panel is above the keyboard,
        // its header's controls hittable.
        checkPanelAboveKeyboard(panel, tag: "landscape")
        if field.exists, ensureScratchFrontmost() {
            field.typeText("hello")
            snap("type-panel-typed")
        }
        // Compose, Numpad, and back.
        if tapIfExists("ph.type.mode.compose") {
            sleep(1)
            snap("type-compose")
            if field.exists { field.typeText("draft") }
            snap("type-compose-draft")
        }
        // Build 25 (OT-7): the numpad is a toggle that docks beside the keys.
        if tapIfExists("ph.type.tab.numpad") {
            sleep(1)
            snap("type-numpad")
            tapIfExists("ph.type.tab.numpad")
        }
        tapIfExists("ph.type.mode.live")
        // Rotating while open keeps the panel, above the keyboard in the
        // new orientation (build 28 bug 6), and back again.
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(panel.exists, "The Type panel closed on rotation")
        snap("type-panel-portrait")
        checkPanelAboveKeyboard(panel, tag: "portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("type-panel-landscape-again")
        checkPanelAboveKeyboard(panel, tag: "landscape-again")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        tapIfExists("ph.type.close")
        sleep(1)
        XCTAssertFalse(panel.exists, "The close button didn't close the panel")
    }

    /// OT-5 (P1): after one run Ask was left on a Name field with no way
    /// back. Walks ask → run → New request → Save as key → Cancel → ask
    /// again, asserting each step offers what the flow says.
    func test19_AskAgainAfterRun() {
        launch()
        guard connect() else { return }
        guard openAsk() else { return }
        let field = element("ph.ask.field")
        guard field.waitForExistence(timeout: 3) else { snap("missing-ask-field"); return }
        field.tap()
        field.typeText("Show Mission Control")
        // Build 36 (iPad): the Plan button must be in view after typing
        // (the column's palette grew above the field and pushed it out).
        submitAsk("after typing (test19)")
        XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 10), "No Run after planning")
        snap("ask-plan")
        tapIfExists("ph.ask.run")
        // Build 37: the plan leaves Mission Control open on the Mac, and
        // every Mac walk after this one typed into it. Close it on the way
        // out, whatever happens below.
        // Build 38 (`test28` straight after this walk: "Typing blind"):
        // closing Mission Control hands focus to whatever app was behind it
        // (Google Chrome), so the scratch document is brought back to the
        // front after it.
        defer {
            closeMacMissionControl()
            bringScratchToFront()
        }
        // A confirmation may ask first.
        let confirm = app.buttons["Run"].firstMatch
        if confirm.waitForExistence(timeout: 1), confirm.isHittable, !element("ph.ask.run").isHittable { confirm.tap() }
        XCTAssertTrue(element("ph.ask.newRequest").waitForExistence(timeout: 10), "No New request after the run")
        XCTAssertTrue(element("ph.ask.runAgain").exists, "No Run again after the run")
        XCTAssertTrue(element("ph.ask.saveAsKey").exists, "No Save as key after the run")
        XCTAssertTrue(element("ph.ask.result").exists, "No result line after the run")
        snap("ask-result")

        tapIfExists("ph.ask.newRequest")
        sleep(1)
        let cleared = (field.value as? String) ?? ""
        XCTAssertTrue(cleared.isEmpty || cleared == field.placeholderValue, "New request didn't clear the field")
        snap("ask-new-request")

        field.typeText("Take a screenshot")
        submitAsk("for the second request (test19)")
        XCTAssertTrue(element("ph.ask.saveAsKey").waitForExistence(timeout: 10), "No Save as key on the plan")
        tapIfExists("ph.ask.saveAsKey")
        XCTAssertTrue(element("ph.ask.name").waitForExistence(timeout: 3), "Save as key didn't ask for a name")
        XCTAssertTrue(element("ph.ask.cancel").exists, "Save as key has no Cancel")
        snap("ask-naming")
        tapIfExists("ph.ask.cancel")
        sleep(1)
        XCTAssertFalse(element("ph.ask.name").exists, "Cancel left the name field")
        XCTAssertTrue(element("ph.ask.run").exists, "Cancel didn't return to the plan")
        snap("ask-after-cancel")

        // Build 25 bug 2: focusing the field after a plan selects the old
        // request, so typing replaces it instead of joining it.
        field.tap()
        field.typeText("Show Mission Control")
        XCTAssertEqual(field.value as? String, "Show Mission Control", "The new request joined the old one")
        submitAsk("asking again (test19)")
        XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 10), "Asking again didn't plan")
        snap("ask-again")
        closeAsk()
    }

    /// Build 38: presses Escape on the Mac (from the Type panel's esc key,
    /// or a hardware Escape into Live, which sends it), so Mission Control
    /// opened by `test19`'s plan closes before the next walk.
    private func closeMacMissionControl() {
        guard openTypePanel(required: false) else {
            snap("mission-control-not-closed")
            XCTFail("Couldn't open the Type panel to press Escape on the Mac: Mission Control may still be open")
            return
        }
        sleep(1)
        let escape = element("ph.type.key.escape")
        if escape.waitForExistence(timeout: 2), escape.isHittable {
            escape.tap()
        } else {
            let field = element("ph.type.field")
            if field.exists, field.isHittable { field.tap() }
            app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        }
        sleep(1)
        snap("mission-control-closed")
        tapIfExists("ph.type.close")
        sleep(1)
    }

    /// Build 38 (`test19` then `test28`): brings the scratch app
    /// (`PH_QA_SCRATCH_APP`, default TextEdit), and with it the scratch
    /// document the QA script opened, back to the Mac's front: its dock
    /// icon, else the dock's app search. Then reads the Type panel's
    /// "Typing into …" line until it names the scratch app, so the next
    /// walk starts in sync mode.
    private func bringScratchToFront() {
        let scratch = ProcessInfo.processInfo.environment["PH_QA_SCRATCH_APP"] ?? "TextEdit"
        let icon = app.descendants(matching: .any).matching(identifier: "ph.dock.app")
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", scratch)).firstMatch
        if icon.waitForExistence(timeout: 2), isLaidOutAndHittable(icon) {
            icon.tap()
        } else if tapIfExists("ph.dock.search", timeout: 2) {
            let field = element("ph.appSearch.field")
            if field.waitForExistence(timeout: 3) {
                field.tap()
                app.typeText(scratch)
                sleep(1)
            }
            let row = app.descendants(matching: .any).matching(identifier: "ph.appSearch.app")
                .matching(NSPredicate(format: "label BEGINSWITH[c] %@", scratch)).firstMatch
            if row.waitForExistence(timeout: 5), row.isHittable {
                row.tap()
            } else {
                snap("scratch-not-found-\(slug(scratch))")
                dismissSheet()
            }
        } else {
            snap("scratch-no-dock-\(slug(scratch))")
        }
        sleep(2)
        guard openTypePanel(required: false) else {
            XCTFail("Couldn't open the Type panel to check \(scratch) is in front again")
            return
        }
        let target = element("ph.type.target")
        var inFront = false
        for _ in 0..<6 {
            if target.waitForExistence(timeout: 1), target.label.localizedCaseInsensitiveContains(scratch) {
                inFront = true
                break
            }
            sleep(1)
        }
        snap(inFront ? "scratch-in-front" : "scratch-not-in-front")
        XCTAssertTrue(inFront, "\(scratch) isn't the Mac's front app after closing Mission Control: the Type panel reads \"\(target.exists ? target.label : "nothing")\"")
        tapIfExists("ph.type.close")
        sleep(1)
    }

    /// OT-6 and OT-7 (owner testing, build 25): the Type panel moves,
    /// snaps, resizes, folds to a pill and reflows; the arrows are an
    /// inverted T; the numpad docks beside the keys. Landscape on iPad
    /// (with `PH_QA_FULLSCREEN=1`), whatever fits on iPhone.
    func test20_TypePanelMovesAndResizes() {
        useFullScreenAppsIfAsked()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        // Build 34: forget the panel's remembered place and width first, so
        // it opens at its default width with room to narrow (build 33: an
        // earlier walk had left it at the 360 pt minimum).
        launch(extraArguments: ["-qa.resetTypePanelPlace", "YES"])
        guard connect() else { return }
        sleep(1)
        guard openTypePanel() else { return }
        let panel = element("ph.type.panel")
        XCTAssertTrue(panel.waitForExistence(timeout: 3), "The Type panel didn't open")
        sleep(1)
        snap("type-panel-default")

        // The inverted T: ↑ above ↓, ← and → either side of ↓.
        let up = element("ph.type.key.up"), down = element("ph.type.key.down")
        let left = element("ph.type.key.left"), right = element("ph.type.key.right")
        XCTAssertTrue(up.exists && down.exists && left.exists && right.exists, "The arrow cluster is missing a key")
        if up.exists, down.exists, left.exists, right.exists {
            XCTAssertLessThan(up.frame.midY, down.frame.midY, "↑ isn't above ↓")
            XCTAssertEqual(up.frame.midX, down.frame.midX, accuracy: 2, "↑ isn't over ↓")
            XCTAssertLessThan(left.frame.midX, down.frame.midX, "← isn't left of ↓")
            XCTAssertGreaterThan(right.frame.midX, down.frame.midX, "→ isn't right of ↓")
            XCTAssertEqual(left.frame.midY, down.frame.midY, accuracy: 2, "← ↓ → aren't one row")
            XCTAssertGreaterThanOrEqual(up.frame.height, 43.5, "Arrow keys lost their 44 pt target")
            if ensureScratchFrontmost() { up.tap() }
        }
        // The keys: two rows, modifiers with esc and tab first.
        let command = element("ph.type.modifier.command"), delete = element("ph.type.key.delete")
        if command.exists, delete.exists {
            XCTAssertLessThan(command.frame.midY, delete.frame.midY, "The modifiers aren't the first row")
            XCTAssertEqual(element("ph.type.key.escape").frame.midY, command.frame.midY, accuracy: 2, "esc isn't with the modifiers")
        }

        // Drag by the grip to the top-left corner: the magnet snaps it.
        let grip = element("ph.type.grip")
        if grip.waitForExistence(timeout: 2) {
            let start = panel.frame
            let window = windowFrame()
            grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.minX + window.width * 0.02, dy: window.minY + window.height * 0.08)))
            sleep(1)
            snap("type-panel-dragged")
            let moved = panel.frame
            XCTAssertNotEqual(moved.origin, start.origin, "Dragging the grip didn't move the panel")
            // Build 30 bug 3: a docked panel (iPhone, a window under 500 pt
            // either way) narrower than its room docks to the leading edge
            // too. Its room starts inside the safe area (iPhone landscape:
            // the 62 pt sensor inset, then the 8 pt gap), so allow for it.
            let docked = window.width < 500 || window.height < 500
            let leadingAllowance: CGFloat = docked && window.width > window.height ? 90 : 40
            if docked, start.width < window.width - 2 * leadingAllowance {
                XCTAssertLessThan(moved.minX, start.minX, "The docked panel didn't move towards the leading edge (\(start) → \(moved))")
            }
            XCTAssertLessThan(moved.minX - window.minX, leadingAllowance, "The panel didn't snap to the leading edge (\(moved) in \(window))")
            XCTAssertGreaterThanOrEqual(moved.minX, window.minX, "The panel left the window")
        } else {
            snap("missing-ph.type.grip")
        }

        // Resize from the right corner: narrower, never under the minimum,
        // and the layout reflows (stacked: the keys go under the field).
        let handle = element("ph.type.resize.trailing")
        if handle.exists {
            // Build 28: a width remembered from an earlier walk can already
            // be the 362 pt minimum, so widen it first (to the room).
            handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 600, dy: 0)))
            sleep(1)
            let before = panel.frame.width
            handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -600, dy: 0)))
            sleep(1)
            snap("type-panel-narrow")
            let after = panel.frame.width
            XCTAssertLessThan(after, before, "Resizing didn't make the panel narrower")
            XCTAssertGreaterThanOrEqual(after, 359, "The panel went under its 360 pt minimum")
            let field = element("ph.type.field")
            if field.exists, command.exists {
                XCTAssertGreaterThan(command.frame.minY, field.frame.minY, "Narrow panel didn't stack the keys under the field")
            }
        } else if windowFrame().width >= 700 {
            snap("missing-ph.type.resize.trailing")
        }

        // The numpad docks in the same panel and goes away again.
        if tapIfExists("ph.type.tab.numpad") {
            sleep(1)
            let numpad = element("ph.type.numpad")
            XCTAssertTrue(numpad.waitForExistence(timeout: 2), "The numpad didn't show")
            // OT-11 (build 26), build 28 bug 7: only the arrows and the
            // numpad; the modifier and key rows are gone, not just hidden.
            for id in ["ph.type.modifier.command", "ph.type.modifier.shift", "ph.type.key.escape", "ph.type.key.delete", "ph.type.fn", "ph.type.keys"] {
                let gone = element(id)
                XCTAssertFalse(gone.exists && gone.isHittable && gone.frame.width > 1, "\(id) stayed with the numpad")
            }
            XCTAssertTrue(element("ph.type.key.up").exists, "The arrows went with the numpad")
            if numpad.exists {
                XCTAssertTrue(panel.frame.insetBy(dx: -1, dy: -1).contains(numpad.frame), "The numpad isn't inside the panel")
                XCTAssertGreaterThan(numpad.frame.width, panel.frame.width * 0.5, "The numpad doesn't fill the panel")
                // Arrows and numpad share the panel: together they span it.
                // Build 30 bug 2: measured against the card (`ph.type.card`,
                // the panel's own shape); `ph.type.panel` is a container
                // whose frame is built from its children and read 12 pt
                // wider than the card on build 30.
                let arrows = element("ph.type.arrows")
                let card = element("ph.type.card")
                let cardFrame = card.exists ? card.frame : panel.frame
                if arrows.exists {
                    let both = arrows.frame.union(numpad.frame)
                    XCTAssertGreaterThan(both.width, cardFrame.width - 2 * 12 - 4, "The arrows and numpad don't fill the card's width: \(both.width) in \(cardFrame.width) (panel \(panel.frame.width), card says \(card.exists ? (card.value as? String ?? "") : "missing"))")
                    XCTAssertLessThanOrEqual(both.maxX, cardFrame.maxX - 12 + 1, "The numpad runs past the card's padding")
                }
                if card.exists {
                    XCTAssertLessThanOrEqual(abs(panel.frame.width - card.frame.width), 2, "Something in the panel reaches past its card: panel \(panel.frame), card \(card.frame)")
                }
            }
            snap("type-numpad-docked")
            // The joystick still works on the arrows in numpad mode: hold
            // ← and drag right (only with a scratch document in front).
            let left = element("ph.type.key.left"), probe = element("ph.type.joystick.last")
            if left.exists, left.isHittable, probe.exists, ensureScratchFrontmost() {
                let start = left.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.5)
                sleep(1)
                snap("type-numpad-joystick")
                let value = probe.value as? String ?? ""
                XCTAssertTrue(value.hasPrefix("joystick "), "The joystick didn't run on the numpad's arrows: \(value)")
            }
            if ensureScratchFrontmost() { tapIfExists("ph.type.numpad.seven") }
            tapIfExists("ph.type.tab.numpad")
            sleep(1)
            XCTAssertFalse(element("ph.type.numpad").exists, "The numpad didn't go away")
        }

        // Fold to the pill and back.
        if tapIfExists("ph.type.collapse") {
            sleep(1)
            let pill = element("ph.type.pill")
            XCTAssertTrue(pill.waitForExistence(timeout: 2), "Collapse didn't leave a pill")
            XCTAssertFalse(panel.exists, "The panel stayed open behind the pill")
            snap("type-pill")
            pill.tap()
            XCTAssertTrue(panel.waitForExistence(timeout: 2), "Tapping the pill didn't open the panel")
        }

        // The place is remembered: close, open, same corner.
        let remembered = panel.frame
        tapIfExists("ph.type.close")
        sleep(1)
        if openTypePanel() {
            XCTAssertTrue(panel.waitForExistence(timeout: 3))
            sleep(1)
            XCTAssertEqual(panel.frame.minX, remembered.minX, accuracy: 2, "The panel didn't come back where it was")
            snap("type-panel-remembered")
            tapIfExists("ph.type.close")
        }
    }

    /// OT-11 (owner testing, build 26): the Type panel uses its space.
    /// Resizing taller grows the arrows and keys; the field is as tall as
    /// the arrows; the key rows span the panel; at its shortest the arrows
    /// go to one row; the app is named once. Portrait and landscape.
    func test22_TypePanelFillsItsSpace() {
        useFullScreenAppsIfAsked()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            launch()
            guard connect() else { return }
            sleep(1)
            guard openTypePanel() else { return }
            let panel = element("ph.type.panel")
            XCTAssertTrue(panel.waitForExistence(timeout: 3), "The Type panel didn't open")
            sleep(1)
            let tag = orientation == .portrait ? "portrait" : "landscape"
            // Build 33 fixes: the panel reopens in the mode it was left in
            // (`pixelhand.type.mode`), and Compose has no Accept. A walk
            // that left it in Compose (test18, or test34 stopped early) made
            // this read "Live has no Accept" on the iPhone. Pick Live first.
            ensureLiveMode()
            snap("type-fill-\(tag)-default")

            let field = element("ph.type.field"), up = element("ph.type.key.up"), down = element("ph.type.key.down")
            let command = element("ph.type.modifier.command"), fn = element("ph.type.fn")
            // The target shows once: no "Typing into" placeholder in the field.
            let typingInto = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR placeholderValue BEGINSWITH %@", "Typing into", "Typing into"))
            XCTAssertLessThanOrEqual(typingInto.count, 1, "The target is named twice")
            XCTAssertTrue(element("ph.type.target").exists, "The header has no target")
            XCTAssertTrue(element("ph.type.accept").exists, "Live has no Accept (Tab) action (mode: \(typePanelModeName()))")

            // Taller: drag a corner down. Build 27 bug 2: the panel rides
            // on the keyboard (iPad) or docks above it (iPhone), so there's
            // no room below; the top rises instead and the arrows grow.
            let handle = element("ph.type.resize.trailing")
            if handle.exists, up.exists, down.exists {
                let before = down.frame.height
                let panelBefore = panel.frame
                // b37 (iPhone landscape, build 36: 208 → 208 pt): the panel
                // can't be taller than the room above the keyboard or the
                // dock. The handle says how tall it can get here.
                let tallest = resizeTallest(handle)
                let hasRoom = tallest.map { $0 > cardFrame(panel).height + 20 } ?? true
                handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -200, dy: 400)))
                sleep(1)
                snap("type-fill-\(tag)-tall")
                if hasRoom {
                    XCTAssertGreaterThan(panel.frame.height, panelBefore.height + 20, "The corner drag didn't make the panel taller: \(panelBefore) → \(panel.frame) (at most \(tallest.map { "\($0)" } ?? "?") tall)")
                    XCTAssertGreaterThan(down.frame.height, before + 4, "The arrows didn't grow with the panel")
                    XCTAssertGreaterThan(down.frame.height, 48, "The arrows are still \(down.frame.height) pt tall")
                } else {
                    XCTContext.runActivity(named: "The panel already fills the room here (\(Int(cardFrame(panel).height)) of at most \(Int(tallest ?? 0)) pt): no taller drag (\(tag))") { _ in }
                    XCTAssertGreaterThanOrEqual(panel.frame.height, panelBefore.height - 1, "The corner drag made a full panel shorter")
                }
                // Only a keyboard that is on screen (build 28: on iPhone the
                // walk read a hidden keyboard's frame, 374 pt "under" it).
                if let keyboard = app.keyboards.allElementsBoundByIndex.first, keyboard.exists, keyboard.isHittable,
                   keyboard.frame.height > 100, keyboard.frame.minY < windowFrame().maxY - 1 {
                    XCTAssertLessThanOrEqual(panel.frame.maxY, keyboard.frame.minY + 1, "The taller panel went under the keyboard")
                }
                // Field and arrows share their band's height.
                if field.exists, up.frame.minY < down.frame.minY {
                    XCTAssertEqual(field.frame.minY, up.frame.minY, accuracy: 6, "The field doesn't start with the arrows")
                    XCTAssertEqual(field.frame.maxY, down.frame.maxY, accuracy: 6, "Empty strip under the field")
                }
                // The key rows span the panel.
                if command.exists, fn.exists {
                    XCTAssertLessThan(command.frame.minX - panel.frame.minX, 20, "The key rows don't start at the edge")
                    XCTAssertLessThan(panel.frame.maxX - fn.frame.maxX, 20, "Empty block right of the keys")
                }
                // Shortest: drag far up; on panels wide enough the arrows
                // go to one row.
                handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: -800)))
                sleep(1)
                snap("type-fill-\(tag)-short")
                if panel.frame.width >= 448, command.exists, command.frame.minY > up.frame.maxY {
                    XCTAssertEqual(up.frame.midY, down.frame.midY, accuracy: 2, "The shortest stacked panel didn't put the arrows in one row")
                }
            } else {
                snap("missing-ph.type.resize.trailing-\(tag)")
            }
            // OT-12: the target chip opens the loupe (Pro), attached to
            // the panel; with the mirror off it offers to start it.
            if tapIfExists("ph.type.target") {
                sleep(2)
                let loupe = element("ph.type.loupe")
                if loupe.waitForExistence(timeout: 3) {
                    XCTAssertEqual(loupe.frame.width, panel.frame.width, accuracy: 2, "The loupe isn't as wide as the panel")
                    checkLoupeClearOfPanel(loupe, panel: panel, tag: tag)
                    // Build 27 bug 1: the loupe's scaled picture made its
                    // frame ~4,536 pt wide and took the panel's taps.
                    XCTAssertLessThanOrEqual(loupe.frame.height, 201, "The loupe's frame is bigger than the loupe: \(loupe.frame)")
                    XCTAssertTrue(element("ph.type.target").isHittable, "The target chip isn't hittable with the loupe open")
                    XCTAssertTrue(element("ph.type.close").isHittable, "Close isn't hittable with the loupe open")
                    snap("type-loupe-\(tag)")
                    tapIfExists("ph.type.target")
                    sleep(1)
                    XCTAssertFalse(loupe.exists, "The target chip didn't close the loupe")
                } else {
                    snap("type-loupe-paywall-\(tag)")
                }
            }
            tapIfExists("ph.type.close")
            sleep(1)
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// OT-8 (owner testing, build 25): Ask's "Open Safari · Type “youtube”
    /// · Press ⏎" ran, but Save as key refused it. Walks Ask → Run → Save
    /// as key → the key on the deck → run it (it asks first, naming
    /// Safari). The two runs type "youtube" and Return into Safari on the
    /// Mac, so they only happen with `PH_QA_TYPE_IN_SAFARI=1`; without it
    /// the walk saves from the plan and cancels the key's confirmation.
    func test21_AskTypedPlanSavesAsKey() {
        let runs = ProcessInfo.processInfo.environment["PH_QA_TYPE_IN_SAFARI"] == "1"
        launch()
        guard connect() else { return }
        guard openAsk() else { return }
        let field = element("ph.ask.field")
        guard field.waitForExistence(timeout: 3) else { snap("missing-ask-field"); return }
        field.tap()
        field.typeText("Open Safari and type youtube and press return")
        tapIfExists("ph.ask.submit")
        XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 10), "No Run after planning")
        snap("ask-typed-plan")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "can’t type text yet")).firstMatch.exists, "The old refusal is back")

        if runs {
            tapIfExists("ph.ask.run")
            let confirm = app.buttons["Run"].firstMatch
            if confirm.waitForExistence(timeout: 2), confirm.isHittable, !element("ph.ask.run").isHittable { confirm.tap() }
            XCTAssertTrue(element("ph.ask.saveAsKey").waitForExistence(timeout: 15), "No Save as key after the run")
            snap("ask-typed-result")
        }

        tapIfExists("ph.ask.saveAsKey")
        let name = element("ph.ask.name")
        XCTAssertTrue(name.waitForExistence(timeout: 3), "Save as key didn't ask for a name")
        let keyName = "YT \(Int.random(in: 100...999))"
        name.tap()
        // VQ-106: clear the whole default name, not just its first part.
        if let current = name.value as? String, !current.isEmpty, current != name.placeholderValue {
            name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 8))
        }
        name.typeText(keyName)
        sleep(1)
        // VQ-104: with the keyboard up, Save and Cancel scroll into view
        // above it (iPad portrait put them under it).
        let save = element("ph.ask.save")
        XCTAssertTrue(save.isHittable, "Save as key's Save is under the keyboard")
        XCTAssertTrue(element("ph.ask.cancel").isHittable, "Save as key's Cancel is under the keyboard")
        if app.keyboards.count > 0, let keyboard = app.keyboards.allElementsBoundByIndex.first, keyboard.frame.height > 100 {
            XCTAssertLessThanOrEqual(save.frame.maxY, keyboard.frame.minY + 1, "Save sits under the keyboard: \(save.frame)")
            XCTAssertLessThanOrEqual(name.frame.maxY, keyboard.frame.minY + 1, "The name field sits under the keyboard")
        }
        snap("ask-typed-naming")
        tapIfExists("ph.ask.save")
        let note = element("ph.ask.note")
        XCTAssertTrue(note.waitForExistence(timeout: 3), "Saving didn't confirm")
        if note.exists {
            XCTAssertTrue(note.label.hasPrefix("Saved as a key"), "Save as key failed: \(note.label)")
        }
        snap("ask-typed-saved")
        closeAsk()

        // The key is on the deck, and running it asks first.
        tapIfExists("ph.tab.deck")
        showDeckPages()
        sleep(1)
        let key = app.descendants(matching: .any)
            .matching(identifier: "ph.deck.key")
            .matching(NSPredicate(format: "label CONTAINS %@", keyName))
            .firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 5), "The saved key isn't on the deck")
        guard key.exists else { return }
        snap("deck-typed-key")
        key.tap()
        let run = app.buttons["Run"].firstMatch
        XCTAssertTrue(run.waitForExistence(timeout: 3), "The typing key didn't ask first")
        // Build 38: `matching`, not `containing` (a static text has no
        // descendants to match); the confirmation is now the Deck's sheet.
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Types into")).firstMatch
        XCTAssertTrue(message.exists, "The confirmation doesn't say where the text goes")
        snap("deck-typed-key-confirm")
        if runs {
            run.tap()
            sleep(3)
            snap("deck-typed-key-ran")
        } else {
            // VQ-106: the iPhone shows a popover with only Run; tapping
            // outside it dismisses it.
            let cancel = app.buttons["Cancel"].firstMatch
            if cancel.exists, cancel.isHittable {
                cancel.tap()
            } else {
                dismissMenu()
            }
            sleep(1)
        }

        // The key editor shows the typed step as editable text.
        if tapIfExists("ph.deck.edit") {
            key.tap()
            sleep(1)
            snap("deck-typed-key-inspector")
            XCTAssertTrue(element("ph.inspector.asksFirst").exists, "No Ask before running in the inspector")
            dismissSheet()
            tapIfExists("ph.deck.done")
        }
    }

    private func hasKeyboardFocus(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        return (element.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
    }

    // MARK: - Owner testing, build 26

    /// OT-9: the Send sheet in the pixel identity, portrait then landscape.
    /// Asserts the Send | Inbox switch, three source chips of one size on
    /// one line, the field with its Add button, compact device cards
    /// (offline Macs smaller still), and a sheet no taller than its
    /// content (its Done button isn't pushed to the top of the screen
    /// with a short list).
    func test23_SendSheetLayout() {
        useFullScreenAppsIfAsked()
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard tapIfExists("ph.transfer.send") else { break }
            sleep(1)
            snap("send-\(tag)")

            XCTAssertTrue(element("ph.transfer.tab").exists, "Send | Inbox switch (\(tag))")
            XCTAssertTrue(element("ph.send.tab.send").exists, "Send side of the switch (\(tag))")
            XCTAssertTrue(element("ph.send.tab.inbox").exists, "Inbox side of the switch (\(tag))")

            let chips = ["photos", "files", "clipboard"].map { element("ph.send.source.\($0)") }
            if chips.allSatisfy({ $0.exists }) {
                let frames = chips.map(\.frame)
                let heights = frames.map(\.height)
                let widths = frames.map(\.width)
                let tops = frames.map(\.minY)
                XCTAssertLessThanOrEqual(heights.max()! - heights.min()!, 1, "Source chips share one height (\(tag)): \(heights)")
                XCTAssertLessThanOrEqual(widths.max()! - widths.min()!, 1, "Source chips share one width (\(tag)): \(widths)")
                XCTAssertLessThanOrEqual(tops.max()! - tops.min()!, 1, "Source chips sit on one line (\(tag)): \(tops)")
                XCTAssertGreaterThanOrEqual(heights.min()!, 44, "Source chips are 44 pt targets (\(tag))")
            } else {
                snap("missing-source-chips-\(tag)")
            }
            XCTAssertTrue(element("ph.send.field").exists, "Text-or-link field (\(tag))")
            XCTAssertTrue(element("ph.send.add").exists, "Field's Add button (\(tag))")

            let cards = app.descendants(matching: .any).matching(identifier: "ph.transfer.macCard").allElementsBoundByIndex
            let offline = app.descendants(matching: .any).matching(identifier: "ph.send.offlineCard").allElementsBoundByIndex
            // OT-16: cards sized to the names (64, or 80 with two-line
            // names), offline Macs the same muted card, one height for all,
            // one width per grid, inside the chips' row.
            let allCards = cards + offline
            let cardHeights = allCards.map(\.frame.height)
            // Build 28: a name that wraps to two lines (OT-16) makes the
            // card taller (90.5 pt measured); one-line names keep 84.
            let twoLines = allCards.contains { card in
                card.staticTexts.allElementsBoundByIndex.contains { $0.frame.height > 30 }
                    || card.staticTexts.count == 0 && card.frame.height > 84
            }
            for card in allCards {
                XCTAssertLessThanOrEqual(card.frame.height, twoLines ? 104 : 84, "Device cards are compact (\(tag)): \(card.frame)")
            }
            if let low = cardHeights.min(), let high = cardHeights.max() {
                XCTAssertLessThanOrEqual(high - low, 1, "Live and offline cards share one height (\(tag)): \(cardHeights)")
            }
            let cardWidths = allCards.map(\.frame.width)
            if let low = cardWidths.min(), let high = cardWidths.max() {
                XCTAssertLessThanOrEqual(high - low, 1, "Cards share one column width (\(tag)): \(cardWidths)")
            }
            if chips.allSatisfy({ $0.exists }) {
                let row = chips[0].frame.union(chips[2].frame)
                for card in allCards {
                    XCTAssertGreaterThanOrEqual(card.frame.minX, row.minX - 1, "Card inside the margins (\(tag))")
                    XCTAssertLessThanOrEqual(card.frame.maxX, row.maxX + 1, "Card inside the margins (\(tag))")
                }
                // OT-15: the switch and Done sit on the same margins as the
                // chips, centred on one line.
                let tabSwitch = element("ph.transfer.tab").frame
                let doneFrame = element("ph.send.done").frame
                XCTAssertLessThanOrEqual(abs(tabSwitch.minX - row.minX), 2, "Switch on the leading margin (\(tag)): \(tabSwitch.minX) vs \(row.minX)")
                XCTAssertLessThanOrEqual(abs(doneFrame.maxX - row.maxX), 2, "Done's target on the trailing margin (\(tag)): \(doneFrame.maxX) vs \(row.maxX)")
                XCTAssertLessThanOrEqual(abs(tabSwitch.midY - doneFrame.midY), 1, "Switch and Done centred on one line (\(tag))")
                // OT-17: the three chips have one face. Their fill, sampled
                // at both ends (clear of icon and label), matches.
                // The Clipboard chip is the system paste control (the
                // owner's decision): its fill is the system's, so only
                // Photos and Files are compared for fill; all three for ink.
                checkChipsLookAlike(chips, tag: tag, fillChips: 2)
            }

            // Sized to the content: with no more than a row of cards and no
            // tray, the sheet starts well below the top of the window.
            let done = element("ph.send.done")
            if done.exists, cards.count <= 3, offline.count <= 3, !element("ph.send.trayItem").exists {
                let window = windowFrame()
                XCTAssertGreaterThan(done.frame.minY, window.minY + window.height * 0.25, "Sheet sized to its content (\(tag)): Done at \(done.frame.minY)")
            }

            // OT-15: on iPad the sheet is a card centred on the window, and
            // Send and Inbox are one size (switching doesn't move it).
            let sheet = element("ph.send.sheet")
            let sendFrame = sheet.exists ? sheet.frame : .zero
            if sheet.exists, UIDevice.current.userInterfaceIdiom == .pad {
                // Build 28: the first window element can read as zero;
                // the app's own window is the largest.
                let window = windowFrame()
                XCTAssertLessThanOrEqual(abs(sendFrame.midX - window.midX), 2, "Sheet centred across the window (\(tag)): \(sendFrame) in \(window)")
                XCTAssertLessThanOrEqual(abs(sendFrame.midY - window.midY), 2, "Sheet centred down the window (\(tag)): \(sendFrame) in \(window)")
                XCTAssertLessThanOrEqual(sendFrame.width, 561, "Sheet at most 560 wide (\(tag))")
            }
            if tapIfExists("ph.send.tab.inbox") {
                sleep(1)
                snap("inbox-\(tag)")
                if sheet.exists {
                    let inboxFrame = sheet.frame
                    XCTAssertLessThanOrEqual(abs(inboxFrame.height - sendFrame.height), 1, "Send and Inbox one height (\(tag)): \(sendFrame.height) / \(inboxFrame.height)")
                    XCTAssertLessThanOrEqual(abs(inboxFrame.midX - sendFrame.midX), 1, "Inbox doesn't move the sheet (\(tag))")
                    let empty = element("ph.inbox.empty")
                    if empty.exists {
                        let header = element("ph.send.header").frame
                        let panel = CGRect(x: inboxFrame.minX, y: header.maxY, width: inboxFrame.width, height: inboxFrame.maxY - header.maxY)
                        XCTAssertLessThanOrEqual(abs(empty.frame.midX - panel.midX), 2, "Nothing yet centred across (\(tag)): \(empty.frame) in \(panel)")
                        XCTAssertLessThanOrEqual(abs(empty.frame.midY - panel.midY), 4, "Nothing yet centred down (\(tag)): \(empty.frame) in \(panel)")
                    }
                }
                tapIfExists("ph.send.tab.send")
            }
            if !tapIfExists("ph.send.done") { dismissSheet() }
            sleep(1)
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// OT-14: badges draw above their controls' glass, never clipped.
    /// Runs on the free plan, where the header's Pro circles carry the lock
    /// (and the Send circle its unseen dot when the Inbox has new items).
    /// For each badge (`ph.badge.*`, exposed by `-qa.exposeBadges`): it
    /// touches its control, sits on the 4 pt grid relative to it, and its
    /// colour on screen is the badge's own (sampled from a screenshot), not
    /// the glass's: a badge under the glass reads washed out.
    func test25_BadgesAboveGlass() {
        launch(free: true)
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            snap("badges-\(tag)")
            let controls = ["ph.header.screen", "ph.header.capture", "ph.transfer.send"].map(element).filter(\.exists)
            let badges = ["proLock", "dot"].flatMap { kind in
                app.descendants(matching: .any).matching(identifier: "ph.badge.\(kind)").allElementsBoundByIndex.map { (kind, $0) }
            }
            if badges.isEmpty { snap("no-badges-\(tag)") }
            let shot = XCUIScreen.main.screenshot()
            for (kind, badge) in badges {
                let frame = badge.frame
                guard let control = controls.first(where: { $0.frame.insetBy(dx: -12, dy: -12).intersects(frame) }) else { continue }
                XCTAssertTrue(control.frame.intersects(frame), "\(kind) touches its control (\(tag)): \(frame) / \(control.frame)")
                let dx = (frame.minX - control.frame.minX).truncatingRemainder(dividingBy: 4)
                let dy = (frame.minY - control.frame.minY).truncatingRemainder(dividingBy: 4)
                XCTAssertLessThanOrEqual(min(abs(dx), 4 - abs(dx)), 0.5, "\(kind) on the 4 pt grid (\(tag))")
                XCTAssertLessThanOrEqual(min(abs(dy), 4 - abs(dy)), 0.5, "\(kind) on the 4 pt grid (\(tag))")
                // The lock tile's left edge (clear of its glyph); the dot's centre.
                let point = kind == "proLock" ? CGPoint(x: frame.minX + 3, y: frame.midY) : CGPoint(x: frame.midX, y: frame.midY)
                if let colour = pixel(at: point, in: shot) {
                    XCTAssertGreaterThan(colour.b - colour.r, 60, "\(kind) drawn above the glass, in its own blue (\(tag)): rgb \(colour)")
                }
            }
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// OT-18: the header's compact ⌘K button, "✦ Ask" since layout A. In
    /// iPad landscape: at most 120 pt wide, 44 tall, centred on the header's line; a tap opens Ask in
    /// the column with its field focused, and the button then reads open;
    /// with Ask back to the deck, ⌘K opens it again.
    func test26_HeaderAskButton() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        let ask = element("ph.ask")
        guard ask.waitForExistence(timeout: 3) else {
            snap("no-ask-button")
            XCUIDevice.shared.orientation = .portrait
            return
        }
        snap("header-ask-button")
        XCTAssertLessThanOrEqual(ask.frame.width, 120, "Compact ⌘K button, not a field: \(ask.frame)")
        XCTAssertLessThanOrEqual(abs(ask.frame.height - 44), 1, "44 pt tall: \(ask.frame)")
        let more = element("ph.header.more")
        if more.exists {
            XCTAssertLessThanOrEqual(abs(ask.frame.midY - more.frame.midY), 1, "On the header's line with More")
            XCTAssertLessThan(ask.frame.maxX, more.frame.minX, "In the trailing cluster, before More")
        }
        ask.tap()
        sleep(1)
        snap("header-ask-open")
        XCTAssertTrue(element("ph.ask.field").waitForExistence(timeout: 3), "⌘K button opens Ask")
        if element("ph.column.deck").exists {
            let value = ask.value as? String ?? ""
            XCTAssertTrue(value.hasPrefix("Open"), "The button shows Ask is open: \(value)")
            element("ph.column.deck").tap()
            sleep(1)
            app.typeKey("k", modifierFlags: .command)
            sleep(1)
            snap("header-ask-cmd-k")
            XCTAssertTrue(element("ph.ask.field").waitForExistence(timeout: 3), "⌘K still opens Ask")
            closeAsk()
        } else {
            closeAsk()
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// The arrow joystick (`RD-live-sync-and-caret.md` §1.5): hold an
    /// arrow cap, drag, hold, release, and the joystick sent several
    /// presses; a longer drag sends more in the same time; a plain tap on
    /// an arrow is still one arrow. Each arrow stays its own button and
    /// "Move the caret" is there for VoiceOver. The presses are ←/⌥← on
    /// the Mac's front app (the caret moves); nothing is typed.
    func test27_ArrowJoystick() {
        launch()
        guard connect() else { return }
        sleep(1)
        guard openTypePanel() else { return }
        XCTAssertTrue(element("ph.type.panel").waitForExistence(timeout: 3), "The Type panel didn't open")
        sleep(1)
        let right = element("ph.type.key.right"), left = element("ph.type.key.left")
        let probe = element("ph.type.joystick.last")
        guard right.waitForExistence(timeout: 3), probe.waitForExistence(timeout: 3) else {
            snap("missing-joystick")
            XCTFail("No arrow caps or no joystick probe (is -qa.exposeJoystick set?)")
            return
        }
        for id in ["up", "down", "left", "right"] {
            XCTAssertTrue(element("ph.type.key.\(id)").isHittable, "The \(id) arrow isn't its own button")
        }
        XCTAssertTrue(element("ph.type.joystick").exists, "No adjustable \"Move the caret\" element for VoiceOver")
        snap("joystick-before")

        /// Holds the → cap 0.6 s, drags `dx` without lifting, holds 1 s
        /// there; returns the presses the joystick sent.
        func drive(_ dx: CGFloat) -> Int? {
            let start = right.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: .slow, thenHoldForDuration: 1.0)
            sleep(1)
            let value = probe.value as? String ?? ""
            XCTAssertTrue(value.hasPrefix("joystick "), "Hold and drag didn't run the joystick: \(value)")
            return value.split(separator: " ").last.flatMap { Int($0) }
        }
        let near = drive(-30)
        snap("joystick-near")
        let far = drive(-110)
        snap("joystick-far")
        if let near, let far {
            XCTAssertGreaterThanOrEqual(near, 3, "A 30 pt drag held 1 s sent \(near) presses")
            XCTAssertGreaterThan(far, near, "Farther didn't go faster: \(near) → \(far)")
        }

        // A plain tap is one arrow, with no joystick.
        left.tap()
        sleep(1)
        XCTAssertEqual(probe.value as? String, "tap left", "A tap on ← didn't send one arrow")
        snap("joystick-tap")
        tapIfExists("ph.type.close")
        sleep(1)
    }

    /// OT-10: the capture preview fills the screen. Takes the default
    /// capture and asserts, in portrait, that the picture fills the width
    /// (or, for a tall capture, most of the height), sits centred between
    /// the header and the dock, and that the dock is anchored at the
    /// bottom; double-tap zooms in and back out; then the same in
    /// landscape.
    func test24_CapturePreviewFillsPortrait() {
        useFullScreenAppsIfAsked()
        XCUIDevice.shared.orientation = .portrait
        launch()
        guard connect() else { return }
        guard tapIfExists("ph.header.capture") else { return }
        let picture = element("ph.capture.preview")
        guard picture.waitForExistence(timeout: 15) else {
            snap("missing-ph.capture.preview")
            dismissSheet()
            return
        }
        sleep(1)
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            snap("capture-\(tag)")
            let window = windowFrame()
            let well = element("ph.capture.well").exists ? element("ph.capture.well").frame : picture.frame
            let dock = element("ph.capture.dock")
            guard dock.exists else { snap("missing-ph.capture.dock-\(tag)"); continue }

            // Aspect-fit: one side meets the room's edge (16 pt margins).
            let fillsWidth = well.width >= window.width - 2 * 16 - 2
            let fillsHeight = well.height >= (dock.frame.minY - well.minY) - 2 * 12 - 2
            XCTAssertTrue(fillsWidth || fillsHeight, "Picture fills the room (\(tag)): \(well) in \(window)")
            if orientation == .portrait, well.width >= well.height {
                XCTAssertTrue(fillsWidth, "A wide capture fills the width in portrait: \(well.width) of \(window.width)")
            }
            // Build 27 bug 4: `ph.capture.dock` is the dock's card, a row
            // of actions tall, not a frame running past the window.
            XCTAssertLessThan(dock.frame.height, 160, "The dock's frame is the card (\(tag)): \(dock.frame)")
            XCTAssertEqual(picture.frame.width, well.width, accuracy: 1, "ph.capture.preview is the well's frame (\(tag))")
            // The dock is at the bottom, under the picture, clear of the
            // home indicator.
            XCTAssertGreaterThanOrEqual(dock.frame.minY, well.maxY, "Dock under the picture (\(tag))")
            XCTAssertGreaterThan(dock.frame.maxY, window.maxY - 64, "Dock anchored at the bottom (\(tag)): \(dock.frame)")
            XCTAssertLessThanOrEqual(dock.frame.maxY, window.maxY, "Dock inside the window (\(tag))")
            // No empty band: the picture is centred between the header
            // (its close button) and the dock.
            let close = app.buttons["Close capture"].firstMatch
            if close.exists {
                let above = well.minY - close.frame.maxY
                let below = dock.frame.minY - well.maxY
                XCTAssertLessThanOrEqual(abs(above - below), 4, "Picture centred between header and dock (\(tag)): \(above) above, \(below) below")
            }

            picture.doubleTap()
            sleep(1)
            snap("capture-zoomed-\(tag)")
            picture.doubleTap()
            sleep(1)
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        dismissSheet()
    }

    // MARK: - Helpers

    /// Build 22 (P2): the lock banner sits under the header and never
    /// draws over the Mac pill. Records `banner-overlaps-header` if it does.
    private func checkBannerBelowHeader() {
        let banner = element("ph.status.locked")
        let pill = element("ph.header.macPill")
        guard banner.waitForExistence(timeout: 1), pill.exists else { return }
        snap("lock-banner")
        if banner.frame.minY < pill.frame.maxY - 1 {
            snap("banner-overlaps-header")
        }
    }

    /// The mirror's toolbar fades after 3 s. Off, a tap on the picture
    /// brings it back; on (OR-16), a tap where the toolbar sits does.
    private func revealMirrorToolbar() {
        let toggle = element("ph.mirror.pointerControl")
        if toggle.exists, toggle.isHittable { return }
        let pane = element("ph.mirror")
        guard pane.exists else { return }
        pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        sleep(1)
    }

    /// Opens Ask: the tab bar's Ask on compact windows, the Ask field or
    /// circle (`ph.ask`) on iPad, where it opens in the right column when
    /// the arrangement has one.
    @discardableResult
    private func openAsk() -> Bool {
        if element("ph.tab.ask").waitForExistence(timeout: 2) {
            return tapIfExists("ph.tab.ask")
        }
        return tapIfExists("ph.ask")
    }

    /// Closes the Ask sheet, or returns the right column to the deck.
    // MARK: - Layout A + C (shell-edges)

    /// Layout A (`08-Deck-Rethink.md` §8), iPad landscape: no sidebar or
    /// column buttons in the header. Swiping the Macs sidebar toward the
    /// leading edge hides it and leaves `ph.edge.left`; a tap on it brings
    /// the sidebar back. Swiping the column's Deck | Ask row toward the
    /// trailing edge collapses it to `ph.edge.right`; swiping in from that
    /// handle opens it. Portrait has neither handle.
    func test40_EdgeHandles() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("edges-landscape")
        XCTAssertFalse(element("ph.header.sidebar").exists, "No sidebar button in the header")
        // Build 38 (VG-029): the open column shows its collapse button in
        // landscape too (iPad; the iPhone rail's column never collapses).
        if isPad {
            XCTAssertTrue(element("ph.column.collapse").waitForExistence(timeout: 3), "The open column has a collapse button in landscape")
        }

        let card = element("ph.sidebar.mac")
        if card.waitForExistence(timeout: 3) {
            card.swipeLeft()
            sleep(1)
            snap("edges-sidebar-hidden")
            checkSwipeOpenedNoSheet("test40")
            // Build 34: the swipe must leave the handle (the cards were
            // hidden from the walks in build 33, so this never ran).
            XCTAssertTrue(element("ph.edge.left").waitForExistence(timeout: 3), "Swiping the sidebar out didn't leave the left handle")
        } else if isPad {
            snap("edges-no-sidebar-card")
        }
        let left = element("ph.edge.left")
        if left.waitForExistence(timeout: 3) {
            XCTAssertGreaterThanOrEqual(left.frame.width, 44, "44 pt touch target: \(left.frame)")
            XCTAssertLessThan(left.frame.minX, 40, "On the leading edge: \(left.frame)")
            if !left.isHittable { reportCover(of: left, tag: "ph.edge.left-test40") }
            left.tap()
            sleep(1)
            snap("edges-sidebar-shown")
            XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The left handle opens the Macs sidebar")
            XCTAssertFalse(element("ph.edge.left").exists, "The left handle stayed with the sidebar open")
        } else {
            snap("edges-no-left-handle")
        }

        let deckSwitch = element("ph.column.deck")
        // Build 34: iPhone landscape (the rail) keeps its column: it holds
        // the header, so it never collapses (`RightColumnPlan`, rail) and
        // has no handles. Only windows with handles collapse by a swipe.
        if !isPad {
            snap("edges-rail-column-stays")
            XCTAssertFalse(element("ph.edge.right").exists, "The iPhone rail has no right handle")
        } else if deckSwitch.waitForExistence(timeout: 3) {
            deckSwitch.swipeRight()
            sleep(1)
            snap("edges-column-collapsed")
            let right = element("ph.edge.right")
            if right.waitForExistence(timeout: 3) {
                XCTAssertGreaterThanOrEqual(right.frame.width, 44, "44 pt touch target: \(right.frame)")
                right.swipeLeft()
                sleep(1)
                snap("edges-column-swiped-in")
                XCTAssertTrue(element("ph.column.deck").waitForExistence(timeout: 3), "Swiping in from the right handle opens the column")
            } else {
                XCTFail("Swiping the Deck | Ask row toward the edge should collapse the column")
            }
        }

        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        snap("edges-portrait")
        XCTAssertFalse(element("ph.edge.left").exists, "No handles in portrait")
        XCTAssertFalse(element("ph.edge.right").exists, "No handles in portrait")
    }

    /// Layout C: in iPad landscape with the sidebar hidden, tapping the Mac
    /// pill opens the Macs sidebar; with it showing, the pill opens My
    /// Macs. With one Mac the pill has no "Next Mac" action; with two or
    /// more, a swipe on it switches (recorded as screenshots).
    func test41_MacPillOpensSidebar() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        let card = element("ph.sidebar.mac")
        if card.waitForExistence(timeout: 3) {
            card.swipeLeft()
            sleep(1)
            checkSwipeOpenedNoSheet("test41")
        }
        let pill = element("ph.header.macPill")
        guard pill.waitForExistence(timeout: 3) else {
            snap("pill-missing")
            XCUIDevice.shared.orientation = .portrait
            return
        }
        if element("ph.edge.left").exists {
            pill.tap()
            sleep(1)
            snap("pill-opens-sidebar")
            XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The pill opens the Macs sidebar")
            XCTAssertFalse(element("ph.edge.left").exists, "The left handle stayed after the pill opened the sidebar")
            XCTAssertFalse(app.buttons["Add another Mac"].exists, "The pill opened My Macs, not the sidebar")
        } else if isPad {
            // Build 34: on iPad landscape the card swipe must hide the
            // sidebar, or the pill's sidebar path is never checked.
            snap("pill-sidebar-not-hidden")
            XCTFail("The Macs sidebar didn't hide, so the pill's sidebar tap wasn't checked")
        }
        let macs = app.descendants(matching: .any).matching(identifier: "ph.sidebar.mac").count
        if macs >= 2 {
            pill.swipeLeft()
            sleep(3)
            snap("pill-swiped-next")
        } else {
            pill.swipeLeft()
            sleep(1)
            snap("pill-one-mac-no-swipe")
        }
        pill.tap()
        sleep(1)
        snap("pill-opens-my-macs")
        dismissSheet()
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// The header's "✦ Ask" opens the right column on its Ask tab with the
    /// field focused, opening the column first when it is collapsed.
    func test42_AskOpensCollapsedColumn() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        let deckSwitch = element("ph.column.deck")
        if deckSwitch.waitForExistence(timeout: 3) {
            deckSwitch.swipeRight()
            sleep(1)
        }
        snap("ask-column-collapsed")
        let ask = element("ph.ask")
        guard ask.waitForExistence(timeout: 3) else {
            snap("ask-missing")
            XCUIDevice.shared.orientation = .portrait
            return
        }
        XCTAssertEqual(ask.label, "Ask")
        ask.tap()
        sleep(1)
        snap("ask-column-opened")
        XCTAssertTrue(element("ph.column.ask").waitForExistence(timeout: 3), "Ask opens the column")
        XCTAssertTrue(element("ph.ask.field").waitForExistence(timeout: 3), "on its Ask tab")
        closeAsk()
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    private func closeAsk() {
        let deckSwitch = element("ph.column.deck")
        if deckSwitch.exists, deckSwitch.isHittable {
            deckSwitch.tap()
            sleep(1)
        } else {
            dismissSheet()
        }
    }

    /// Build 36 (`test19`, iPad): taps Ask's Plan button. In the column the
    /// palette grows above the field as you type; the app keeps the field
    /// in view (`AskFieldReveal`). If the button isn't in view the walk
    /// fails with the frames, then plans through the palette's "Ask" row
    /// (which only plans), so the rest of the walk still runs.
    @discardableResult
    private func submitAsk(_ what: String) -> Bool {
        let submit = element("ph.ask.submit")
        guard submit.waitForExistence(timeout: 3) else {
            snap("missing-ph.ask.submit")
            XCTFail("No Plan button (ph.ask.submit) \(what)")
            return false
        }
        if !submit.isHittable { sleep(1) } // the reveal's scroll settling
        guard submit.isHittable else {
            snap("not-hittable-ph.ask.submit")
            let keyboard = app.keyboards.firstMatch
            XCTFail("Ask's Plan button isn't in view \(what): \(submit.frame) in \(windowFrame()), field \(element("ph.ask.field").frame), keyboard \(keyboard.exists ? keyboard.frame : .zero)")
            reportCover(of: submit, tag: "ph.ask.submit")
            let askRow = element("ph.palette.ask")
            if askRow.exists, askRow.isHittable {
                askRow.tap()
                return true
            }
            return false
        }
        submit.tap()
        return true
    }

    private func launch(onboarded: Bool = true, free: Bool? = nil, extraArguments: [String] = []) {
        app = XCUIApplication()
        let isFree = free ?? (ProcessInfo.processInfo.environment["PH_QA_FREE"] == "1")
        app.launchArguments += [
            "-settings.hasCompletedOnboarding", onboarded ? "YES" : "NO",
            "-store.developerUnlock", isFree ? "NO" : "YES",
            // OT-14: badges become findable (`ph.badge.<kind>`) for test25.
            "-qa.exposeBadges", "YES",
            // The arrow joystick's last gesture (`ph.type.joystick.last`)
            // for test27.
            "-qa.exposeJoystick", "YES",
        ] + extraArguments
        app.launch()
        acceptSystemAlerts()
    }

    /// Accepts system permission prompts (Local Network on first launch,
    /// Camera for the scanner, Photos). Discovery stalls until Local
    /// Network is answered, and the interruption monitor only runs when
    /// the test touches the app.
    private func acceptSystemAlerts(timeout: TimeInterval = 3) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return }
        snap("system-alert")
        for label in ["Allow", "OK", "Allow Full Access", "Allow Access to All Photos"] {
            let button = alert.buttons[label]
            if button.exists {
                button.tap()
                sleep(1)
                return
            }
        }
    }

    private func openSettings() -> Bool {
        guard connect() else { return false }
        guard tapIfExists("ph.header.more") else { return false }
        // Build 36 (`test09`, `test12`, `test35`, `test49`): the menu's own
        // item. `app.buttons["Settings"].firstMatch` found the hidden ⌘,
        // command first (frame {inf, inf}), which can't be tapped.
        guard let settings = menuItem("ph.header.settings", label: "Settings") else {
            snap("missing-settings-item")
            XCTFail("The header's More menu has no Settings item on screen (ph.header.settings)")
            return false
        }
        settings.tap()
        sleep(1)
        return true
    }

    /// Build 36: an open menu's item, by its ID, else by its label, but
    /// only one that is on screen and hittable. Hidden ⌘ commands share
    /// their labels with menu items and read as frame {inf, inf}.
    private func menuItem(_ id: String, label: String, timeout: TimeInterval = 2) -> XCUIElement? {
        let window = windowFrame()
        let byID = element(id)
        if byID.waitForExistence(timeout: timeout), isOnScreen(byID, in: window), byID.isHittable { return byID }
        let byLabel = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
        return byLabel.first { isOnScreen($0, in: window) && $0.isHittable }
    }

    /// A finite, non-empty frame that meets the window.
    private func isOnScreen(_ el: XCUIElement, in window: CGRect? = nil) -> Bool {
        guard el.exists else { return false }
        let f = el.frame
        guard f.minX.isFinite, f.minY.isFinite, f.width.isFinite, f.height.isFinite, f.width > 0, f.height > 0 else { return false }
        return (window ?? windowFrame()).intersects(f)
    }

    /// Build 36 (`test37`, `test58`): the strip's More that is on screen
    /// (the walk read a copy laid out past the window before).
    private func visibleMore() -> XCUIElement? {
        let window = windowFrame()
        let all = app.descendants(matching: .any).matching(identifier: "ph.chip.more").allElementsBoundByIndex
        return all.first { isOnScreen($0, in: window) }
    }

    /// Build 38 (`test37`, `test58`): whether the Shortcuts sheet shows
    /// its "No shortcuts match" line. The walks asked
    /// `app.staticTexts.containing(…)`, which matches a static text with a
    /// *descendant* that fits, and a text has none, so it never matched,
    /// even when the sheet had filtered.
    private func searchFiltered(timeout: TimeInterval = 3) -> Bool {
        if element("ph.apps.shortcuts.noMatch").waitForExistence(timeout: timeout) { return true }
        return app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "No shortcuts match")).firstMatch.exists
    }

    /// Every `ph.chip.more` and its frame, for a failure message.
    private func moreFrames() -> String {
        let all = app.descendants(matching: .any).matching(identifier: "ph.chip.more").allElementsBoundByIndex
        return all.isEmpty ? "none" : all.map { "\($0.frame)" }.joined(separator: ", ")
    }

    /// Build 36 (`test40`, `test41`, `test59`): a swipe on a sidebar card
    /// must not also tap it. It did: the current Mac's card opened My
    /// Macs, which then took the next tap on the pill or the handle. Fails
    /// if My Macs is up, and closes it so the walk can go on.
    private func checkSwipeOpenedNoSheet(_ tag: String) {
        let myMacs = element("ph.macs.done").exists || app.buttons["Add another Mac"].exists
        guard myMacs else { return }
        snap("swipe-opened-my-macs-\(tag)")
        XCTFail("Swiping the sidebar out also opened My Macs (\(tag))")
        if element("ph.macs.done").exists, element("ph.macs.done").isHittable {
            element("ph.macs.done").tap()
            sleep(1)
        } else {
            dismissSheet()
        }
    }

    /// Closes the menu `id` opened without tapping anything in it or under
    /// it.
    ///
    /// Build 38 (`test69`, `test72`; iPhone landscape, iPad at AX3): the
    /// header's More menu opens *on top of* its button, so the old tap at
    /// the button's centre landed on the menu's first item, Settings, and
    /// its sheet covered the rest of the walk. The button is never tapped
    /// now. While the menu is up: Escape first; if it is still up, a tap
    /// on a point of the window clear of the menu and its button (an open
    /// menu takes that tap only to close it). Nothing is tapped once the
    /// menu has gone, so no tap can reach the shell under it.
    private func closeMenu(openedBy id: String, item: String) {
        let window = windowFrame()
        let open = element(item)
        // A closed menu's items leave the tree; "exists on screen" is
        // enough (an AX3 item can be up and still not report hittable).
        func isUp() -> Bool { open.exists && isOnScreen(open, in: window) }
        guard isUp() else { return }
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        sleep(1)
        if isUp() {
            let anchor = element(id)
            var keepClear: [CGRect] = []
            if anchor.exists, isOnScreen(anchor, in: window) { keepClear.append(anchor.frame.insetBy(dx: -8, dy: -8)) }
            // The open menu: XCTest's menu element if it reports one, and
            // every on-screen item we know of, grown by a row so the gaps
            // between items count too.
            keepClear += app.menus.allElementsBoundByIndex.filter { isOnScreen($0, in: window) }.map { $0.frame.insetBy(dx: -16, dy: -16) }
            for itemID in [item, "ph.header.settings", "ph.header.disconnect"] {
                let el = element(itemID)
                if el.exists, isOnScreen(el, in: window) { keepClear.append(el.frame.insetBy(dx: -24, dy: -56)) }
            }
            if let outside = pointOutside(keepClear, in: window) {
                let origin = app.frame.origin
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: outside.x - origin.x, dy: outside.y - origin.y))
                    .tap()
                sleep(1)
            } else {
                XCTFail("No point clear of the menu opened by \(id) to close it with: \(keepClear) in \(window)")
            }
        }
        XCTAssertFalse(isUp(), "The menu opened by \(id) didn't close")
        XCTAssertFalse(element("ph.settings").exists, "Closing the menu opened by \(id) opened Settings")
    }

    /// A point in `window` (app coordinates) clear of every rect in
    /// `avoid`, from the window's corners and edge middles in, or `nil`.
    private func pointOutside(_ avoid: [CGRect], in window: CGRect) -> CGPoint? {
        // The old dismiss point (top centre) first, then the window's
        // middle and its left side.
        let fractions: [(CGFloat, CGFloat)] = [
            (0.5, 0.06), (0.5, 0.5), (0.25, 0.5), (0.5, 0.3), (0.25, 0.3),
            (0.1, 0.5), (0.5, 0.7), (0.1, 0.2), (0.1, 0.8),
        ]
        for (fx, fy) in fractions {
            let point = CGPoint(x: window.minX + window.width * fx, y: window.minY + window.height * fy)
            if !avoid.contains(where: { $0.contains(point) }) { return point }
        }
        return nil
    }

    /// Picks the Mac (`macRow()`) and waits for the shell. Returns false
    /// (with a screenshot) if no Mac shows up or it never allows us.
    ///
    /// VQ-103: a Mac this simulator isn't paired with is never tapped, so
    /// the Mac is never left showing an Allow prompt nobody answers:
    /// - with PH_QA_PAIRCODE_FILE, the walk pairs by code from the picker's
    ///   Pair sheet (the code goes out with the request, so the Mac
    ///   doesn't ask);
    /// - without it, the walk is skipped with a `skipped-unpaired` snapshot
    ///   and a "SKIPPED" activity naming the fix.
    /// PH_QA_ALLOW_PROMPT=1 keeps the old behaviour (tap and wait for a
    /// person to click Allow). Whatever happens, a request still waiting
    /// at the deadline is withdrawn.
    @discardableResult
    private func connect(timeout: TimeInterval = 90) -> Bool {
        let pill = element("ph.header.macPill")
        if pill.waitForExistence(timeout: 6) {
            // A paired Mac reconnects by itself; give it a moment.
            for _ in 0..<8 where !isConnected() { sleep(1) }
            if isConnected() { sleep(1); return true }
        }
        let row = macRow()
        acceptSystemAlerts(timeout: 1)
        checkConnectToastClearOfPair()
        guard row.waitForExistence(timeout: 45) else {
            snap("no-mac-found")
            return false
        }
        let name = rowName(row)
        let allowsPrompt = ProcessInfo.processInfo.environment["PH_QA_ALLOW_PROMPT"] == "1"
        if isPairedRow(row) || allowsPrompt {
            row.tap()
            sleep(1)
            snap("waiting-for-allow")
        } else if let code = pairingCode() {
            guard pairFromPicker(code, macName: name) else {
                withdrawRequest()
                return false
            }
        } else {
            skipConnect("This simulator isn’t paired with \(name), so the connect walks are skipped and no request was sent to the Mac. Set TEST_RUNNER_PH_QA_PAIRCODE_FILE to a file holding the Mac’s pairing code (Pair a device on the Mac) to pair it, or TEST_RUNNER_PH_QA_ALLOW_PROMPT=1 if someone will click Allow.")
            return false
        }
        let deadline = Date().addingTimeInterval(timeout)
        var triedCode = false
        while Date() < deadline {
            if isConnected() { break }
            if !triedCode, let code = pairingCode(), element("ph.authorization.enterCode").exists {
                triedCode = true
                enterPairingCode(code)
            }
            sleep(1)
        }
        guard isConnected() else {
            snap("never-allowed")
            withdrawRequest()
            return false
        }
        sleep(2)
        return true
    }

    /// VQ-107: while the launch reconnect waits, "Connecting to <Mac>…"
    /// and its Cancel sit under the picker's Pair and Settings, never over
    /// them, and the text isn't squeezed (at AX3 it read "Con- / necti…").
    private func checkConnectToastClearOfPair() {
        let toast = element("ph.connect.toast"), cancel = element("ph.connect.cancel"), pair = element("ph.connect.pair")
        guard toast.exists, pair.exists else { return }
        snap("picker-connecting")
        XCTAssertFalse(toast.frame.intersects(pair.frame), "The connecting toast covers Pair: \(toast.frame) / \(pair.frame)")
        if cancel.exists {
            XCTAssertFalse(cancel.frame.intersects(pair.frame), "The toast's Cancel covers Pair: \(cancel.frame) / \(pair.frame)")
        }
        XCTAssertGreaterThan(toast.frame.width, 120, "The connecting toast is squeezed: \(toast.frame)")
    }

    /// Whether the picker row says this device is paired with the Mac. Rows
    /// read "<name>, my Mac, paired, nearby" to VoiceOver.
    private func isPairedRow(_ row: XCUIElement) -> Bool {
        row.label.components(separatedBy: ", ").dropFirst().contains { $0.lowercased() == "paired" }
    }

    /// The Mac's name from its picker row's label.
    private func rowName(_ row: XCUIElement) -> String {
        row.label.components(separatedBy: ", ").first ?? row.label
    }

    /// VQ-103: pairs with `macName` by code from the picker's Pair sheet,
    /// without tapping its row. Picks the Mac on the "Pair with" row when
    /// several are listed (VQ-100); a full code sends itself, the sheet
    /// closes and the app connects with the code.
    private func pairFromPicker(_ code: String, macName: String) -> Bool {
        guard tapIfExists("ph.connect.pair") else { return false }
        let field = element("ph.pairing.codeField")
        guard field.waitForExistence(timeout: 3) else {
            snap("missing-ph.pairing.codeField")
            dismissSheet()
            return false
        }
        let chooser = element("ph.pairing.macChooser")
        if chooser.exists, !chooser.label.localizedCaseInsensitiveContains(macName) {
            chooser.tap()
            let option = app.buttons.matching(NSPredicate(
                format: "label BEGINSWITH[c] %@ AND identifier != %@", macName, "ph.connect.macRow"
            )).firstMatch
            guard option.waitForExistence(timeout: 2) else {
                snap("pair-chooser-missing-mac")
                dismissMenu()
                dismissSheet()
                return false
            }
            option.tap()
            sleep(1)
        }
        snap("pair-sheet-from-picker")
        field.tap()
        field.typeText(code)
        snap("pairing-code-typed")
        sleep(2)
        // Still open: the code didn't send itself (no Mac chosen, or a
        // typo the check digit caught).
        if field.exists {
            if !tapIfExists("ph.pairing.reconnect", timeout: 1) {
                snap("pair-sheet-stuck")
                dismissSheet()
                return false
            }
            sleep(1)
        }
        snap("pairing-sent")
        return true
    }

    /// Withdraws a request this walk left waiting, so the Mac isn't left
    /// showing an Allow prompt (VQ-103): the approval card's Disconnect, or
    /// the connecting toast's Cancel.
    private func withdrawRequest() {
        for id in ["ph.authorization.disconnect", "ph.authorization.dismiss", "ph.connect.cancel"] {
            let button = element(id)
            if button.exists, button.isHittable {
                button.tap()
                sleep(1)
                snap("request-withdrawn")
                return
            }
        }
    }

    /// Records why a walk is skipped: a snapshot, a named activity in the
    /// result bundle, and a line in the log.
    /// True when the Mac's front app is the scratch app the walks may type
    /// into (`PH_QA_SCRATCH_APP`, default TextEdit), read from the Type
    /// panel's "Typing into …" line. Checked before every step that types
    /// on the Mac: in build 25 the front app changed mid-run and a walk typed
    /// into another app. When the line isn't shown, the step is allowed
    /// (nothing reaches the Mac without the Type panel).
    private func ensureScratchFrontmost() -> Bool {
        let scratch = ProcessInfo.processInfo.environment["PH_QA_SCRATCH_APP"] ?? "TextEdit"
        let target = element("ph.type.target")
        guard target.waitForExistence(timeout: 2) else { return true }
        if target.label.localizedCaseInsensitiveContains(scratch) { return true }
        snap("skipped-typing-front-app-not-\(slug(scratch))")
        print("PixelHandUITests: skipped a typing step because the Mac's front app isn't \(scratch) (\(target.label)).")
        return false
    }

    private func skipConnect(_ reason: String) {
        snap("skipped-unpaired")
        XCTContext.runActivity(named: "SKIPPED: \(reason)") { _ in }
        print("PH_QA SKIPPED \(name): \(reason)")
    }

    /// VQ-092: with the iPad simulator's windowing on, the app stays a
    /// portrait window when the device rotates, so the landscape walks
    /// captured portrait. With PH_QA_FULLSCREEN=1 (set
    /// TEST_RUNNER_PH_QA_FULLSCREEN=1) this sets Settings › Multitasking &
    /// Gestures to Full Screen Apps first. iPad only; a snapshot names
    /// any step it couldn't find, and the walk goes on either way.
    private func useFullScreenAppsIfAsked() {
        guard ProcessInfo.processInfo.environment["PH_QA_FULLSCREEN"] == "1",
              UIDevice.current.userInterfaceIdiom == .pad else { return }
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let multitasking = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Multitasking")).firstMatch
        var found = multitasking.waitForExistence(timeout: 3)
        // The row can sit below the fold of the sidebar.
        for _ in 0..<4 where !found || !multitasking.isHittable {
            settings.swipeUp()
            found = multitasking.exists
        }
        guard found, multitasking.isHittable else {
            snap("fullscreen-missing-multitasking")
            settings.terminate()
            return
        }
        multitasking.tap()
        let fullScreen = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Full Screen Apps")).firstMatch
        if fullScreen.waitForExistence(timeout: 3), fullScreen.isHittable {
            fullScreen.tap()
            sleep(1)
            snap("fullscreen-set")
        } else {
            snap("fullscreen-missing-option")
        }
        settings.terminate()
    }

    /// The picker's row for the Mac to test against (VQ-096): the one whose
    /// name starts with PH_QA_MAC_NAME (set TEST_RUNNER_PH_QA_MAC_NAME), so
    /// another Mac on the network isn't sent a request; the first Mac when
    /// it isn't set. Rows read "<name>, my Mac, paired, nearby" to
    /// VoiceOver, so the name leads the label.
    private func macRow() -> XCUIElement {
        let rows = app.descendants(matching: .any).matching(identifier: "ph.connect.macRow")
        guard let name = ProcessInfo.processInfo.environment["PH_QA_MAC_NAME"]?
            .trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
        else { return rows.firstMatch }
        return rows.matching(NSPredicate(format: "label BEGINSWITH[c] %@", name)).firstMatch
    }

    /// The shell is up and no approval or refusal card covers it.
    private func isConnected() -> Bool {
        element("ph.header.macPill").exists
            && !element("ph.authorization.disconnect").exists
            && !element("ph.authorization.dismiss").exists
            && !element("ph.authorization.enterCode").exists
    }

    /// The pairing code the QA script read from the Mac's pairing window,
    /// from the file named by PH_QA_PAIRCODE_FILE (any text; the digits
    /// are used).
    private func pairingCode() -> String? {
        guard let path = ProcessInfo.processInfo.environment["PH_QA_PAIRCODE_FILE"],
              let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let line = text.split(separator: "\n").first { $0.contains("Pairing code") } ?? Substring(text)
        let digits = line.filter(\.isNumber)
        return digits.count >= 6 ? String(digits.prefix(8)) : nil
    }

    private func enterPairingCode(_ code: String) {
        guard tapIfExists("ph.authorization.enterCode") else { return }
        let field = element("ph.pairing.codeField")
        guard field.waitForExistence(timeout: 3) else { return }
        field.tap()
        field.typeText(code)
        snap("pairing-code-typed")
        tapIfExists("ph.pairing.pair")
        sleep(2)
        snap("after-pair")
    }

    // MARK: - Live text sync (protocol 17)

    /// Live text sync walks. They type into the Mac's front app, so they
    /// run only with `PH_QA_LIVE_SYNC=1`, and expect the QA script to have
    /// TextEdit in front on the Mac with a new, empty plain-text document
    /// (`open -a TextEdit`, ⌘N, ⇧⌘T). Optional:
    ///   PH_QA_LIVE_SYNC_MARKER=<text>  text the QA script types on the Mac
    ///     while test28 waits (e.g. `osascript -e 'tell application
    ///     "System Events" to keystroke "<text>"'`).
    ///   PH_QA_LIVE_SYNC_OUT=<path>  test30 writes what the Mac's document
    ///     must hold there, for the script to compare with TextEdit's
    ///     text afterwards (`osascript -e 'tell application "TextEdit" to
    ///     get text of document 1'`): they must be equal.
    ///   PH_QA_LIVE_SYNC_READY=<path>  (b37) test28 writes the marker there
    ///     once Live is synced and focused; the script waits for the file,
    ///     then types the marker (so it never types too early or too late).
    ///   PH_QA_LIVE_SYNC_APP=<name>  the Mac app the walks expect in front
    ///     (default TextEdit). b37: they check the Type panel's target chip
    ///     ("Typing into TextEdit") and say what's in front instead, so a
    ///     Simulator or Claude window in front of TextEdit (build 36,
    ///     `test29`'s "No text field") reads as setup, not as a sync bug.
    ///     TextEdit's document must have the keyboard focus (click into it
    ///     after the reset), and nothing may take the front while they run.
    private func openSyncedLiveField(_ tag: String) -> (field: XCUIElement, badge: XCUIElement)? {
        guard ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC"] == "1" else {
            snap("skipped-live-sync")
            XCTContext.runActivity(named: "SKIPPED: set PH_QA_LIVE_SYNC=1 with TextEdit in front on the Mac") { _ in }
            return nil
        }
        launch()
        guard connect() else { return nil }
        sleep(1)
        guard openTypePanel() else { return nil }
        let field = element("ph.type.field")
        guard field.waitForExistence(timeout: 3) else {
            snap("missing-ph.type.field")
            return nil
        }
        // Build 30: the panel remembers its mode, and an earlier walk
        // (test18) leaves it in Compose; live sync is Live's.
        let live = element("ph.type.mode.live")
        if live.waitForExistence(timeout: 2), !live.isSelected {
            XCTAssertTrue(tapIfExists("ph.type.mode.live"), "Couldn't switch the Type panel to Live")
            sleep(1)
        }
        if live.exists {
            XCTAssertTrue(live.isSelected, "The Type panel isn't in Live (\(tag))")
        }
        let badge = element("ph.type.sync")
        XCTAssertTrue(badge.waitForExistence(timeout: 3), "Live has no sync badge")
        // The Mac's state arrives within a moment of opening Live.
        let synced = NSPredicate(format: "label == %@", "In sync with the Mac")
        if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: synced, object: badge)], timeout: 5) != .completed {
            // b37 (`test29`, iPad: "No text field"): the Mac had no focused
            // field when Live opened. Give a document that is still taking
            // focus after the QA reset a little longer, then say what the
            // Mac has in front.
            if (badge.value as? String) == "No text field" {
                snap("\(tag)-no-field-yet")
                _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: synced, object: badge)], timeout: 10)
            }
        }
        if badge.label != "In sync with the Mac" {
            snap("\(tag)-not-synced")
            XCTFail("The badge never said SYNC (label: \(badge.label), value: \(badge.value ?? "")). \(macFrontNote())")
            return nil
        }
        checkMacFront(tag: tag)
        // Build 31 bug 2: the status is in the header's app chip, never
        // over the field.
        XCTAssertFalse(badge.frame.intersects(field.frame), "The sync status overlaps the field: \(badge.frame) vs \(field.frame)")
        XCTAssertLessThanOrEqual(badge.frame.maxY, field.frame.minY + 1, "The sync status isn't above the field (in the header)")
        field.tap()
        sleep(1)
        snap("\(tag)-synced")
        // Build 30 bug 1 (P1): with Live's field focused the whole panel is
        // above the keyboard (iPad portrait put all but its header under
        // it), and the tap opened no edit menu.
        checkPanelAboveKeyboard(element("ph.type.panel"), tag: "\(tag)-focused")
        checkNoEditMenu(tag: "\(tag)-focused")
        XCTAssertTrue(hasKeyboardFocus(field), "Live's field didn't take the keyboard (\(tag))")
        return (field, badge)
    }

    private func fieldText(_ field: XCUIElement) -> String {
        (field.value as? String) ?? ""
    }

    /// The app the live sync walks expect in front on the Mac.
    private var expectedMacApp: String {
        ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC_APP"] ?? "TextEdit"
    }

    /// What the Type panel's target chip says is in front on the Mac
    /// ("Typing into TextEdit"), or `nil` without the chip.
    private func macFrontCaption() -> String? {
        let target = element("ph.type.target")
        guard target.exists else { return nil }
        return target.label
    }

    /// A line for a failure: what the Mac has in front, from the chip.
    private func macFrontNote() -> String {
        guard let caption = macFrontCaption() else { return "The target chip is missing." }
        return caption.contains(expectedMacApp)
            ? "\(expectedMacApp) is in front on the Mac (\(caption)); does its document have the keyboard focus?"
            : "\(expectedMacApp) isn't in front on the Mac: the target chip says “\(caption)”. Setup, not a sync bug."
    }

    /// b37: the walks type into the Mac's front app; say so plainly when it
    /// isn't the expected one, rather than failing on what the field shows.
    private func checkMacFront(tag: String) {
        guard let caption = macFrontCaption() else { return }
        if !caption.contains(expectedMacApp) {
            snap("\(tag)-mac-front")
            XCTFail("\(macFrontNote()) (\(tag))")
        }
    }

    /// Typing on the Mac shows in the iPad's Live field.
    func test28_LiveSyncTypeOnMac() {
        guard let (field, badge) = openSyncedLiveField("type-on-mac") else { return }
        let marker = ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC_MARKER"] ?? "typed on the Mac"
        let before = fieldText(field)
        // b37: tell the QA script it may type now (it waits for this file).
        if let ready = ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC_READY"] {
            try? marker.write(toFile: ready, atomically: true, encoding: .utf8)
        }
        let shows = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", marker), object: field)
        let result = XCTWaiter.wait(for: [shows], timeout: 30)
        snap("type-on-mac-after")
        // b37: say which side it was. The field's text didn't change at all
        // (nothing reached the iPad, or the Mac never got the keys), or it
        // changed without the marker (typed elsewhere, or mistyped).
        let after = fieldText(field)
        let what = after == before ? "the field didn't change at all" : "the field changed, but not to the marker"
        XCTAssertEqual(result, .completed, "The field never showed the Mac's “\(marker)”: \(what) (it shows “\(after)”; status \(badge.label), \(badge.value as? String ?? "")). \(macFrontNote())")
        XCTAssertEqual(badge.label, "In sync with the Mac")
        checkMacFront(tag: "type-on-mac-after")
        tapIfExists("ph.type.close")
    }

    /// Accept ⇥ stays in Live; what Tab puts in the Mac's field shows in
    /// the iPad's from the Mac's next value change (TextEdit has no
    /// suggestion, so Tab inserts a tab).
    func test29_LiveSyncTabAccept() {
        guard let (field, badge) = openSyncedLiveField("tab-accept") else { return }
        app.typeText("accept")
        // b34 bug E: Accept only once the typed text is answered (SYNC,
        // not Sending), so the walk times the Tab, not the edit before it.
        let inSync = NSPredicate(format: "label == %@", "In sync with the Mac")
        // Build 37 (iPhone): BLIND here, never back to SYNC. Build 38: the
        // Live watch keeps through a moment's gap and goes out in order
        // (`LiveTextWatchGate`). The wait is longer, and a failure says
        // why the field is blind and what the Mac has in front.
        let settled = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: badge)], timeout: 10)
        if settled != .completed { snap("tab-accept-not-synced") }
        XCTAssertEqual(settled, .completed,
                       "The typed text never settled to SYNC (\(badge.label); \(badge.value as? String ?? "no reason"); field “\(fieldText(field))”). \(macFrontNote())")
        sleep(1)
        let before = fieldText(field)
        XCTAssertTrue(before.contains("accept"), "The field doesn't show the typed “accept” (“\(before)”)")
        XCTAssertTrue(tapIfExists("ph.type.accept"), "Live has no Accept (Tab)")
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before), object: field)
        // The Mac waits for its keys to land and reads the field; the
        // field shows its next state. 8 s separates "late" from "never".
        let result = XCTWaiter.wait(for: [changed], timeout: 8)
        snap("tab-accept-after")
        XCTAssertEqual(result, .completed, "The accepted text never showed in the field (still “\(before)”; status \(badge.label), \(badge.value as? String ?? ""))")
        if result == .completed {
            XCTAssertTrue(fieldText(field).contains("accept\t"), "The Tab isn't after “accept” in the field (“\(fieldText(field))”)")
        }
        tapIfExists("ph.type.close")
    }

    /// Editing on the iPad lands on the Mac (build 29 bug 9): a tap at the
    /// field's start, "pixel hand" typed there; another tap at the start
    /// and "X". The Mac's document must then be exactly
    /// "X" + "pixel hand" + what it held before. The field shows the whole
    /// document (the scratch document is far under the 1 000-unit window),
    /// so the walk reads the Mac's text back by closing and reopening Live
    /// (a fresh `textState`), and writes the expected text to
    /// `PH_QA_LIVE_SYNC_OUT` for the QA script to compare with TextEdit's.
    ///
    /// Build 39 (bug B on the iPad, fourth attempt): runs in portrait, then
    /// landscape (`PH_QA_LIVE_SYNC_ORIENTATIONS` = `portrait`, `landscape`
    /// or both, the default), and each pass asserts the exact result.
    /// `PH_QA_LIVE_SYNC_OUT` holds the last pass's expected document.
    func test30_LiveSyncEditFromIPad() {
        forEachLiveSyncOrientation { tag in liveSyncEditFromIPad(tag: tag) }
    }

    /// Build 39: the live sync caret walks run in each orientation the QA
    /// script asks for (`PH_QA_LIVE_SYNC_ORIENTATIONS`: `portrait`,
    /// `landscape`, or both, the default), portrait first, and end in
    /// portrait.
    private func forEachLiveSyncOrientation(_ pass: (String) -> Void) {
        let asked = (ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC_ORIENTATIONS"] ?? "portrait,landscape").lowercased()
        var orientations: [(UIDeviceOrientation, String)] = []
        if asked.contains("portrait") { orientations.append((.portrait, "portrait")) }
        if asked.contains("landscape") { orientations.append((.landscapeLeft, "landscape")) }
        if orientations.isEmpty { orientations = [(.portrait, "portrait")] }
        defer { XCUIDevice.shared.orientation = .portrait }
        for (orientation, tag) in orientations {
            XCUIDevice.shared.orientation = orientation
            sleep(1)
            XCTContext.runActivity(named: "Live sync caret walk, \(tag)") { _ in pass(tag) }
        }
    }

    private func liveSyncEditFromIPad(tag: String) {
        guard let (field, badge) = openSyncedLiveField("edit-from-ipad-\(tag)") else { return }
        let start = fieldText(field)
        guard start.utf16.count < 900 else {
            XCTFail("The scratch document is too long to read back whole (\(start.utf16.count) units); start from a short one")
            return
        }
        let expected = "X" + "pixel hand" + start
        if let out = ProcessInfo.processInfo.environment["PH_QA_LIVE_SYNC_OUT"] {
            try? expected.write(toFile: out, atomically: true, encoding: .utf8)
        }
        let inSync = NSPredicate(format: "label == %@", "In sync with the Mac")
        // The caret is free: tap at the very start (the opening tap put it
        // mid-text on the iPhone) and type there.
        snap("edit-open-\(tag)")
        tapFieldStart(field)
        sleep(1)
        checkNoEditMenu(tag: "edit-start-tap-\(tag)")
        checkPanelAboveKeyboard(element("ph.type.panel"), tag: "edit-start-tap-\(tag)")
        app.typeText("pixel hand")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: badge)], timeout: 5), .completed,
                       "The badge didn't settle back to SYNC (\(badge.label)) (\(tag))")
        sleep(1)
        snap("edit-typed-\(tag)")
        XCTAssertEqual(fieldText(field), "pixel hand" + start,
                       "“pixel hand” didn't land at the tapped start (\(tag); \(landingNote(fieldText(field), typed: "pixel hand", into: start))). The iPad log's “Live caret:” lines say where the tap went.")
        // Again at the start, now that the Mac's caret is after the text.
        tapFieldStart(field)
        sleep(1)
        checkNoEditMenu(tag: "edit-second-tap-\(tag)")
        app.typeText("X")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: badge)], timeout: 5), .completed,
                       "The badge didn't settle back to SYNC (\(badge.label)) (\(tag))")
        sleep(2)
        snap("edit-caret-moved-\(tag)")
        XCTAssertEqual(fieldText(field), expected,
                       "The field after the edits (\(tag); \(landingNote(fieldText(field), typed: "X", into: "pixel hand" + start)))")
        XCTAssertFalse(element("ph.type.syncNote").exists, "The Mac couldn't place its caret (\(tag))")
        // Read the Mac's text back: Live closed and opened again shows the
        // Mac's document fresh, not this field's echo.
        tapIfExists("ph.type.close")
        sleep(1)
        guard openTypePanel() else { return }
        let reopened = element("ph.type.field")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: element("ph.type.sync"))], timeout: 5), .completed)
        snap("edit-read-back-\(tag)")
        XCTAssertEqual(fieldText(reopened), expected, "The Mac's document isn't exactly what was typed where it was typed (\(tag))")
        tapIfExists("ph.type.close")
    }

    /// Where `typed` went in `result`, as an offset into `base` (the text
    /// before), for a failure line: "at 0", "at the end (58)", "at 23 of
    /// 58", or that it isn't in one piece.
    private func landingNote(_ result: String, typed: String, into base: String) -> String {
        let units = Array(result.utf16), typedUnits = Array(typed.utf16), baseCount = base.utf16.count
        guard units.count == baseCount + typedUnits.count else {
            return "the field has \(units.count) units, expected \(baseCount + typedUnits.count)"
        }
        for at in 0...baseCount where Array(units[at..<(at + typedUnits.count)]) == typedUnits {
            let rest = Array(units[..<at]) + Array(units[(at + typedUnits.count)...])
            guard rest == Array(base.utf16) else { continue }
            if at == 0 { return "it landed at 0" }
            return at == baseCount ? "it landed at the end (\(at))" : "it landed at \(at) of \(baseCount)"
        }
        return "it isn't in one piece at one place"
    }

    /// b37 bug B (still open in build 36): Live opens on a document that
    /// wraps past the field's three lines, with the Mac's caret far down
    /// it. The field shows it from the top, so a tap at its visible start
    /// is the document's start: "X" lands first. (Build 36 opened scrolled
    /// to the Mac's caret, and the tap hit the second line.) Leaves the
    /// typed text in the scratch document; reset it afterwards.
    ///
    /// Build 39: portrait, then landscape (`forEachLiveSyncOrientation`).
    func test66_LiveSyncWrappedFirstLineTap() {
        forEachLiveSyncOrientation { tag in liveSyncWrappedFirstLineTap(tag: tag) }
    }

    private func liveSyncWrappedFirstLineTap(tag: String) {
        guard let (field, badge) = openSyncedLiveField("wrapped-first-line-\(tag)") else { return }
        let inSync = NSPredicate(format: "label == %@", "In sync with the Mac")
        // Make the document wrap well past three lines, with the Mac's
        // caret after the new text.
        app.typeText(" Pixel Hand wraps this line on purpose, so the Live field has more lines than it shows at once.")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: badge)], timeout: 8), .completed,
                       "The typed text never settled to SYNC (\(badge.label)) (\(tag))")
        sleep(1)
        // Close and open Live again: the field opens on the Mac's document
        // with the Mac's caret far down it.
        tapIfExists("ph.type.close")
        sleep(1)
        guard openTypePanel() else { return }
        let reopened = element("ph.type.field")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: element("ph.type.sync"))], timeout: 5), .completed)
        sleep(1)
        let start = fieldText(reopened)
        snap("wrapped-first-line-open-\(tag)")
        tapFieldStart(reopened)
        sleep(1)
        checkNoEditMenu(tag: "wrapped-first-line-tap-\(tag)")
        app.typeText("X")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: inSync, object: element("ph.type.sync"))], timeout: 5), .completed,
                       "The badge didn't settle back to SYNC (\(tag))")
        sleep(1)
        snap("wrapped-first-line-typed-\(tag)")
        XCTAssertEqual(fieldText(reopened), "X" + start,
                       "The tap at the field's visible start wasn't the document's start (\(tag); \(landingNote(fieldText(reopened), typed: "X", into: start))). The iPad log's “Live caret:” lines say where the tap went.")
        tapIfExists("ph.type.close")
    }

    // MARK: - Secure entry (build 31 bug 1, P1)

    /// When the Mac's target is secure, the Type panel's field is in
    /// secure entry: it says "Secure entry, N characters" (never the
    /// text), shows no typed character anywhere in the app, and goes back
    /// to an ordinary field afterwards. It types into the Mac's focused
    /// secure field, so it runs only with `PH_QA_SECURE_FIELD=1`, and
    /// expects the QA script to have a password field focused on the Mac
    /// (e.g. Safari on a page with `<input type=password>` and the field
    /// clicked, or System Settings › Users & Groups' password sheet). The
    /// walk deletes what it typed before it leaves. The suggestion bar is
    /// outside the app's tree: check it by eye on the screenshots.
    func test31_SecureEntryWhenTargetSecure() {
        guard ProcessInfo.processInfo.environment["PH_QA_SECURE_FIELD"] == "1" else {
            snap("skipped-secure-field")
            XCTContext.runActivity(named: "SKIPPED: set PH_QA_SECURE_FIELD=1 with a password field focused on the Mac") { _ in }
            return
        }
        launch()
        guard connect() else { return }
        sleep(1)
        guard openTypePanel() else { return }
        let field = element("ph.type.field")
        guard field.waitForExistence(timeout: 3) else {
            snap("missing-ph.type.field")
            return
        }
        let live = element("ph.type.mode.live")
        if live.waitForExistence(timeout: 2), !live.isSelected {
            XCTAssertTrue(tapIfExists("ph.type.mode.live"), "Couldn't switch the Type panel to Live")
            sleep(1)
        }
        // The Mac reports the field secure within a moment of opening Live.
        let secure = NSPredicate(format: "value BEGINSWITH %@", "Secure entry")
        let isSecure = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: secure, object: field)], timeout: 5)
        snap("secure-open")
        guard isSecure == .completed else {
            XCTFail("The field isn't in secure entry (value “\(fieldText(field))”). Is a password field focused on the Mac?")
            return
        }
        field.tap()
        sleep(1)
        let secret = "PhQa-s3cret"
        app.typeText(secret)
        sleep(1)
        snap("secure-typed")
        XCTAssertEqual(fieldText(field), "Secure entry, \(secret.count) characters", "The field must count, never show, what was typed")
        XCTAssertFalse(fieldText(field).contains(secret), "The typed text shows in the field")
        let leaked = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", secret, secret))
        XCTAssertEqual(leaked.count, 0, "The typed text shows somewhere in the app")
        // No undo: a shake would otherwise offer "Undo Typing".
        XCTAssertFalse(app.buttons["Undo"].exists)
        // Delete it again on the Mac (one Backspace a character).
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: secret.count))
        sleep(1)
        XCTAssertEqual(fieldText(field), "Secure entry, 0 characters", "Backspace didn't clear the dots")
        snap("secure-cleared")
        tapIfExists("ph.type.close")
    }

    /// Build 31, bug 6: turning the iPad with Send / Inbox open closed it.
    /// It stays open across portrait → landscape → portrait, re-laid out,
    /// with its typed text and tab kept.
    func test32_SendSheetSurvivesRotation() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        guard openSendSheet() else { return }
        let typed = "rotate me"
        let field = element("ph.send.field")
        if field.waitForExistence(timeout: 3) {
            field.tap()
            app.typeText(typed)
        }
        snap("send-rotate-portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("send-rotate-landscape")
        XCTAssertTrue(element("ph.send.sheet").waitForExistence(timeout: 2), "The Send sheet closed on the turn to landscape")
        XCTAssertTrue((element("ph.send.field").value as? String ?? "").contains(typed), "The typed text was lost on the turn")
        // Inbox, then turn back: still open, still on Inbox.
        tapIfExists("ph.send.tab.inbox")
        sleep(1)
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        snap("send-rotate-back")
        XCTAssertTrue(element("ph.send.sheet").exists, "The sheet closed on the turn back to portrait")
        XCTAssertTrue(element("ph.send.tab.inbox").isSelected, "The tab went back to Send on the turn")
        if UIDevice.current.userInterfaceIdiom == .pad {
            // Still the card centred on the window (OT-15).
            let card = element("ph.send.sheet").frame
            // Build 32 walks: `app.windows.firstMatch` read (0, 0, 0, 0)
            // here, as it did in `test23`; measure the app's real window.
            let window = windowFrame()
            XCTAssertGreaterThan(window.width, 0, "No window to measure the card against")
            XCTAssertLessThanOrEqual(abs(card.midX - window.midX), 2, "The card isn't centred after the turn: \(card) in \(window)")
        }
        tapIfExists("ph.send.done")
        sleep(1)
        XCTAssertFalse(element("ph.send.sheet").exists, "Done didn't close the sheet")
    }

    /// The dock's app search (build 31, owner suggestion): the search
    /// button at the end of the dock opens it; typing narrows the list; it
    /// survives a turn; tapping an app opens it on the Mac and closes it.
    func test33_DockAppSearch() {
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard tapIfExists("ph.dock.search") else { continue }
            let sheet = element("ph.appSearch")
            XCTAssertTrue(sheet.waitForExistence(timeout: 3), "App search didn't open (\(tag))")
            let field = element("ph.appSearch.field")
            XCTAssertTrue(field.waitForExistence(timeout: 3), "No search field (\(tag))")
            snap("app-search-\(tag)")
            // The Mac's apps arrive with the session; give them a moment.
            XCTAssertTrue(element("ph.appSearch.app").waitForExistence(timeout: 10), "No apps listed (\(tag))")
            field.tap()
            app.typeText("find")
            sleep(1)
            snap("app-search-find-\(tag)")
            let first = element("ph.appSearch.app")
            XCTAssertTrue(first.exists, "Nothing found for “find” (\(tag))")
            XCTAssertTrue(first.label.localizedCaseInsensitiveContains("Finder"), "Finder isn't the first result (\(first.label))")
            // A turn keeps the sheet and the query.
            XCUIDevice.shared.orientation = orientation == .portrait ? .landscapeLeft : .portrait
            sleep(2)
            XCTAssertTrue(sheet.exists, "App search closed on the turn (\(tag))")
            XCTAssertEqual(field.value as? String, "find", "The query was lost on the turn (\(tag))")
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            element("ph.appSearch.app").tap()
            sleep(1)
            XCTAssertFalse(sheet.exists, "Opening an app didn't close the search (\(tag))")
        }
    }

    /// polish33: the `session` id left the toolbar and the Mac panel for
    /// Settings › Diagnostics (`ph.settings.diagnostics.session`).
    func test35_SessionIDInDiagnostics() {
        launch()
        guard openSettings() else { return }
        let diagnostics = element("ph.settings.diagnostics")
        // Build 34: the Section's own `ph.settings.diagnostics` reaches its
        // rows, so the row can carry that ID instead of
        // `ph.settings.diagnostics.session`. Match what it shows: the ID,
        // a label starting "Session", or the 8-character hex id itself.
        let session = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label BEGINSWITH %@ OR label MATCHES %@",
            "ph.settings.diagnostics.session", "Session", "[0-9a-f]{8}"
        )).firstMatch
        scrollSettings(to: session)
        snap("polish33-diagnostics-session")
        XCTAssertTrue(diagnostics.exists, "No Diagnostics section")
        XCTAssertTrue(session.exists, "Settings › Diagnostics doesn't show the session id")
        if session.exists {
            XCTContext.runActivity(named: "Session row: id \(session.identifier), label \(session.label), value \(session.value as? String ?? "")") { _ in }
        }
        dismissSheet()
    }

    /// polish33: surfaces cross-fade in 0.16 s (no dissolve), and deck keys
    /// read "…, on <Mac>" only once 2+ Macs are paired. Mid-fade snapshots
    /// are for the eye; the walk asserts each surface lands.
    func test36_SurfaceFadeAndKeyMacName() {
        launch()
        guard connect() else { return }
        for (id, name) in [("ph.tab.deck", "deck"), ("ph.tab.screen", "screen"), ("ph.tab.pointer", "pointer")] {
            guard tapIfExists(id) else { continue }
            snap("polish33-fade-\(name)-mid")
            sleep(1)
            snap("polish33-fade-\(name)-done")
        }
        guard tapIfExists("ph.tab.deck") else { return }
        showDeckPages()
        sleep(1)
        let key = element("ph.deck.key")
        guard key.waitForExistence(timeout: 3) else { return }
        let value = key.value as? String ?? ""
        // The sidebar lists nearby unpaired Macs too, so only one listed
        // Mac proves a single pairing; with more, record the value.
        let listedMacs = app.descendants(matching: .any).matching(identifier: "ph.sidebar.mac").count
        if listedMacs == 1 {
            XCTAssertFalse(value.contains(", on ") || value.hasPrefix("on "), "One Mac, but the key names it (\(value))")
        } else {
            XCTContext.runActivity(named: "Deck key value with \(listedMacs) Macs listed: \(value)") { _ in }
        }
    }

    /// Opens Send / Inbox from the header, or from More when it's folded.
    private func openSendSheet() -> Bool {
        if element("ph.transfer.send").waitForExistence(timeout: 2), element("ph.transfer.send").isHittable {
            element("ph.transfer.send").tap()
        } else {
            guard tapIfExists("ph.header.more") else { return false }
            let item = app.buttons["Send and Inbox"].firstMatch
            guard item.waitForExistence(timeout: 2) else { return false }
            item.tap()
        }
        guard element("ph.send.sheet").waitForExistence(timeout: 3) else {
            snap("send-didnt-open")
            XCTFail("The Send sheet didn't open")
            return false
        }
        return true
    }

    /// The owner's build 31 Type panel findings (`LANE-owner31-typepanel.md`):
    /// the status chip clear of the field (bug 2), Send in Compose with or
    /// without a hardware keyboard (bug 4), once vs locked modifiers
    /// (bug 7), the Compose tab whole in a narrow panel (bug 10) and the
    /// loupe below a panel parked at the top, clear of the header (bug 9).
    func test34_TypePanelOwnerBuild31() {
        launch()
        guard connect() else { return }
        guard openTypePanel() else { return }
        let panel = element("ph.type.panel")
        XCTAssertTrue(panel.waitForExistence(timeout: 3), "No Type panel")
        let field = element("ph.type.field")
        // Bug 2: in Live the status (when there is one) sits in the header.
        if tapIfExists("ph.type.mode.live", timeout: 1) { sleep(1) }
        let status = element("ph.type.sync")
        if status.waitForExistence(timeout: 3), field.exists {
            XCTAssertFalse(status.frame.intersects(field.frame), "The status overlaps the field")
            XCTAssertTrue(element("ph.type.target").exists, "The status has no app chip beside it")
            status.tap()
            sleep(1)
            snap("owner31-status-explained")
            XCTAssertTrue(element("ph.type.sync.explain").waitForExistence(timeout: 2), "Tapping the status didn't explain it")
            app.tap() // dismiss the popover
            sleep(1)
        }
        // Bug 7: once, locked, off.
        let command = element("ph.type.modifier.command")
        if command.waitForExistence(timeout: 2) {
            command.tap()
            XCTAssertEqual(command.value as? String, "Held for the next key")
            snap("owner31-modifier-once")
            command.tap()
            XCTAssertEqual(command.value as? String, "Locked")
            snap("owner31-modifier-locked")
            command.tap()
            XCTAssertEqual(command.value as? String, "Off")
        }
        // Bug 4: Compose always has Send (the simulator types from the
        // Mac's keyboard, a hardware keyboard: the build 31 case).
        XCTAssertTrue(tapIfExists("ph.type.mode.compose"), "No Compose tab")
        sleep(1)
        XCTAssertTrue(element("ph.type.send").waitForExistence(timeout: 2), "Compose has no Send")
        XCTAssertTrue(element("ph.type.sendReturn").exists, "Compose has no +⏎")
        snap("owner31-compose-send")
        // Bug 10: narrowest panel, the tab reads whole and nothing overlaps.
        let handle = element("ph.type.resize.trailing")
        if handle.exists {
            handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -800, dy: 0)))
            sleep(1)
            let compose = element("ph.type.mode.compose"), send = element("ph.type.sendReturn")
            if compose.exists, send.exists, field.exists {
                XCTAssertGreaterThanOrEqual(compose.frame.width, 70, "The Compose tab looks cut: \(compose.frame)")
                XCTAssertLessThanOrEqual(field.frame.maxX, send.frame.minX + 1, "The field runs under +⏎")
            }
            snap("owner31-compose-narrow")
        }
        // Bug 9: panel parked at the top; the loupe goes below it, clear of
        // the header.
        let grip = element("ph.type.grip")
        if grip.exists {
            grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: -2000)))
            sleep(1)
            if tapIfExists("ph.type.target") {
                let loupe = element("ph.type.loupe")
                if loupe.waitForExistence(timeout: 3) {
                    sleep(1)
                    snap("owner31-loupe-top")
                    for id in ["ph.header.macPill", "ph.header.more", "ph.header.capture"] {
                        let part = element(id)
                        if part.exists {
                            XCTAssertFalse(loupe.frame.intersects(part.frame), "The loupe covers \(id): \(loupe.frame) vs \(part.frame)")
                        }
                    }
                    XCTAssertGreaterThanOrEqual(loupe.frame.minY, panel.frame.maxY - 1, "The loupe didn't flip below a panel at the top")
                    tapIfExists("ph.type.target")
                } else {
                    snap("owner31-loupe-paywall")
                }
            }
        }
        // Build 33 fixes: the mode is remembered, so leave Live for the
        // walks after this one (and say so if it couldn't).
        ensureLiveMode()
        XCTAssertNotEqual(typePanelModeName(), "Compose", "test34 left the Type panel in Compose")
        tapIfExists("ph.type.close")
    }

    /// Taps the field's first character (top-leading, inside the text
    /// inset), which puts the caret at 0.
    // MARK: - Smart shortcuts (08-Deck-Rethink §1–§5)

    /// The strip: at most 6 app chips, never a Mac key, then "More",
    /// which opens the Shortcuts sheet with search. Landscape (top) and
    /// portrait (bottom).
    func test37_StripEssentialsAndMore() {
        launch()
        guard connect() else { return }
        let macTitles = ["Lock Screen", "Log Out", "Force Quit", "Quit", "Hide"]
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let strip = element("ph.strip")
            guard strip.waitForExistence(timeout: 5) else {
                XCTFail("No strip (\(tag))")
                continue
            }
            snap("strip-\(tag)")
            let chips = strip.descendants(matching: .any).matching(identifier: "ph.strip.chip").allElementsBoundByIndex
            // Text-editing chips can follow the app's; the app's are at most 6.
            let appChips = chips.filter { !["Cut", "Copy", "Paste", "Undo", "Select All"].contains($0.label) }
            XCTAssertLessThanOrEqual(appChips.count, 6, "More than 6 app chips (\(tag))")
            for chip in appChips {
                XCTAssertFalse(macTitles.contains(chip.label), "A Mac or More key is on the strip: \(chip.label) (\(tag))")
            }
            // Build 36 (iPhone landscape, "No More chip"): this is the
            // walk's first look after connecting and turning. More needs the
            // front app's details from the Mac, which can come a moment
            // after its chips; wait for it, and tell "no front app" (the
            // strip's idle line, nothing to be More for) from a missing
            // chip.
            guard element("ph.chip.more").waitForExistence(timeout: 8),
                  let more = visibleMore() else {
                snap("no-more-\(tag)")
                if appChips.isEmpty {
                    XCTContext.runActivity(named: "SKIPPED More (\(tag)): no app chips, the strip reads \"\(strip.label)\"") { _ in }
                } else {
                    XCTFail("No More chip on screen (\(tag)): the strip reads \"\(strip.label)\" with \(appChips.count) app chips; More: \(moreFrames())")
                }
                continue
            }
            // Build 34: More is pinned after the scrolling row, so it is
            // hittable without scrolling the strip.
            XCTAssertTrue(more.isHittable, "More isn't hittable: \(more.frame) in the window \(windowFrame()) (\(tag))")
            // Build 39 (VG-003): and nothing is drawn above it.
            assertTopmost(more, tag: "ph.chip.more-\(tag)")
            guard more.isHittable else {
                snap("not-hittable-ph.chip.more-\(tag)")
                // Build 38: name what the hit test lands on instead.
                reportCover(of: more, tag: "ph.chip.more-\(tag)")
                continue
            }
            more.tap()
            let sheet = element("ph.apps.shortcuts")
            XCTAssertTrue(sheet.waitForExistence(timeout: 3), "More didn't open the Shortcuts sheet (\(tag))")
            guard sheet.exists else { continue }
            let search = sheet.searchFields.firstMatch.exists ? sheet.searchFields.firstMatch : app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 3), "The Shortcuts sheet has no search (\(tag))")
            snap("more-sheet-\(tag)")
            if search.exists {
                search.tap()
                search.typeText("zzzq")
                sleep(1)
                XCTAssertTrue(searchFiltered(), "Search didn't filter (\(tag)): the field reads \"\(search.value as? String ?? "")\"")
                snap("more-sheet-search-\(tag)")
            }
            dismissSheet()
            sleep(1)
        }
    }

    /// The Mac group: the header's ⋯ lists the Mac keys and opens the Mac
    /// page, the last page, which has Lock Screen.
    func test38_DeckMacGroup() {
        launch()
        guard connect() else { return }
        guard openDeckPages() else { return }
        sleep(1)
        var opened = false
        if tapIfExists("ph.deck.macMenu") {
            sleep(1)
            snap("mac-menu")
            XCTAssertTrue(app.buttons["Lock Screen"].firstMatch.exists, "The Mac menu has no Lock Screen")
            opened = tapIfExists("ph.deck.macPage")
            if !opened { dismissMenu() }
        }
        if !opened, tapIfExists("ph.deck.edit") {
            // Narrow headers keep the Mac group in the edit menu.
            if tapIfExists("ph.deck.pageMenu") {
                sleep(1)
                opened = tapIfExists("ph.deck.macPage")
                if !opened { dismissMenu() }
            }
            tapIfExists("ph.deck.done")
        }
        XCTAssertTrue(opened, "Couldn't open the Mac page from a header menu")
        sleep(1)
        snap("mac-page")
        let lock = app.descendants(matching: .any)
            .matching(identifier: "ph.deck.key")
            .matching(NSPredicate(format: "label CONTAINS %@", "Lock Screen"))
            .firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 3), "The Mac page has no Lock Screen key")
        let dots = app.descendants(matching: .any).matching(identifier: "ph.deck.pageDot").allElementsBoundByIndex
        if let last = dots.last {
            XCTAssertEqual(last.label, "Mac", "The Mac page isn't the last page")
        }
    }

    /// An app page shows its essentials and a "More" key for the rest,
    /// which opens the Shortcuts sheet. Portrait and landscape.
    func test39_DeckAppPageMore() {
        launch()
        guard connect() else { return }
        guard ensureScratchFrontmost() else { return }
        guard openDeckPages() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            snap("app-page-\(tag)")
            let more = element("ph.deck.more")
            guard more.waitForExistence(timeout: 3) else {
                // An app with 12 or fewer shortcuts has no More key.
                continue
            }
            if !more.isHittable { app.swipeUp() }
            more.tap()
            XCTAssertTrue(element("ph.apps.shortcuts").waitForExistence(timeout: 3), "More didn't open the Shortcuts sheet (\(tag))")
            snap("app-page-more-\(tag)")
            dismissSheet()
            sleep(1)
        }
    }

    // MARK: - Actions and the ⌘K palette (actions-palette)

    /// The ⌘K palette (`08-Deck-Rethink.md` §6): "✦ Ask" opens Ask with a
    /// results list under the field (build 38, VG-009: the field stays at
    /// the top and the results open below it). Typing filters deck keys, Actions,
    /// menu commands and Mac keys (`ph.palette`, rows `ph.palette.row`);
    /// a sentence with no strong match puts `ph.palette.ask` on top, and
    /// Return plans it. A tapped row runs and then shows under Recently run
    /// for an empty field. Portrait and landscape.
    func test43_PaletteSearchAndRun() {
        launch()
        guard connect() else { return }
        guard ensureScratchFrontmost() else { return }
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard openAsk() else { snap("palette-no-ask-\(tag)"); continue }
            let field = element("ph.ask.field")
            guard field.waitForExistence(timeout: 3) else { snap("palette-no-field-\(tag)"); continue }
            if !hasKeyboardFocus(field) { field.tap() }
            field.typeText("new tab")
            sleep(1)
            snap("palette-new-tab-\(tag)")
            XCTAssertTrue(element("ph.palette").waitForExistence(timeout: 3), "Typing shows the palette under the field (\(tag))")
            let row = element("ph.palette.row")
            if row.waitForExistence(timeout: 2) {
                // Build 38 (VG-009): the results open under the field.
                XCTAssertGreaterThan(row.frame.minY, field.frame.maxY - 1, "Results sit under the field (\(tag)): row \(row.frame), field \(field.frame)")
                row.tap()
                sleep(1)
                snap("palette-ran-\(tag)")
            }
            // A sentence: Ask is the top row, and Return plans it.
            if !hasKeyboardFocus(field) { field.tap() }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
            field.typeText("open safari and go to apple.com")
            sleep(1)
            snap("palette-sentence-\(tag)")
            let ask = element("ph.palette.ask")
            if ask.waitForExistence(timeout: 2), let first = app.descendants(matching: .any).matching(identifier: "ph.palette.row").allElementsBoundByIndex.first {
                XCTAssertLessThan(ask.frame.minY, first.frame.minY, "Ask leads when nothing matches strongly (\(tag))")
            }
            field.typeText("\n")
            sleep(2)
            snap("palette-planned-\(tag)")
            XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 5), "Return planned the sentence (\(tag))")
            _ = tapIfExists("ph.ask.newRequest")
            sleep(1)
            snap("palette-recent-\(tag)")
            closeAsk()
        }
    }

    /// Ready-made Actions on an app's Deck page (§6): `ph.actions.suggestions`
    /// lists them with their steps; `ph.actions.add` puts one on the page
    /// (it leaves the list). Recorded when the front app has no Actions in
    /// the library.
    func test44_ActionSuggestions() {
        launch()
        guard connect() else { return }
        guard openDeckPages() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let panel = element("ph.actions.suggestions")
            if !panel.waitForExistence(timeout: 3) { app.swipeUp(); sleep(1) }
            guard panel.exists else {
                snap("actions-none-\(tag)")
                continue
            }
            if !panel.isHittable { app.swipeUp(); sleep(1) }
            snap("actions-suggestions-\(tag)")
            let rows = app.descendants(matching: .any).matching(identifier: "ph.actions.suggestion").count
            XCTAssertGreaterThan(rows, 0, "The panel lists Actions (\(tag))")
            let add = element("ph.actions.add")
            if add.exists, add.isHittable {
                let label = add.label
                add.tap()
                sleep(1)
                snap("actions-added-\(tag)")
                XCTAssertFalse(app.buttons[label].exists && app.buttons[label].isHittable, "An added Action leaves the list (\(tag))")
            }
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// "Ask me" (§6): a plan with a question shows `ph.askme.sheet` before
    /// anything runs. Cancel stops it; answering and Run types the answer.
    func test45_AskMeSheet() {
        launch()
        guard connect() else { return }
        guard ensureScratchFrontmost() else { return }
        guard openAsk() else { return }
        let field = element("ph.ask.field")
        guard field.waitForExistence(timeout: 3) else { return }
        if !hasKeyboardFocus(field) { field.tap() }
        field.typeText("ask me which word, type it")
        _ = tapIfExists("ph.ask.submit")
        sleep(2)
        snap("askme-plan")
        guard requireTap("ph.ask.run", "Run") else { return }
        let sheet = element("ph.askme.sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 3), "The question shows before the plan runs")
        snap("askme-sheet")
        _ = tapIfExists("ph.askme.cancel")
        sleep(1)
        XCTAssertFalse(element("ph.askme.field").exists, "Cancel closes the question")
        guard requireTap("ph.ask.run", "Run again") else { return }
        let answer = element("ph.askme.field")
        if answer.waitForExistence(timeout: 3) {
            answer.typeText("hello")
            _ = tapIfExists("ph.askme.run")
            sleep(2)
            snap("askme-ran")
        }
        closeAsk()
    }

    /// Ask creates Actions (§6): "make a key that …" plans a draft whose
    /// buttons read Run · Save as key · Edit · New request (build 38,
    /// VG-005: one fixed order in every state; Save as key is the filled
    /// one for a draft). Saved, the key's inspector shows the Action editor's
    /// steps (`ph.action.step`) and Add step (`ph.action.addStep`).
    func test46_AskDraftsActionAndEditor() {
        launch()
        guard connect() else { return }
        guard openAsk() else { return }
        let field = element("ph.ask.field")
        guard field.waitForExistence(timeout: 3) else { return }
        if !hasKeyboardFocus(field) { field.tap() }
        field.typeText("make a key that opens Safari and makes a new tab")
        _ = tapIfExists("ph.ask.submit")
        sleep(2)
        snap("draft-plan")
        let save = element("ph.ask.saveAsKey")
        XCTAssertTrue(save.waitForExistence(timeout: 5), "A draft offers Save as key")
        // Build 38 (VG-005): Run · Save as key · Edit · New request, in
        // reading order (the row may wrap: top to bottom, then left to right).
        if save.exists {
            let order = ["ph.ask.run", "ph.ask.saveAsKey", "ph.ask.edit", "ph.ask.newRequest"]
            let shown = order.compactMap { id -> (String, CGRect)? in
                let el = app.descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex.first { isOnScreen($0) }
                return el.map { (id, $0.frame) }
            }
            XCTAssertTrue(shown.contains { $0.0 == "ph.ask.run" }, "A draft offers Run")
            for (earlier, later) in zip(shown, shown.dropFirst()) {
                let readsFirst = earlier.1.maxY <= later.1.minY + 1
                    || (abs(earlier.1.midY - later.1.midY) < earlier.1.height / 2 && earlier.1.minX < later.1.minX)
                XCTAssertTrue(readsFirst, "A draft's buttons read Run · Save as key · Edit · New request: \(earlier.0) \(earlier.1) should come before \(later.0) \(later.1)")
            }
        }
        guard save.exists else { closeAsk(); return }
        save.tap()
        sleep(1)
        _ = tapIfExists("ph.ask.save")
        sleep(1)
        snap("draft-saved")
        closeAsk()
        // Build 34: Pages on both devices (iPad: the column's Now · Pages ·
        // Ask), then Home, where a saved Action that opens an app lands.
        guard openDeckPages() else { return }
        sleep(1)
        guard tapIfExists("ph.deck.edit") else { return }
        sleep(1)
        // Only deck keys: the label can match other buttons (a recent row,
        // the Now page), which don't open the inspector.
        let keys = app.descendants(matching: .any).matching(identifier: "ph.deck.key")
        let match = NSPredicate(format: "label CONTAINS[c] %@", "Opens Safari")
        var key = keys.matching(match).firstMatch
        if !key.waitForExistence(timeout: 3) {
            // Not on the page that opened: try Home from the page menu.
            if tapIfExists("ph.deck.pageMenu") {
                sleep(1)
                let home = app.buttons["Home"].firstMatch
                if home.exists, home.isHittable { home.tap() } else { dismissMenu() }
                sleep(1)
            }
            key = keys.matching(match).firstMatch
        }
        if key.waitForExistence(timeout: 3) {
            if !key.isHittable { app.swipeUp(); sleep(1) }
            key.tap()
            sleep(1)
            snap("action-editor")
            XCTAssertTrue(element("ph.deck.keyInspector").waitForExistence(timeout: 3), "The key's inspector didn't open")
            // An Action key opens on its steps (build 33 bug C): no scroll.
            let step = element("ph.action.step")
            XCTAssertTrue(step.waitForExistence(timeout: 3), "The inspector lists the Action's steps")
            if step.exists {
                XCTAssertTrue(step.isHittable, "The first step isn't in view when the inspector opens: \(step.frame) in \(windowFrame())")
            }
            // Build 36 (iPad "Add step is there"): Add step follows the
            // steps, and the inspector is a Form, which builds no row below
            // the fold. The app's promise (build 34 C) is the steps first,
            // in view on open; the page-sized sheet (iPadOS 18) usually
            // shows Add step too. The walk records whether it was in view,
            // then scrolls the Form to it: it must be there.
            let addStep = element("ph.action.addStep")
            let addInView = addStep.exists && addStep.isHittable
            XCTContext.runActivity(named: "Add step in view on open: \(addInView ? "yes" : "no")") { _ in }
            let form = element("ph.deck.keyInspector")
            for _ in 0..<5 where !(addStep.exists && addStep.isHittable) && form.exists {
                form.swipeUp()
                sleep(1)
            }
            snap("action-editor-add-step")
            XCTAssertTrue(addStep.exists && addStep.isHittable, "Add step is there, after the steps")
            dismissSheet()
        } else {
            snap("action-editor-key-not-found")
        }
        _ = tapIfExists("ph.deck.done")
    }

    // MARK: - Now page (deck-now, 08-Deck-Rethink §7)

    /// The Deck opens on Now since deck-now: show Pages (the Deck as it
    /// was) for the walks that check its header, pages and keys.
    private func showDeckPages() {
        let pages = element("ph.deck.tab.pages")
        if pages.waitForExistence(timeout: 2), pages.isHittable {
            pages.tap()
            sleep(1)
        }
    }

    /// Build 34: the Deck's Pages on every device, through one helper.
    /// iPhone: the Deck tab (`ph.tab.deck`), then Pages. iPad: no Deck tab;
    /// Pages is a tab of the column (Now · Pages · Ask, landscape) or of
    /// the deck beside the pad (portrait), `ph.deck.tab.pages`. A collapsed
    /// column is opened first. Fails the walk when neither is there.
    @discardableResult
    private func openDeckPages() -> Bool {
        let pages = element("ph.deck.tab.pages")
        if !pages.waitForExistence(timeout: 2), element("ph.tab.deck").exists {
            guard requireTap("ph.tab.deck", "the Deck tab") else { return false }
            sleep(1)
        }
        if !pages.waitForExistence(timeout: 2) {
            // A collapsed column (iPad) or Ask showing in it.
            for id in ["ph.edge.right", "ph.column.expand", "ph.column.deck"] where element(id).exists {
                _ = tapIfExists(id, timeout: 1)
                sleep(1)
                if pages.waitForExistence(timeout: 2) { break }
            }
        }
        guard requireTap("ph.deck.tab.pages", "the Deck's Pages tab") else { return false }
        sleep(1)
        return true
    }

    /// Whether the walk runs on an iPad (the column, handles and sidebar).
    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    /// Build 34: scrolls the Settings list (`ph.settings`) until `target`
    /// is hittable. `app.collectionViews.firstMatch` can be a list behind
    /// the sheet (the deck), which left Settings where it was.
    private func scrollSettings(to target: XCUIElement, down: Bool = true, attempts: Int = 16) {
        let byID = app.collectionViews["ph.settings"]
        let list = byID.exists ? byID : app.collectionViews.element(boundBy: max(0, app.collectionViews.count - 1))
        for _ in 0..<attempts where !isLaidOutAndHittable(target) {
            if down { list.swipeUp() } else { list.swipeDown() }
        }
    }

    /// Build 38 (`test49`, iPad, twice: "Activation point invalid"): a
    /// lazy list's row that isn't laid out yet exists with a frame XCTest
    /// can't place, and `isHittable` throws for it. Ask only once the row
    /// exists and its centre is on screen.
    private func isLaidOutAndHittable(_ el: XCUIElement) -> Bool {
        guard el.exists else { return false }
        let window = windowFrame()
        guard isOnScreen(el, in: window), window.contains(CGPoint(x: el.frame.midX, y: el.frame.midY)) else { return false }
        return el.isHittable
    }

    /// Now is the default tab of the Deck surface (portrait) and the
    /// column (landscape), whose tabs read Now · Pages · Ask. Pages shows
    /// the Deck as it was.
    func test47_NowPageDefault() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        if element("ph.tab.deck").exists {
            guard requireTap("ph.tab.deck", "the Deck tab") else { return }
            sleep(1)
        }
        let now = element("ph.deck.tab.now")
        XCTAssertTrue(now.waitForExistence(timeout: 3), "No Now tab")
        XCTAssertTrue(now.isSelected, "The Deck doesn't open on Now")
        XCTAssertTrue(element("ph.deck.now").waitForExistence(timeout: 3), "The Now page isn't showing")
        XCTAssertTrue(element("ph.now.habitRow").exists, "Now has no habits row")
        snap("now-portrait")
        guard requireTap("ph.deck.tab.pages", "the Pages tab") else { return }
        sleep(1)
        XCTAssertFalse(element("ph.deck.now").exists, "Pages still shows Now")
        snap("pages-portrait")
        tapIfExists("ph.deck.tab.now")
        sleep(1)

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        if element("ph.column.ask").waitForExistence(timeout: 3) {
            // The column: Now · Pages · Ask, Ask keeping its ID.
            XCTAssertTrue(element("ph.deck.tab.now").exists, "The column has no Now tab")
            XCTAssertTrue(element("ph.deck.tab.pages").exists, "The column has no Pages tab")
            snap("now-landscape")
            tapIfExists("ph.column.ask")
            sleep(1)
            snap("column-ask")
            tapIfExists("ph.deck.tab.now")
            sleep(1)
            XCTAssertTrue(element("ph.deck.now").waitForExistence(timeout: 3), "Now doesn't come back from Ask")
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Long-press › Pin keeps a key in its slot on Now; Unpin lets it go.
    func test48_NowPinKeepsSlot() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        if element("ph.tab.deck").exists { tapIfExists("ph.tab.deck") }
        tapIfExists("ph.deck.tab.now")
        sleep(1)
        let row = element("ph.now.habitRow")
        guard row.waitForExistence(timeout: 3) else {
            XCTFail("Now has no habits row")
            return
        }
        let key = row.descendants(matching: .any).matching(identifier: "ph.deck.key").firstMatch
        guard key.waitForExistence(timeout: 3) else {
            snap("now-no-keys")
            return
        }
        let label = key.label
        key.press(forDuration: 1.0)
        let pin = app.buttons["Pin"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 3), "Long-press has no Pin")
        pin.tap()
        sleep(1)
        snap("now-pinned")
        // Away and back: the pinned key is still first.
        tapIfExists("ph.deck.tab.pages")
        sleep(1)
        tapIfExists("ph.deck.tab.now")
        sleep(1)
        let again = element("ph.now.habitRow").descendants(matching: .any).matching(identifier: "ph.deck.key").firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 3))
        XCTAssertEqual(again.label, label, "The pinned key moved")
        again.press(forDuration: 1.0)
        let unpin = app.buttons["Unpin"].firstMatch
        XCTAssertTrue(unpin.waitForExistence(timeout: 3), "A pinned key has no Unpin")
        unpin.tap()
        sleep(1)
        snap("now-unpinned")
    }

    /// Settings › Deck: "Learn from what I use" and "Clear what Pixel Hand
    /// learned" (with its confirmation).
    func test49_SettingsDeckLearning() {
        launch()
        guard openSettings() else { return }
        // Build 34: scroll the Settings list itself (`scrollSettings`), on
        // to Clear, the row under Learn (build 33 stopped at the DECK
        // header, swiping another list).
        let learn = element("ph.settings.deck.learn")
        let clearRow = element("ph.settings.deck.clear")
        scrollSettings(to: clearRow)
        if !isLaidOutAndHittable(learn) { scrollSettings(to: learn, down: false) }
        XCTAssertTrue(learn.exists, "Settings has no Learn from what I use")
        XCTAssertTrue(clearRow.exists, "Settings has no Clear what Pixel Hand learned")
        snap("settings-deck")
        // The switch carries the row's ID; its label also reads the subtitle.
        let toggle = app.switches["ph.settings.deck.learn"].exists
            ? app.switches["ph.settings.deck.learn"]
            : app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", "Learn from what I use")).firstMatch
        if isLaidOutAndHittable(toggle) {
            toggle.tap()
            sleep(1)
            snap("settings-deck-learning-off")
            toggle.tap()
            sleep(1)
        }
        scrollSettings(to: clearRow)
        guard isLaidOutAndHittable(clearRow) else {
            snap("settings-deck-clear-unreachable")
            XCTFail("Clear what Pixel Hand learned isn't on screen and hittable after scrolling: exists \(clearRow.exists), \(clearRow.exists ? "\(clearRow.frame)" : "no frame") in \(windowFrame())")
            return
        }
        guard requireTap("ph.settings.deck.clear", "Clear what Pixel Hand learned") else { return }
        let clear = app.buttons["Clear"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "Clear asks no confirmation")
        snap("settings-deck-clear-confirm")
        clear.tap()
        sleep(1)
        dismissSheet()
    }

    // MARK: - Build 33 fixes (test50–test52)

    /// Build 33 fixes, P2 (`test22` on iPhone): Live has Accept in every
    /// orientation, also after the panel was left in Compose, and with the
    /// panel dragged narrow.
    func test50_LiveAcceptAfterCompose() {
        useFullScreenAppsIfAsked()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            launch()
            guard connect() else { return }
            sleep(1)
            guard openTypePanel() else { return }
            XCTAssertTrue(element("ph.type.panel").waitForExistence(timeout: 3), "The Type panel didn't open")
            let tag = orientation == .portrait ? "portrait" : "landscape"
            // Leave it in Compose, close and reopen: it comes back in Compose.
            if tapIfExists("ph.type.mode.compose", timeout: 2) {
                sleep(1)
                XCTAssertFalse(element("ph.type.accept").exists, "Compose shows Accept")
                tapIfExists("ph.type.close")
                sleep(1)
                guard openTypePanel() else { return }
                sleep(1)
                snap("live-accept-\(tag)-reopened")
            }
            ensureLiveMode()
            sleep(1)
            snap("live-accept-\(tag)-live")
            let accept = element("ph.type.accept")
            XCTAssertTrue(accept.waitForExistence(timeout: 2), "Live has no Accept (Tab) action in \(tag) (mode: \(typePanelModeName()))")
            if accept.exists {
                XCTAssertGreaterThanOrEqual(accept.frame.width, 32, "Accept is too small: \(accept.frame)")
                XCTAssertGreaterThanOrEqual(accept.frame.height, 32, "Accept is too small: \(accept.frame)")
                XCTAssertTrue(windowFrame().contains(CGPoint(x: accept.frame.midX, y: accept.frame.midY)), "Accept is outside the window: \(accept.frame)")
            }
            // Narrowest panel (iPad; the iPhone's docked panel can't resize).
            let handle = element("ph.type.resize.trailing")
            if handle.exists {
                handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -800, dy: 0)))
                sleep(1)
                snap("live-accept-\(tag)-narrow")
                XCTAssertTrue(element("ph.type.accept").exists, "The narrow Live panel has no Accept")
            }
            tapIfExists("ph.type.close")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// Build 33 fixes: the Deck's Scroll up / Scroll down keys. Adds
    /// Scroll down from the library, then holds it for 1.5 s (this scrolls
    /// whatever is in front on the Mac: run it with the owner's OK) and
    /// taps it once. Removes the key again at the end.
    func test51_DeckScrollKeys() {
        launch()
        guard connect() else { return }
        // iPhone: the Deck tab (tapped at its centre: build 33's walks
        // read it as not hittable though a tap works). iPad: the column is
        // Now · Pages · Ask, no Deck tab.
        let deckTab = element("ph.tab.deck")
        if deckTab.waitForExistence(timeout: 2) {
            deckTab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            sleep(1)
        }
        showDeckPages()
        guard requireTap("ph.deck.edit", "Deck › Edit") else { return }
        sleep(1)
        let add = app.buttons["Add key"].firstMatch
        guard add.waitForExistence(timeout: 3) else {
            snap("scroll-key-no-add")
            XCTFail("Edit mode has no Add key")
            return
        }
        add.tap()
        XCTAssertTrue(element("ph.deck.actionLibrary").waitForExistence(timeout: 3), "The action library didn't open")
        let search = app.searchFields.firstMatch
        if search.waitForExistence(timeout: 2) {
            search.tap()
            search.typeText("Scroll")
            sleep(1)
        }
        snap("scroll-key-library")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Scroll down")).firstMatch
        guard row.waitForExistence(timeout: 3) else {
            XCTFail("The library lists no Scroll down")
            dismissSheet()
            return
        }
        row.tap()
        sleep(1)
        tapIfExists("ph.deck.done")
        sleep(1)
        let key = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "ph.deck.key", "Scroll down")).firstMatch
        guard key.waitForExistence(timeout: 3) else {
            snap("scroll-key-missing")
            XCTFail("The Scroll down key isn't on the page")
            return
        }
        snap("scroll-key-on-page")
        XCTAssertTrue((key.value as? String ?? "").isEmpty || !(key.value as? String ?? "").contains("⇟"), "A held key shows the Page Down fallback")
        // Hold: scrolls and repeats on the Mac. Lift: stops.
        key.press(forDuration: 1.5)
        sleep(1)
        snap("scroll-key-held")
        key.tap()
        sleep(1)
        snap("scroll-key-tapped")
        // Clean up: remove the key in edit mode.
        if tapIfExists("ph.deck.edit") {
            sleep(1)
            let remove = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Remove Scroll down")).firstMatch
            if remove.waitForExistence(timeout: 2) { remove.tap() }
            tapIfExists("ph.deck.done")
        }
    }

    /// Build 33 fixes, P3: with another device holding the Mac
    /// (`PH_QA_MAC_IN_USE=1`: connect the real iPad first), this device's
    /// "Connecting to <Mac>…" turns into "<Mac> may be in use by another
    /// device" with Try again and Cancel after about 12 s. Without the env
    /// value it only records what the connect toast says.
    func test52_MacInUseNotice() {
        launch()
        let inUse = element("ph.connect.inUse")
        guard ProcessInfo.processInfo.environment["PH_QA_MAC_IN_USE"] == "1" else {
            _ = connect()
            snap("mac-in-use-not-asked")
            XCTAssertFalse(inUse.exists, "The in-use notice shows while the Mac is free")
            return
        }
        // Tap the Mac (or let the launch reconnect dial it), then wait.
        if !element("ph.connect.toast").waitForExistence(timeout: 10) {
            let row = macRow()
            if row.waitForExistence(timeout: 20) { row.tap() }
        }
        XCTAssertTrue(inUse.waitForExistence(timeout: 40), "No in-use notice after 40 s at Connecting")
        snap("mac-in-use")
        if inUse.exists {
            XCTAssertTrue((inUse.label).contains("in use"), "The notice reads: \(inUse.label)")
            XCTAssertTrue(element("ph.connect.tryAgain").exists, "The notice has no Try again")
            XCTAssertTrue(element("ph.connect.cancel").exists, "The notice has no Cancel")
            tapIfExists("ph.connect.tryAgain")
            sleep(1)
            snap("mac-in-use-retry")
            XCTAssertFalse(inUse.exists, "Try again didn't go back to Connecting")
            tapIfExists("ph.connect.cancel")
        }
    }

    /// b34: with no header (iPhone landscape with the keyboard up) the
    /// field's row has a compact Live │ Compose toggle, so Compose can get
    /// back to Live and its Accept ⇥. Needs the on-screen keyboard (turn
    /// off I/O › Keyboard › Connect Hardware Keyboard): with the Mac's
    /// keyboard the panel keeps its header, and the walk only checks the
    /// header's switch is there and the toggle isn't.
    func test53_HeaderlessModeToggle() {
        useFullScreenAppsIfAsked()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        launch()
        guard connect() else { return }
        sleep(1)
        guard openTypePanel() else { return }
        XCTAssertTrue(element("ph.type.panel").waitForExistence(timeout: 3), "The Type panel didn't open")
        sleep(1)
        snap("headerless-toggle-open")
        let toggle = element("ph.type.mode.toggle")
        if element("ph.type.mode.live").exists {
            XCTAssertFalse(toggle.exists, "The compact toggle shows beside the header's Live │ Compose")
            XCTContext.runActivity(named: "SKIPPED: the panel has its header (hardware keyboard, or room above the keyboard)") { _ in }
            tapIfExists("ph.type.close")
            return
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 2), "No header and no mode toggle in the field's row")
        guard toggle.exists else { return }
        XCTAssertGreaterThanOrEqual(toggle.frame.width, 44, "The toggle's target is under 44 pt: \(toggle.frame)")
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44, "The toggle's target is under 44 pt: \(toggle.frame)")
        let field = element("ph.type.field")
        if field.exists {
            XCTAssertFalse(toggle.frame.intersects(field.frame), "The toggle overlaps the field: \(toggle.frame) vs \(field.frame)")
        }
        // To Compose: no Accept; back to Live: Accept.
        if (toggle.value as? String) == "Live" {
            toggle.tap()
            sleep(1)
        }
        snap("headerless-toggle-compose")
        XCTAssertEqual(toggle.value as? String, "Compose", "The toggle didn't switch to Compose")
        XCTAssertFalse(element("ph.type.accept").exists, "Compose shows Accept")
        toggle.tap()
        sleep(1)
        snap("headerless-toggle-live")
        XCTAssertEqual(toggle.value as? String, "Live", "The toggle didn't switch back to Live")
        XCTAssertTrue(element("ph.type.accept").waitForExistence(timeout: 2), "Live (from the compact toggle) has no Accept")
        checkPanelAboveKeyboard(element("ph.type.panel"), tag: "headerless-toggle")
        tapIfExists("ph.type.close")
    }

    // MARK: - Build 34, Deck, shell and Actions (test56–test59)

    /// Build 33 bug D: Return in Ask's field plans a sentence on every
    /// device (the iPad's hardware Return added a line instead). Plans
    /// only; nothing runs on the Mac. Portrait and landscape.
    func test56_AskReturnPlans() {
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard openAsk() else { snap("return-no-ask-\(tag)"); continue }
            let field = element("ph.ask.field")
            guard field.waitForExistence(timeout: 3) else { snap("return-no-field-\(tag)"); continue }
            if !hasKeyboardFocus(field) { field.tap() }
            field.typeText("open safari and go to apple.com")
            sleep(1)
            field.typeText("\n")
            sleep(2)
            snap("return-planned-\(tag)")
            XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 5), "Return didn't plan the sentence (\(tag))")
            let text = field.value as? String ?? ""
            XCTAssertFalse(text.contains("\n"), "Return left a new line in the field (\(tag)): \(text)")
            _ = tapIfExists("ph.ask.newRequest", timeout: 1)
            closeAsk()
            sleep(1)
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Build 33: on iPhone every surface tab is hittable, in portrait
    /// (the tab bar) and landscape (the rail). They read "not hittable"
    /// to XCTest while a finger worked (interactive glass around them).
    func test57_TabBarHittable() {
        launch()
        guard connect() else { return }
        guard !isPad else {
            snap("tabs-ipad-has-none")
            return
        }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            snap("tabs-\(tag)")
            let tabs = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "ph.tab.")).allElementsBoundByIndex
            XCTAssertFalse(tabs.isEmpty, "No surface tabs (\(tag))")
            for tab in tabs where tab.frame.width > 1 {
                let hittable = tab.isHittable
                XCTAssertTrue(hittable, "\(tab.identifier) isn't hittable: \(tab.frame) in \(windowFrame()) (\(tag))")
                // Build 39 (VG-003): the layering guard. Nothing is drawn
                // above a tab: the topmost element at its centre is the tab
                // (it names the cover if not, and attaches the cover list).
                assertTopmost(tab, tag: "\(tab.identifier)-\(tag)")
            }
            // Each surface tab selects (Ask opens its sheet, so not here).
            for id in ["ph.tab.deck", "ph.tab.screen", "ph.tab.pointer"] where element(id).exists {
                guard requireTap(id, "\(id) (\(tag))") else { continue }
                sleep(1)
                XCTAssertTrue(element(id).isSelected, "\(id) didn't select (\(tag))")
            }
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Build 33 (`test37`): the strip's More chip is pinned after the
    /// scrolling row, hittable without scrolling, and opens the Shortcuts
    /// sheet, whose search filters. Portrait and landscape.
    func test58_StripMorePinned() {
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let strip = element("ph.strip")
            guard strip.waitForExistence(timeout: 5) else {
                snap("more-no-strip-\(tag)")
                continue
            }
            guard element("ph.chip.more").waitForExistence(timeout: 8), let more = visibleMore() else {
                // No front app on the Mac: the strip has no More.
                snap("more-none-\(tag)")
                XCTContext.runActivity(named: "No More on screen (\(tag)): \(moreFrames())") { _ in }
                continue
            }
            snap("more-pinned-\(tag)")
            let window = windowFrame()
            XCTAssertTrue(window.contains(CGPoint(x: more.frame.midX, y: more.frame.midY)), "More is off screen: \(more.frame) in \(window) (\(tag))")
            XCTAssertTrue(more.isHittable, "More isn't hittable without scrolling: \(more.frame) (\(tag))")
            // Build 39 (VG-003): the layering guard; names the cover if any.
            assertTopmost(more, tag: "ph.chip.more-\(tag)")
            // More ends the strip: nothing but the margin after it.
            XCTAssertGreaterThanOrEqual(more.frame.maxX, strip.frame.maxX - 40, "More isn't at the strip's end: \(more.frame) in the strip \(strip.frame) (\(tag))")
            // Build 36 (x 1548 on iPad, 714 on iPhone): the chips scrolled
            // past the row's visible end are laid out beyond More (the
            // scroll content runs on under the fade), so only the chips that
            // can be tapped now are compared.
            let chips = strip.descendants(matching: .any).matching(identifier: "ph.strip.chip").allElementsBoundByIndex
            let shown = chips.filter { $0.frame.width > 1 && isOnScreen($0, in: window) && $0.isHittable }
            if let last = shown.max(by: { $0.frame.minX < $1.frame.minX }) {
                XCTAssertLessThanOrEqual(last.frame.minX, more.frame.minX, "A chip in view sits after More: \(last.label) \(last.frame), More \(more.frame) (\(tag))")
            }
            // Scrolling the chips leaves More where it is.
            let before = more.frame
            strip.swipeLeft()
            sleep(1)
            XCTAssertEqual(more.frame.minX, before.minX, accuracy: 2, "More scrolled with the chips (\(tag))")
            guard more.isHittable else { continue }
            more.tap()
            let sheet = element("ph.apps.shortcuts")
            XCTAssertTrue(sheet.waitForExistence(timeout: 3), "More didn't open the Shortcuts sheet (\(tag))")
            let search = app.searchFields.firstMatch
            if search.waitForExistence(timeout: 3) {
                search.tap()
                search.typeText("zzzq")
                sleep(1)
                snap("more-search-\(tag)")
                XCTAssertTrue(searchFiltered(), "Search didn't filter (\(tag)): the field reads \"\(search.value as? String ?? "")\"")
            }
            dismissSheet()
            sleep(1)
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Build 33 (`test40`, `test41`): iPad landscape. The sidebar lists its
    /// Macs as separate elements (`ph.sidebar.mac`; the sidebar's swipe-out
    /// action had merged them away), swiping one out hides the sidebar,
    /// and the pill and the left handle each bring it back.
    func test59_SidebarCardsPillAndHandle() {
        launch()
        guard connect() else { return }
        guard isPad else {
            snap("sidebar-iphone-has-none")
            return
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(2)
        // Bring it back if an earlier walk left it hidden.
        if element("ph.edge.left").exists { tapIfExists("ph.edge.left") }
        sleep(1)
        let card = element("ph.sidebar.mac")
        XCTAssertTrue(card.waitForExistence(timeout: 3), "The sidebar shows no Mac card (ph.sidebar.mac)")
        snap("sidebar-cards")
        guard card.exists else { return }
        XCTAssertGreaterThan(card.frame.height, 30, "The card is a sliver: \(card.frame)")
        XCTAssertLessThan(card.frame.width, 200, "The card spans more than the sidebar: \(card.frame)")

        // Swipe out, then the pill opens it.
        card.swipeLeft()
        sleep(1)
        checkSwipeOpenedNoSheet("test59")
        XCTAssertTrue(element("ph.edge.left").waitForExistence(timeout: 3), "Swiping the card out didn't hide the sidebar")
        snap("sidebar-hidden")
        guard requireTap("ph.header.macPill", "the Mac pill") else { return }
        sleep(1)
        snap("sidebar-from-pill")
        XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The pill didn't open the Macs sidebar")
        XCTAssertFalse(app.buttons["Add another Mac"].exists, "The pill opened My Macs instead of the sidebar")
        if app.buttons["Add another Mac"].exists { dismissSheet() }

        // Swipe out, then the left handle opens it.
        let again = element("ph.sidebar.mac")
        guard again.waitForExistence(timeout: 2) else { return }
        again.swipeLeft()
        sleep(1)
        checkSwipeOpenedNoSheet("test59-again")
        guard requireTap("ph.edge.left", "the left handle") else { return }
        sleep(1)
        snap("sidebar-from-handle")
        XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The left handle didn't open the Macs sidebar")
        XCTAssertFalse(element("ph.edge.left").exists, "The left handle stayed with the sidebar open")
    }

    /// Protocol 18 (live sync, phase 2): web text is off by default and
    /// allowed per app from the Type panel's status. Only with
    /// `PH_QA_WEB_TEXT=1` (or `deny`): the app fakes the Mac's side
    /// (`-qa.fakeWebText`, `QAFakeWebMac`), so the real Mac's allow list is
    /// untouched and nothing is typed on the Mac. Any app may be in front.
    ///  1. Live shows Blind, "Web text is off for Claude";
    ///  2. the status's explanation offers Allow; a tap says "Check your
    ///     Mac…" while the (fake) Mac asks;
    ///  3. allowed: the status reaches Sync and the field shows the
    ///     (fake) app's text; the explanation names the engine's limit;
    ///     typing goes in at the Mac's caret, even after a tap elsewhere;
    ///  4. with `deny`: "Not allowed on your Mac", and no Allow.
    func test60_WebTextAllowFlow() {
        let mode = ProcessInfo.processInfo.environment["PH_QA_WEB_TEXT"] ?? ""
        guard mode == "1" || mode == "allow" || mode == "deny" else {
            snap("skipped-web-text")
            XCTContext.runActivity(named: "SKIPPED: set PH_QA_WEB_TEXT=1 (or deny) to walk the web text Allow flow") { _ in }
            return
        }
        let deny = mode == "deny"
        launch(extraArguments: ["-qa.fakeWebText", deny ? "deny" : "allow"])
        guard connect() else { return }
        sleep(1)
        guard openTypePanel() else { return }
        ensureLiveMode()
        let status = element("ph.type.sync")
        guard status.waitForExistence(timeout: 5) else {
            snap("missing-ph.type.sync")
            XCTFail("No status in the Type panel's header")
            return
        }
        let off = NSPredicate(format: "value CONTAINS %@", "Web text is off for Claude")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: off, object: status)], timeout: 6), .completed,
                       "The status doesn't say web text is off (value “\(status.value as? String ?? "")”)")
        snap("webtext-off")

        status.tap()
        let allow = element("ph.type.webText.allow")
        guard allow.waitForExistence(timeout: 3) else {
            snap("missing-allow")
            XCTFail("The status's explanation offers no Allow")
            return
        }
        XCTAssertTrue(element("ph.type.sync.explain").label.contains("Web text is off for Claude"))
        snap("webtext-offer")
        allow.tap()
        let detail = element("ph.type.webText.detail")
        let asking = NSPredicate(format: "label CONTAINS %@", "Check your Mac")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: asking, object: detail)], timeout: 3), .completed,
                       "No “Check your Mac” while the Mac asks")
        snap("webtext-asking")

        if deny {
            let notAllowed = NSPredicate(format: "label CONTAINS %@", "Not allowed on your Mac")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: notAllowed, object: detail)], timeout: 6), .completed,
                           "The Mac's Don't Allow isn't shown")
            XCTAssertFalse(allow.exists, "Allow is still offered after Don't Allow")
            snap("webtext-denied")
            dismissPopover()
            tapIfExists("ph.type.close")
            return
        }

        dismissPopover()
        let synced = NSPredicate(format: "label == %@", "In sync with the Mac")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: synced, object: status)], timeout: 8), .completed,
                       "The status didn't reach Sync after Allow (label “\(status.label)”)")
        let field = element("ph.type.field")
        XCTAssertEqual(fieldText(field), "Hello from Claude", "The field doesn't show the allowed app's text")
        snap("webtext-synced")

        // The engine's limit, in plain words.
        status.tap()
        let explain = element("ph.type.sync.explain")
        if explain.waitForExistence(timeout: 3) {
            XCTAssertTrue(explain.label.contains("typing goes in at the Mac's caret"), "The explanation doesn't name the engine's limit: “\(explain.label)”")
            snap("webtext-limits")
        }
        dismissPopover()

        // A tap mid-text doesn't move the Mac's caret; typing lands at it.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)).tap()
        sleep(1)
        app.typeText("!")
        let typed = NSPredicate(format: "value == %@", "Hello from Claude!")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: typed, object: field)], timeout: 5), .completed,
                       "Typing didn't land at the Mac's caret (field “\(fieldText(field))”)")
        snap("webtext-typed")
        tapIfExists("ph.type.close")
    }

    /// Closes an open popover (iPad) or sheet-like popover (iPhone).
    private func dismissPopover() {
        let region = app.otherElements["PopoverDismissRegion"]
        if region.exists {
            region.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
        }
        sleep(1)
    }

    /// Live sync phase 3 (`LANE-live-sync-loupe.md`): tap and drag in the
    /// Type panel's loupe. `-qa.fakeLoupeMirror YES` draws a stand-in for
    /// the mirror (a 520 × 64 pt field at 420, 360 on a 1512 × 982 pt
    /// display) and records each request in `ph.type.loupe.lastPointer`
    /// instead of sending it, so nothing clicks the real Mac. Pro (the
    /// free plan gets the paywall from the target chip instead).
    func test61_LoupeTapAndDrag() {
        launch(extraArguments: ["-qa.fakeLoupeMirror", "YES"])
        guard connect() else { return }
        guard openTypePanel() else { return }
        guard tapIfExists("ph.type.target") else {
            snap("loupe-missing-target")
            return
        }
        let loupe = element("ph.type.loupe")
        guard loupe.waitForExistence(timeout: 3) else {
            snap("loupe-paywall")
            return
        }
        sleep(1)
        snap("loupe-fake-mirror")
        let recorder = element("ph.type.loupe.lastPointer")
        XCTAssertTrue(recorder.waitForExistence(timeout: 2), "No QA recorder in the loupe")
        func last() -> String { (recorder.value as? String) ?? "" }
        /// The display point of the last request, if any.
        func point() -> (x: Int, y: Int)? {
            let parts = last().split(separator: " ")
            guard parts.count >= 2 else { return nil }
            let xy = parts[1].split(separator: ",").compactMap { Int($0) }
            return xy.count == 2 ? (xy[0], xy[1]) : nil
        }

        // Tap: a click inside the stand-in field (the crop centres it).
        loupe.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        snap("loupe-tap-ripple")
        XCTAssertTrue(last().hasPrefix("click "), "A tap in the loupe didn't click: \(last())")
        if let p = point() {
            XCTAssertTrue((420...940).contains(p.x) && (360...424).contains(p.y), "The tap didn't map into the field: \(last())")
        }

        // A quick slide pans the loupe: nothing new is sent.
        let before = last()
        loupe.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: loupe.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)))
        sleep(1)
        snap("loupe-panned")
        XCTAssertEqual(last(), before, "A quick slide reached the Mac; it should only pan the loupe")

        // Hold, then drag: down … up (the recorder keeps the last, the up).
        loupe.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
            .press(forDuration: 0.8, thenDragTo: loupe.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.45)))
        sleep(1)
        snap("loupe-drag-selected")
        XCTAssertTrue(last().hasPrefix("up "), "Hold-then-drag didn't end with a release: \(last())")

        tapIfExists("ph.type.target") // close the loupe
    }

    // MARK: - Build 36 walk fixes (b37-shell, test69–test72)

    /// Build 36 (`test04`, the Settings walks): the header's More menu
    /// shows Settings and Disconnect as its own items
    /// (`ph.header.settings`, `ph.header.disconnect`), on screen and
    /// hittable, and closes from its button without disconnecting. The
    /// hidden ⌘, "Settings" command is never the one picked. Sends nothing
    /// to the Mac.
    func test69_HeaderMenuItems() {
        launch()
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard requireTap("ph.header.more", "the header's More (\(tag))") else { continue }
            sleep(1)
            snap("header-menu-\(tag)")
            let settings = element("ph.header.settings")
            let disconnect = element("ph.header.disconnect")
            XCTAssertTrue(settings.waitForExistence(timeout: 2) && isOnScreen(settings) && settings.isHittable,
                          "Settings isn't an item on screen: \(settings.frame) (\(tag))")
            XCTAssertTrue(disconnect.exists && isOnScreen(disconnect) && disconnect.isHittable,
                          "Disconnect isn't an item on screen: \(disconnect.frame) (\(tag))")
            let picked = menuItem("ph.header.settings", label: "Settings")
            XCTAssertNotNil(picked, "No Settings item a walk can tap (\(tag))")
            if let picked {
                XCTAssertTrue(isOnScreen(picked), "The walk picked a Settings that isn't on screen: \(picked.frame) (\(tag))")
            }
            closeMenu(openedBy: "ph.header.more", item: "ph.header.disconnect")
            snap("header-menu-closed-\(tag)")
            XCTAssertFalse(disconnect.exists && disconnect.isHittable, "The More menu didn't close (\(tag))")
            XCTAssertTrue(isConnected(), "Closing the More menu disconnected (\(tag))")
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Build 36 (`test19`, iPad): Ask's field and its Plan button stay in
    /// view while the palette grows above them, a word at a time: in the
    /// column on iPad (portrait and landscape), in the sheet on iPhone.
    /// Then Plan plans. Plans only; nothing runs on the Mac.
    func test70_AskFieldStaysInView() {
        launch()
        guard connect() else { return }
        let orientations: [UIDeviceOrientation] = isPad ? [.portrait, .landscapeLeft] : [.portrait]
        for orientation in orientations {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard openAsk() else {
                XCTFail("Ask didn't open (\(tag))")
                continue
            }
            let field = element("ph.ask.field")
            guard field.waitForExistence(timeout: 3) else {
                snap("ask-no-field-\(tag)")
                XCTFail("No Ask field (\(tag))")
                continue
            }
            if !hasKeyboardFocus(field) { field.tap() }
            for word in ["open ", "safari ", "and ", "show ", "mission ", "control"] {
                field.typeText(word)
                sleep(1)
                let submit = element("ph.ask.submit")
                let inView = submit.exists && submit.isHittable
                XCTAssertTrue(inView, "The Plan button left the view after typing \"\(word)\": \(submit.frame) in \(windowFrame()) (\(tag))")
                if !inView {
                    snap("ask-field-out-of-view-\(tag)")
                    break
                }
            }
            snap("ask-field-in-view-\(tag)")
            submitAsk("(test70, \(tag))")
            XCTAssertTrue(element("ph.ask.run").waitForExistence(timeout: 10), "Asking didn't plan (\(tag))")
            snap("ask-planned-\(tag)")
            closeAsk()
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Build 36 (`test40`, `test41`, `test59`): on iPad landscape a swipe
    /// that closes a panel isn't also a tap on what it ended on. A short
    /// swipe on a Mac card hides the sidebar and opens no My Macs, and the
    /// pill brings the sidebar back. A short swipe that starts on the
    /// column's Pages segment collapses the column and leaves Now
    /// selected. Sends nothing to the Mac.
    func test71_PanelSwipeIsNotATap() {
        launch()
        guard connect() else { return }
        guard isPad else {
            snap("swipe-iphone-has-no-panels")
            return
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(2)
        if element("ph.edge.left").exists {
            tapIfExists("ph.edge.left")
            sleep(1)
        }
        let card = element("ph.sidebar.mac")
        guard card.waitForExistence(timeout: 3) else {
            snap("swipe-no-card")
            XCTFail("No Mac card in the sidebar")
            return
        }
        // Ends on the card it started on: the case that also tapped it.
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)))
        sleep(1)
        snap("swipe-card-short")
        checkSwipeOpenedNoSheet("test71")
        XCTAssertTrue(element("ph.edge.left").waitForExistence(timeout: 3), "A short swipe on the card didn't hide the sidebar")
        guard requireTap("ph.header.macPill", "the Mac pill") else { return }
        sleep(1)
        snap("swipe-pill-sidebar")
        XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The pill didn't bring the sidebar back")
        XCTAssertFalse(element("ph.macs.done").exists, "The pill opened My Macs, not the sidebar")

        // The column's row: start on Pages with Now selected.
        guard element("ph.column.deck").waitForExistence(timeout: 3) else {
            snap("swipe-no-column")
            return
        }
        guard requireTap("ph.deck.tab.now", "the column's Now tab") else { return }
        sleep(1)
        let pages = element("ph.deck.tab.pages")
        guard pages.exists else { return }
        let from = pages.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 60, dy: 0)))
        sleep(1)
        snap("swipe-column-short")
        guard element("ph.edge.right").waitForExistence(timeout: 3) else {
            XCTFail("A short swipe on the column's row didn't collapse it")
            return
        }
        guard requireTap("ph.edge.right", "the right handle") else { return }
        sleep(1)
        let now = element("ph.deck.tab.now")
        XCTAssertTrue(now.waitForExistence(timeout: 3), "The right handle didn't bring the column back")
        XCTAssertTrue(now.isSelected, "The swipe on the column's row also switched it to Pages")
    }

    // MARK: - Build 38 surfaces (b38-surfaces, test76–test79)

    /// VG-001 (build 37, P1): at AX3, Continue was under the home indicator
    /// and the iPad walk never left page 2. Every page's Continue (and Back
    /// from page 2) must be hittable without scrolling, in portrait and
    /// landscape, until "Find my Mac" leaves onboarding. Sends nothing to
    /// the Mac.
    func test76_OnboardingButtonsPinnedAtAX3() {
        useFullScreenAppsIfAsked()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let tag = orientation == .portrait ? "portrait" : "landscape"
            launch(onboarded: false, extraArguments: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ])
            sleep(1)
            var reachedEnd = false
            for page in 1...8 {
                let next = element("ph.onboarding.continue")
                guard next.waitForExistence(timeout: 4) else {
                    snap("\(tag)-missing-continue-\(page)")
                    XCTFail("No Continue on page \(page) (\(tag))")
                    break
                }
                snap("\(tag)-page-\(page)")
                XCTAssertTrue(next.isHittable, "Continue isn't hittable on page \(page) (\(tag), AX3)")
                if page > 1 {
                    XCTAssertTrue(element("ph.onboarding.back").isHittable, "Back isn't hittable on page \(page) (\(tag), AX3)")
                }
                if next.label == "Find my Mac" {
                    // VG-025: the link to the Mac app can be sent or copied.
                    XCTAssertTrue(element("ph.onboarding.shareMacLink").exists, "No way to send the Mac app link")
                    reachedEnd = true
                    break
                }
                next.tap()
                sleep(1)
            }
            XCTAssertTrue(reachedEnd, "Onboarding never reached Find my Mac (\(tag), AX3)")
            app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// VG-024: onboarding names the Deck, Ask, the Type panel and Send, on a
    /// page of its own that Skip still skips. Sends nothing to the Mac.
    func test77_OnboardingIntroducesDeckAndAsk() {
        launch(onboarded: false)
        var titles: [String] = []
        for _ in 0..<8 {
            let title = element("ph.onboarding.title")
            if title.waitForExistence(timeout: 3) { titles.append(title.label) }
            let next = element("ph.onboarding.continue")
            guard next.waitForExistence(timeout: 3), next.label != "Find my Mac" else { break }
            next.tap()
            sleep(1)
        }
        snap("onboarding-last-page")
        XCTAssertTrue(titles.contains("Buttons, Ask and typing"), "No page introduces the Deck and Ask: \(titles)")
        XCTAssertEqual(titles.count, 6, "Expected six onboarding pages: \(titles)")
        // Skip from the first page still leaves at once.
        app.terminate()
        launch(onboarded: false)
        XCTAssertTrue(tapIfExists("ph.onboarding.skip"), "No Skip on the first page")
        sleep(2)
        XCTAssertFalse(element("ph.onboarding.continue").exists, "Skip didn't leave onboarding")
    }

    /// VG-004 / VG-005 / VG-008 (Ask): once a plan shows, Run, Save as key,
    /// Edit and New request are all hittable without scrolling (iPad
    /// portrait cut them in half), and after a palette result runs, the
    /// field is empty. Plans only; runs nothing on the Mac.
    func test78_AskActionsPinned() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        guard openAsk() else { snap("no-ask"); return }
        let field = element("ph.ask.field")
        guard field.waitForExistence(timeout: 3) else { snap("no-ask-field"); return }
        if !hasKeyboardFocus(field) { field.tap() }
        field.typeText("open safari, wait 1 second, press return, open notes")
        _ = tapIfExists("ph.ask.submit")
        sleep(3)
        snap("ask-plan-portrait")
        for id in ["ph.ask.run", "ph.ask.saveAsKey", "ph.ask.edit", "ph.ask.newRequest"] {
            let button = element(id)
            XCTAssertTrue(button.waitForExistence(timeout: 3), "\(id) is missing under the plan")
            XCTAssertTrue(button.isHittable, "\(id) isn't hittable without scrolling (VG-004)")
        }
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "{answer}")).firstMatch.exists, "A raw {answer} token shows (VG-007)")
        closeAsk()
    }

    /// VG-023 (loupe): the loupe names itself and closes from its own
    /// button. Uses the QA stand-in mirror (`-qa.fakeLoupeMirror`), so no
    /// click reaches the Mac.
    func test79_LoupeCaptionAndClose() {
        launch(extraArguments: ["-qa.fakeLoupeMirror", "YES"])
        guard connect() else { return }
        guard openTypePanel() else { return }
        guard tapIfExists("ph.type.target") else { snap("loupe-missing-target"); return }
        let loupe = element("ph.type.loupe")
        guard loupe.waitForExistence(timeout: 3) else { snap("loupe-paywall"); return }
        sleep(1)
        snap("loupe-caption")
        XCTAssertTrue(element("ph.type.loupe.caption").exists, "The loupe has no caption (VG-023)")
        guard requireTap("ph.type.loupe.close", "the loupe's close button") else { return }
        sleep(1)
        snap("loupe-closed")
        XCTAssertFalse(loupe.exists, "The loupe's close button didn't close it")
    }


    // MARK: - Build 38 (b38-shell): test72–test75

    /// Build 38 (VG-032): at AX3 the header's More menu shows Settings on
    /// screen and first, and Disconnect on screen, on both devices, portrait
    /// and landscape. The folded circles are one submenu. Sends nothing.
    func test72_SettingsReachableAtAX3() {
        launch(extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        guard connect() else { return }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let tag = orientation == .portrait ? "portrait" : "landscape"
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            guard requireTap("ph.header.more", "the header's More at AX3 (\(tag))") else { continue }
            sleep(1)
            snap("ax3-more-menu-\(tag)")
            let settings = element("ph.header.settings")
            let disconnect = element("ph.header.disconnect")
            XCTAssertTrue(settings.waitForExistence(timeout: 2) && isOnScreen(settings) && settings.isHittable,
                          "At AX3, Settings isn't on screen in More: \(settings.frame) (\(tag))")
            XCTAssertTrue(disconnect.exists && isOnScreen(disconnect),
                          "At AX3, Disconnect isn't on screen in More: \(disconnect.frame) (\(tag))")
            if settings.exists, disconnect.exists {
                XCTAssertLessThan(settings.frame.minY, disconnect.frame.minY, "Settings doesn't lead the menu (\(tag))")
            }
            closeMenu(openedBy: "ph.header.more", item: "ph.header.disconnect")
            XCTAssertTrue(isConnected(), "Closing the More menu disconnected (\(tag))")
        }
        // And Settings opens from there.
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(openSettings(), "Settings didn't open from More at AX3")
        snap("ax3-settings-open")
    }

    /// Build 38 (`test40`, `test59`, third build): iPad landscape. With the
    /// sidebar hidden, the left handle is a member of the columns row and
    /// opens the Macs sidebar; the handle goes with the sidebar's return.
    /// Hidden through VoiceOver's "Hide the Macs sidebar" on a card, so no
    /// swipe or tap is shared with it. Sends nothing.
    func test73_LeftHandleOpensSidebar() {
        launch()
        guard connect() else { return }
        guard isPad else {
            snap("left-handle-iphone-has-none")
            return
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(2)
        if element("ph.edge.left").exists { tapIfExists("ph.edge.left"); sleep(1) }
        let card = element("ph.sidebar.mac")
        guard card.waitForExistence(timeout: 3) else {
            snap("left-handle-no-card")
            XCTFail("No Mac card in the sidebar")
            return
        }
        card.swipeLeft()
        sleep(1)
        checkSwipeOpenedNoSheet("test73")
        let handle = element("ph.edge.left")
        guard handle.waitForExistence(timeout: 3) else {
            snap("left-handle-missing")
            XCTFail("Hiding the sidebar didn't leave the left handle")
            return
        }
        snap("left-handle-shown")
        XCTAssertGreaterThanOrEqual(handle.frame.minX, -1, "The handle's target starts on screen: \(handle.frame)")
        XCTAssertTrue(handle.isHittable, "The left handle isn't hittable: \(handle.frame)")
        if !handle.isHittable { reportCover(of: handle, tag: "ph.edge.left-test73") }
        guard requireTap("ph.edge.left", "the left handle") else { return }
        sleep(1)
        snap("left-handle-opened")
        XCTAssertTrue(element("ph.sidebar.mac").waitForExistence(timeout: 3), "The left handle didn't open the Macs sidebar")
        XCTAssertFalse(element("ph.edge.left").exists, "The left handle stayed with the sidebar open")
        XCTAssertFalse(element("ph.macs.done").exists, "The handle opened My Macs, not the sidebar")
    }

    /// Build 38 (VG-015): a key that asks first opens an opaque sheet with
    /// Cancel and Run, both in view. The Mac menu's Lock Screen asks
    /// first; the walk taps Cancel, so nothing runs on the Mac.
    func test74_KeyConfirmSheet() {
        launch()
        guard connect() else { return }
        guard openDeckPages() else { return }
        sleep(1)
        guard tapIfExists("ph.deck.macMenu") else {
            snap("confirm-no-mac-menu")
            XCTContext.runActivity(named: "SKIPPED: no Mac menu in this header (narrow)") { _ in }
            return
        }
        sleep(1)
        let lock = app.buttons["Lock Screen"].firstMatch
        guard lock.waitForExistence(timeout: 2), lock.isHittable else {
            snap("confirm-no-lock")
            dismissMenu()
            XCTFail("The Mac menu has no Lock Screen")
            return
        }
        lock.tap()
        let sheet = element("ph.deck.confirm")
        let run = element("ph.deck.confirm.run")
        let cancel = element("ph.deck.confirm.cancel")
        guard run.waitForExistence(timeout: 3) else {
            // Lock Screen ran without asking on this deck: nothing to check.
            snap("confirm-not-asked")
            XCTContext.runActivity(named: "SKIPPED: Lock Screen doesn't ask first on this deck") { _ in }
            return
        }
        snap("confirm-sheet")
        XCTAssertTrue(sheet.exists, "The confirmation isn't the Deck's sheet")
        XCTAssertTrue(run.isHittable && isOnScreen(run), "Run isn't in view: \(run.frame)")
        XCTAssertTrue(cancel.isHittable && isOnScreen(cancel), "Cancel isn't in view: \(cancel.frame)")
        XCTAssertEqual(run.label, "Run", "The walks find Run by its label")
        cancel.tap()
        sleep(1)
        XCTAssertFalse(run.exists && run.isHittable, "Cancel didn't close the confirmation")
        XCTAssertTrue(isConnected(), "Cancelling disconnected")
    }

    /// Build 38 (VG-029): in iPad landscape the open column has a visible
    /// collapse button; it collapses the column to the right handle, and
    /// the handle brings it back. iPhone landscape (the rail) has no
    /// collapse: its column holds the header. Sends nothing.
    func test75_ColumnCollapseButtonLandscape() {
        launch()
        guard connect() else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(2)
        guard isPad else {
            snap("column-rail")
            XCTAssertFalse(element("ph.column.collapse").exists, "The iPhone rail's column can't collapse")
            return
        }
        if element("ph.edge.right").exists { tapIfExists("ph.edge.right"); sleep(1) }
        guard requireTap("ph.column.collapse", "the column's collapse button (landscape)") else { return }
        sleep(1)
        snap("column-collapsed-by-button")
        XCTAssertTrue(element("ph.edge.right").waitForExistence(timeout: 3), "The collapse button didn't collapse the column")
        guard requireTap("ph.edge.right", "the right handle") else { return }
        sleep(1)
        snap("column-back")
        XCTAssertTrue(element("ph.column.deck").waitForExistence(timeout: 3), "The right handle didn't bring the column back")
        XCTAssertTrue(element("ph.column.collapse").exists, "The column came back without its collapse button")
    }

    /// Switches the Type panel to Live when Compose is on (build 33
    /// fixes). With no header (iPhone landscape with the keyboard up) it
    /// uses the field row's compact toggle (b34).
    private func ensureLiveMode() {
        let toggle = element("ph.type.mode.toggle")
        if !element("ph.type.mode.live").exists, toggle.exists {
            if (toggle.value as? String) == "Compose", toggle.isHittable {
                toggle.tap()
                sleep(1)
            }
            return
        }
        let live = element("ph.type.mode.live")
        guard live.waitForExistence(timeout: 1), !live.isSelected else { return }
        if live.isHittable {
            live.tap()
        } else {
            live.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        sleep(1)
    }

    /// "Live", "Compose", or "unknown" when the switch isn't on screen.
    private func typePanelModeName() -> String {
        let live = element("ph.type.mode.live"), compose = element("ph.type.mode.compose")
        if live.exists, live.isSelected { return "Live" }
        if compose.exists, compose.isSelected { return "Compose" }
        let toggle = element("ph.type.mode.toggle")
        if toggle.exists, let value = toggle.value as? String, !value.isEmpty { return value }
        return "unknown"
    }

    private func tapFieldStart(_ field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.0)).withOffset(CGVector(dx: 2, dy: 14)).tap()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func tapIfExists(_ id: String, timeout: TimeInterval = 3) -> Bool {
        let el = element(id)
        guard el.waitForExistence(timeout: timeout) else {
            snap("missing-\(id)")
            return false
        }
        guard el.isHittable else {
            snap("not-hittable-\(id)")
            return false
        }
        el.tap()
        return true
    }

    private func dismissSheet() {
        for label in ["Done", "Close", "Cancel"] {
            let button = app.buttons[label].firstMatch
            if button.exists, button.isHittable {
                button.tap()
                sleep(1)
                return
            }
        }
        app.swipeDown(velocity: .fast)
        sleep(1)
    }

    /// Opens the Type panel from whichever keyboard button this window
    /// has: the dock's, the rail's (iPhone landscape, VQ-105) or the pad's.
    /// `required`: no button at all is a failure (VQ-105 had the walks
    /// return early and pass), with a `missing-keyboard-button` snapshot.
    @discardableResult
    private func openTypePanel(required: Bool = true) -> Bool {
        for id in ["ph.dock.keyboard", "ph.rail.keyboard", "ph.trackpad.keyboard"] where tapIfExists(id, timeout: 1) {
            return true
        }
        // Build 28 bug 2 (VQ-105): the rail's circle must be a full-size
        // target inside the window. If XCTest still calls it not hittable,
        // record it and tap its centre, so the walk goes on to the panel.
        let rail = element("ph.rail.keyboard")
        if rail.exists {
            let frame = rail.frame, window = windowFrame()
            XCTAssertGreaterThanOrEqual(frame.width, 44, "The rail's keyboard button is too small: \(frame)")
            XCTAssertGreaterThanOrEqual(frame.height, 44, "The rail's keyboard button is too small: \(frame)")
            XCTAssertTrue(window.contains(CGPoint(x: frame.midX, y: frame.midY)), "The rail's keyboard button is outside the window: \(frame) in \(window)")
            rail.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            if element("ph.type.panel").waitForExistence(timeout: 2) { return true }
        }
        if required {
            snap("missing-keyboard-button")
            XCTFail("No keyboard button (ph.dock.keyboard, ph.rail.keyboard or ph.trackpad.keyboard) to open the Type panel")
        }
        return false
    }

    /// The app's window. `app.windows.firstMatch` can be a window that
    /// reads as zero (build 28, `test23`), so take the largest.
    private func windowFrame() -> CGRect {
        let frames = app.windows.allElementsBoundByIndex.map(\.frame).filter { $0.width > 0 && $0.height > 0 }
        return frames.max { $0.width * $0.height < $1.width * $1.height } ?? app.frame
    }

    /// Build 28 bug 6 (P1): the Type panel sits above the on-screen
    /// keyboard and its header's mode switch is hittable.
    private func checkPanelAboveKeyboard(_ panel: XCUIElement, tag: String) {
        guard panel.exists else { return }
        // Build 30: XCTest can report the keyboard in portrait coordinates
        // while the app is in landscape (iPhone test18: (−226, 0, 162,
        // 874) against a 874 × 402 window); it's put in the window's space
        // first, and only a keyboard docked on screen is compared.
        let window = windowFrame()
        if let keyboard = app.keyboards.allElementsBoundByIndex.first, keyboard.exists,
           let frame = dockedKeyboardFrame(keyboard.frame, in: window), frame.height > 100 {
            let card = element("ph.type.card")
            let panelFrame = card.exists ? card.frame : panel.frame
            XCTAssertLessThanOrEqual(panelFrame.maxY, frame.minY + 1, "The Type panel is under the keyboard (\(tag)): \(panelFrame) / \(frame) (as reported: \(keyboard.frame))")
        }
        for id in ["ph.type.mode.compose", "ph.type.mode.live", "ph.type.tab.numpad", "ph.type.close"] {
            let control = element(id)
            if control.exists {
                XCTAssertTrue(control.isHittable, "\(id) isn't hittable (\(tag))")
            }
        }
    }

    /// The keyboard's frame in the window's space, when it is docked on
    /// screen (spans the window's width and reaches its bottom); `nil`
    /// when it is hidden, floating or off screen. A frame reported in the
    /// other orientation's space is turned a quarter either way and the
    /// one that reads as a docked keyboard is used.
    private func dockedKeyboardFrame(_ reported: CGRect, in window: CGRect) -> CGRect? {
        let short = min(window.width, window.height), long = max(window.width, window.height)
        let r = reported
        let candidates = [
            r,
            // Portrait space → landscape, both ways round.
            CGRect(x: r.minY, y: short - r.maxX, width: r.height, height: r.width),
            CGRect(x: long - r.maxY, y: r.minX, width: r.height, height: r.width),
        ]
        return candidates.first { frame in
            frame.width >= frame.height
                && frame.width >= window.width * 0.9
                && frame.maxY >= window.maxY - 1
                && frame.minY < window.maxY - 1
                && frame.minY > window.minY
        }
    }

    /// Build 30 bug 1: a tap in Live's field shows no Select / Select All /
    /// AutoFill menu over the field.
    private func checkNoEditMenu(tag: String) {
        for title in ["Select", "Select All", "AutoFill"] {
            let item = app.menuItems[title].firstMatch
            if item.exists {
                snap("edit-menu-\(tag)")
                XCTFail("The tap opened the edit menu (\(title)) instead of just placing the caret (\(tag))")
                dismissMenu()
                return
            }
        }
    }

    /// Taps a control that the walk can't go on without, or fails with
    /// what was wrong (missing, or there but not hittable) and a snapshot.
    @discardableResult
    private func requireTap(_ id: String, _ what: String, timeout: TimeInterval = 3) -> Bool {
        let el = element(id)
        guard el.waitForExistence(timeout: timeout) else {
            snap("missing-\(id)")
            XCTFail("No \(what) (\(id)) to tap")
            return false
        }
        guard el.isHittable else {
            snap("not-hittable-\(id)")
            XCTFail("\(what.prefix(1).uppercased() + what.dropFirst()) (\(id)) is there but not hittable: \(el.frame) in the window \(windowFrame())")
            reportCover(of: el, tag: id)
            return false
        }
        el.tap()
        return true
    }

    /// OT-12: the loupe sits above or below the panel's card, never on it,
    /// unless the room is too short for both (then it is squeezed to its
    /// 96 pt minimum and may overlap the card's top). The card is measured
    /// from its blocks, so the resize handles straddling its bottom
    /// corners (build 28 bug 3: they reached into a loupe below the panel)
    /// don't count.
    /// b37: how tall the resize handle says the panel can get here
    /// ("… points, at most N tall"), or `nil` from an older build.
    private func resizeTallest(_ handle: XCUIElement) -> CGFloat? {
        guard let value = handle.value as? String, let range = value.range(of: "at most ") else { return nil }
        let number = value[range.upperBound...].prefix { $0.isNumber }
        return Double(number).map { CGFloat($0) }
    }

    /// The card's frame (`ph.type.card`), else the panel's.
    private func cardFrame(_ panel: XCUIElement) -> CGRect {
        let card = element("ph.type.card")
        return card.exists ? card.frame : panel.frame
    }

    private func checkLoupeClearOfPanel(_ loupe: XCUIElement, panel: XCUIElement, tag: String) {
        var card = panel.frame
        let blocks = ["ph.type.keys", "ph.type.arrows", "ph.type.numpad", "ph.type.field"].map(element).filter { $0.exists && $0.frame.height > 1 }
        if let bottom = blocks.map(\.frame.maxY).max() {
            card.size.height = min(card.height, bottom + 12 - card.minY)
        }
        let overlap = loupe.frame.intersection(card)
        let squeezed = loupe.frame.height <= 97
        XCTAssertTrue(overlap.isNull || overlap.height <= 1 || squeezed, "The loupe covers the panel (\(tag)): \(loupe.frame) / card \(card)")
    }

    private func dismissMenu() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        sleep(1)
    }

    /// Build 36 (`test57`): what lies under a "not hittable" element's
    /// centre, from one snapshot of the app's tree: every element whose
    /// frame holds the point, outermost first, indented by depth. Attached
    /// to the result and printed, so the run names what sits over it.
    private func reportCover(of target: XCUIElement, tag: String) {
        guard target.exists else { return }
        let point = CGPoint(x: target.frame.midX, y: target.frame.midY)
        guard point.x.isFinite, point.y.isFinite, let root = try? app.snapshot() else { return }
        var lines: [String] = []
        func visit(_ node: XCUIElementSnapshot, depth: Int) {
            if node.frame.contains(point) {
                let pad = String(repeating: "  ", count: depth)
                lines.append("\(pad)type \(node.elementType.rawValue) id \"\(node.identifier)\" label \"\(node.label)\" frame \(node.frame)")
            }
            for child in node.children { visit(child, depth: depth + 1) }
        }
        visit(root, depth: 0)
        let text = lines.joined(separator: "\n")
        XCTContext.runActivity(named: "Elements at \(tag)'s centre \(point)") { activity in
            let attachment = XCTAttachment(string: text)
            attachment.name = "cover-\(slug(tag))"
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
        print("PH_QA COVER \(tag) at \(point):\n\(text)")
    }

    /// Build 39 (VG-003): the layering guard. Hit testing can't be
    /// checked in Core, so the walks check it here: at `target`'s centre,
    /// the topmost element of the app's accessibility tree (the last one in
    /// a depth-first walk whose frame holds the point; later siblings are
    /// drawn above earlier ones) must be `target` or inside it. A layer
    /// drawn over the control (a badge layer, a full-window host, a glass
    /// shape in an overlay) fails it and is named, with the cover list.
    /// Rule: `07-Polish-Spec.md`, "Layering over controls".
    @discardableResult
    private func assertTopmost(_ target: XCUIElement, tag: String) -> Bool {
        guard target.exists else {
            XCTFail("\(tag) isn't there to check what's above it")
            return false
        }
        let frame = target.frame
        let point = CGPoint(x: frame.midX, y: frame.midY)
        guard point.x.isFinite, point.y.isFinite, let root = try? app.snapshot() else {
            XCTFail("\(tag): no frame or tree to check what's above it (\(frame))")
            return false
        }
        let id = target.identifier
        var topmost: (node: XCUIElementSnapshot, insideTarget: Bool)?
        func isTarget(_ node: XCUIElementSnapshot) -> Bool {
            node.identifier == id && abs(node.frame.minX - frame.minX) < 1 && abs(node.frame.minY - frame.minY) < 1
                && abs(node.frame.width - frame.width) < 1 && abs(node.frame.height - frame.height) < 1
        }
        func visit(_ node: XCUIElementSnapshot, inside: Bool) {
            let inside = inside || isTarget(node)
            // The app and its windows hold every point; they are where the
            // walk starts, not covers.
            let isRoot = node.elementType == .application || node.elementType == .window
            if !isRoot, node.frame.width > 0, node.frame.height > 0, node.frame.contains(point) { topmost = (node, inside) }
            for child in node.children { visit(child, inside: inside) }
        }
        visit(root, inside: false)
        guard let topmost else {
            XCTFail("\(tag): nothing at its centre \(point)")
            return false
        }
        let ok = topmost.insideTarget
        XCTAssertTrue(ok, "\(tag): the topmost element at its centre \(point) is type \(topmost.node.elementType.rawValue) id \"\(topmost.node.identifier)\" label \"\(topmost.node.label)\" frame \(topmost.node.frame), not \(id)")
        if !ok { reportCover(of: target, tag: tag) }
        return ok
    }

    private func slug(_ text: String) -> String {
        String(text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" })
    }

    /// OT-17: the three source chips have one face: their fill, sampled
    /// just inside each end (clear of icon and label), matches within a
    /// few levels, and so does the label's colour band (the darkest or
    /// lightest pixel across the chip's middle line).
    private func checkChipsLookAlike(_ chips: [XCUIElement], tag: String, fillChips: Int? = nil) {
        let shot = XCUIScreen.main.screenshot()
        var fills: [(r: Int, g: Int, b: Int)] = []
        for chip in chips.prefix(fillChips ?? chips.count) {
            let f = chip.frame
            for x in [f.minX + 5, f.maxX - 5] {
                if let colour = pixel(at: CGPoint(x: x, y: f.midY), in: shot) { fills.append(colour) }
            }
        }
        guard let first = fills.first else { return }
        for colour in fills {
            let diff = max(abs(colour.r - first.r), abs(colour.g - first.g), abs(colour.b - first.b))
            XCTAssertLessThanOrEqual(diff, 12, "Source chips share one fill (\(tag)): \(fills)")
        }
        // No accent text: a chip whose ink is blue (b ≫ r) is the odd one.
        for chip in chips {
            let f = chip.frame
            var bluest = 0
            for step in stride(from: f.minX + 12, through: f.maxX - 12, by: 2) {
                if let colour = pixel(at: CGPoint(x: step, y: f.midY), in: shot) { bluest = max(bluest, colour.b - colour.r) }
            }
            XCTAssertLessThan(bluest, 90, "\(chip.identifier): icon and label in ink, not accent (\(tag))")
        }
    }

    /// The colour at `point` (points, in the app's orientation) in a
    /// screenshot, 0–255 per channel.
    private func pixel(at point: CGPoint, in shot: XCUIScreenshot) -> (r: Int, g: Int, b: Int)? {
        let image = shot.image
        guard point.x >= 0, point.y >= 0, point.x < image.size.width, point.y < image.size.height else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let one = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
            image.draw(at: CGPoint(x: -point.x, y: -point.y))
        }
        guard let cg = one.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }

    private func snap(_ name: String) {
        shot += 1
        let screenshot = XCUIScreen.main.screenshot()
        let fileName = String(format: "%02d-%@", shot, slug(String(name.prefix(60))))
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = fileName
        attachment.lifetime = .keepAlways
        add(attachment)

        let env = ProcessInfo.processInfo.environment
        guard let root = env["PH_QA_OUT"], !root.isEmpty else { return }
        let device = slug(env["SIMULATOR_DEVICE_NAME"] ?? "device")
        let tag = env["PH_QA_TAG"].map { "-\($0)" } ?? ""
        let testName = folder(forTest: self.name)
        let dir = URL(fileURLWithPath: root)
            .appendingPathComponent("\(device)\(tag)")
            .appendingPathComponent(testName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent("\(fileName).png"))
    }

    /// "-[PixelHandUITests test05_Deck]" → "test05_Deck".
    private func folder(forTest full: String) -> String {
        let last = full.split(separator: " ").last.map(String.init) ?? full
        return last.trimmingCharacters(in: CharacterSet(charactersIn: "[]-"))
    }
}
