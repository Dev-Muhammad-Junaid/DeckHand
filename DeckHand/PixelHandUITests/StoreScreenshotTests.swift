//
//  StoreScreenshotTests.swift
//  PixelHandUITests
//
//  App Store screenshots (`AppStore/Screenshots.md`). Each `testStoreNN`
//  launches the app in the store demo (`PH_DEMO_STORE=1`, Debug builds
//  only): the sample Mac "Studio", a drawn desktop, sample Deck pages and
//  Now habits, Pro unlocked. No Mac is needed and nothing real is on
//  screen. Light mode, the default text size, English.
//
//  Nine shots, one feature each, the same list on iPhone and iPad:
//  trackpad, Screen, Now, Pages, Type panel (Live, in sync), ⌘K palette,
//  Macs, Send and Inbox, Actions. Every iPad shot sets its own layout
//  preset and column, so no two come out alike whatever an earlier shot
//  left behind.
//
//  Run them with `Scripts/store-screenshots.sh` (erases and boots each
//  simulator, sets the preferences, captures, rotates and copies the
//  upload files), or by hand:
//
//    TEST_RUNNER_PH_STORE_OUT=~/Developer/DeckHand-review-notes/store-screenshots \
//    xcodebuild test -project DeckHand.xcodeproj -scheme DeckHandiOS \
//      -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
//      -only-testing:PixelHandUITests/StoreScreenshotTests
//
//  Each shot is attached to the .xcresult, and with PH_STORE_OUT set it is
//  also written as `<device>/<NN>-<name>-<orientation>.png`, upright: a
//  landscape shot is 2752 × 2064 on the iPad 13", with no orientation tag.
//  A step that can't be reached is recorded as `missing-<id>` and fails
//  the test, so a changed identifier shows up instead of a wrong picture.
//

import XCTest

@MainActor
final class StoreScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - The listing, in order

    /// 1. The trackpad. iPhone: the Pointer with the floating Screen tile.
    ///    iPad: landscape, the Pointer preset with the Deck column folded
    ///    away, so the pad fills the centre beside the Macs sidebar.
    func testStore01_Trackpad() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        if isPad {
            choosePreset("Pointer focus")
            collapseColumn()
        } else {
            tap("ph.tab.pointer")
        }
        settle()
        shot("01-trackpad")
    }

    /// 2. The Screen with the picture pointer. iPhone: the Screen tab.
    ///    iPad: landscape, the Screen preset, Deck column folded away.
    func testStore02_Screen() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        if isPad {
            choosePreset("Screen focus")
            collapseColumn()
        } else {
            tap("ph.tab.screen")
        }
        settle()
        shot("02-screen")
    }

    /// 3. The Deck's Now page: the front app's essentials and habits.
    ///    iPad: landscape, Split, the Deck column open on Now.
    func testStore03_Now() {
        launch(orientation: isPad ? .landscapeLeft : .portrait, hidesScreenTile: !isPad)
        if isPad { choosePreset("Split: screen over trackpad") }
        openDeck(tab: "ph.deck.tab.now")
        settle()
        shot("03-now")
    }

    /// 4. The Deck's pages: Editor's page, its Action, and the suggestions
    ///    from Editor's menus (already read in the demo). iPad: portrait.
    func testStore04_DeckPages() {
        launch(orientation: .portrait, hidesScreenTile: !isPad)
        if isPad { choosePreset("Split: screen over trackpad") }
        openDeck(tab: "ph.deck.tab.pages")
        settle()
        shot("04-deck-pages")
    }

    /// 5. The Type panel in Live, in sync with the sample Mac's field.
    func testStore05_TypePanel() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        if isPad { choosePreset("Split: screen over trackpad") }
        tap("ph.dock.keyboard")
        XCTAssertTrue(element("ph.type.panel").waitForExistence(timeout: 3), "The Type panel (ph.type.panel)")
        ensureLiveMode()
        let badge = element("ph.type.sync")
        if badge.waitForExistence(timeout: 3) {
            let synced = NSPredicate(format: "label == %@", "In sync with the Mac")
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: synced, object: badge)], timeout: 5)
        }
        settle()
        shot("05-type-panel")
    }

    /// 6. The ⌘K palette: type part of a command.
    func testStore06_Palette() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        openAsk()
        let field = element("ph.ask.field")
        XCTAssertTrue(field.waitForExistence(timeout: 3), "Ask's field (ph.ask.field)")
        field.tap()
        field.typeText("layer")
        _ = element("ph.palette").waitForExistence(timeout: 3)
        settle()
        shot("06-palette")
    }

    /// 7. All your Macs: the Macs list. iPad: portrait.
    func testStore07_Macs() {
        launch(orientation: .portrait)
        tap("ph.header.macPill")
        settle()
        shot("07-macs")
    }

    /// 8. Send and Inbox: the Send sheet, with its Send | Inbox switch.
    ///    iPad: landscape, the card over the shell.
    func testStore08_Send() {
        launch(orientation: isPad ? .landscapeLeft : .portrait, hidesScreenTile: !isPad)
        openSend()
        XCTAssertTrue(element("ph.transfer.tab").waitForExistence(timeout: 3), "The Send | Inbox switch (ph.transfer.tab)")
        settle()
        shot("08-send")
    }

    /// 9. Actions: Editor's "Export & Send" key open in the editor, its
    ///    steps listed. iPad: portrait.
    func testStore09_Actions() {
        launch(orientation: .portrait, hidesScreenTile: !isPad)
        if isPad { choosePreset("Split: screen over trackpad") }
        openDeck(tab: "ph.deck.tab.pages")
        tap("ph.deck.edit")
        settle(1)
        let key = app.descendants(matching: .any)
            .matching(identifier: "ph.deck.key")
            .matching(NSPredicate(format: "label CONTAINS %@", "Export & Send"))
            .firstMatch
        guard key.waitForExistence(timeout: 3) else {
            shot("missing-export-send-key")
            XCTFail("Editor's page has no Export & Send key")
            return
        }
        tapElement(key)
        XCTAssertTrue(element("ph.action.step").waitForExistence(timeout: 3), "The Action's steps (ph.action.step)")
        settle()
        shot("09-actions")
    }

    // MARK: - Subscription review screenshot

    /// The paywall on the free plan, for each subscription's review
    /// screenshot in App Store Connect (`Subscription.md` §4). Needs the
    /// scheme's StoreKit configuration so the prices load.
    ///
    /// Two files: `paywall` (the top, as it opens) and `paywall-terms`,
    /// scrolled to the end so the prices, the free trial, the renewal
    /// terms and the Terms of Use and Privacy Policy links are on screen
    /// together. Upload `paywall-terms`: that's what App Review checks.
    func testStorePaywall() {
        launch(orientation: .portrait, extraArguments: ["-storeDemo.paywall", "YES", "-store.developerUnlock", "NO"])
        XCTAssertTrue(element("ph.paywall.subscribe").waitForExistence(timeout: 10), "The paywall's purchase button (ph.paywall.subscribe)")
        settle(3)
        shot("paywall")

        let terms = element("ph.paywall.terms")
        let privacy = element("ph.paywall.privacy")
        for _ in 0..<6 where !(terms.isHittable && privacy.isHittable) {
            app.scrollViews.firstMatch.swipeUp(velocity: .slow)
            settle(1)
        }
        settle(1)
        shot("paywall-terms")
        XCTAssertTrue(terms.isHittable && privacy.isHittable, "The Terms and Privacy links aren't on screen")
        let plans = app.descendants(matching: .any).matching(identifier: "ph.paywall.plan").allElementsBoundByIndex
        XCTAssertFalse(plans.isEmpty, "No plans (ph.paywall.plan)")
        for plan in plans {
            XCTAssertTrue(plan.isHittable, "A plan's price scrolled off: \(plan.label)")
        }
        XCTAssertTrue(element("ph.paywall.subscribe").isHittable, "The purchase button scrolled off")
    }

    // MARK: - Helpers

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// Launches the demo. `hidesScreenTile` turns the mirror off, so the
    /// floating Screen tile doesn't cover the Deck's keys (iPhone).
    private func launch(orientation: UIDeviceOrientation, hidesScreenTile: Bool = false, extraArguments: [String] = []) {
        XCUIDevice.shared.orientation = orientation
        app = XCUIApplication()
        app.launchEnvironment["PH_DEMO_STORE"] = "1"
        app.launchArguments += [
            "-settings.hasCompletedOnboarding", "YES",
            "-settings.appearance", "light",
            "-pixelhand.pointer.coachMarkSeen", "YES",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            "-qa.resetTypePanelPlace", "YES",
        ] + (hidesScreenTile ? ["-storeDemo.screenTile", "NO"] : []) + extraArguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCUIDevice.shared.orientation = orientation
        settle()
    }

    /// iPad: picks a layout preset in the header (Split, Screen, Pointer;
    /// the segments share `ph.header.layout` and differ by label). The
    /// presets are remembered per Mac, so every iPad shot sets its own.
    private func choosePreset(_ label: String) {
        let segment = app.descendants(matching: .any)
            .matching(identifier: "ph.header.layout")
            .matching(NSPredicate(format: "label == %@", label))
            .firstMatch
        guard segment.waitForExistence(timeout: 3) else {
            shot("missing-ph.header.layout")
            XCTFail("No layout preset “\(label)” in the header")
            return
        }
        if !segment.isSelected { tapElement(segment) }
        settle(1)
    }

    /// iPad landscape: folds the Deck column to its edge handle, if open.
    private func collapseColumn() {
        let collapse = element("ph.column.collapse")
        if collapse.waitForExistence(timeout: 2) {
            tapElement(collapse)
            settle(1)
        }
    }

    /// The Deck on its Now or Pages tab: iPhone's Deck tab, or the iPad's
    /// column (opened from its edge or button if it was collapsed).
    private func openDeck(tab: String) {
        let target = element(tab)
        if !target.waitForExistence(timeout: 2), element("ph.tab.deck").exists {
            tap("ph.tab.deck")
        }
        if !target.waitForExistence(timeout: 2) {
            for id in ["ph.edge.right", "ph.column.expand", "ph.column.deck"] where element(id).exists {
                tapElement(element(id))
                if target.waitForExistence(timeout: 2) { break }
            }
        }
        tap(tab)
    }

    private func openAsk() {
        if element("ph.tab.ask").waitForExistence(timeout: 2) {
            tap("ph.tab.ask")
        } else {
            tap("ph.ask")
        }
    }

    /// The header's Send circle, or its More menu's "Send and Inbox" where
    /// the header is folded (iPhone).
    private func openSend() {
        let circle = element("ph.transfer.send")
        if circle.waitForExistence(timeout: 2), circle.isHittable {
            circle.tap()
            return
        }
        tap("ph.header.more")
        let item = app.buttons["Send and Inbox"].firstMatch
        guard item.waitForExistence(timeout: 3) else {
            shot("missing-send-and-inbox")
            XCTFail("Neither the Send circle nor the More menu's Send and Inbox")
            return
        }
        item.tap()
    }

    /// Switches the Type panel to Live when Compose is on.
    private func ensureLiveMode() {
        let toggle = element("ph.type.mode.toggle")
        let live = element("ph.type.mode.live")
        if !live.waitForExistence(timeout: 2) {
            if toggle.exists, (toggle.value as? String) == "Compose" { tapElement(toggle) }
            settle(1)
            return
        }
        if !live.isSelected {
            tapElement(live)
            settle(1)
        }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String) {
        let el = element(id)
        guard el.waitForExistence(timeout: 5) else {
            shot("missing-\(id)")
            XCTFail("Couldn't reach \(id) for the store screenshot")
            return
        }
        tapElement(el)
    }

    /// Taps an element, by its centre when XCTest calls it not hittable
    /// (a glass layer over the tab bar, VG-003, can report that while the
    /// tap itself lands).
    private func tapElement(_ el: XCUIElement) {
        if el.isHittable {
            el.tap()
        } else {
            el.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    /// Lets the 0.16 s surface fade, sheets and the pixel effects finish.
    private func settle(_ seconds: UInt32 = 2) {
        sleep(seconds)
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let orientation = XCUIDevice.shared.orientation.isLandscape ? "landscape" : "portrait"
        let fileName = "\(name)-\(orientation)"
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = fileName
        attachment.lifetime = .keepAlways
        add(attachment)

        let env = ProcessInfo.processInfo.environment
        guard let root = env["PH_STORE_OUT"], !root.isEmpty else { return }
        let device = (env["SIMULATOR_DEVICE_NAME"] ?? "device")
            .lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : "-" }
        let dir = URL(fileURLWithPath: (root as NSString).expandingTildeInPath)
            .appendingPathComponent(String(device))
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Self.uprightPNG(screenshot.image)?.write(to: dir.appendingPathComponent("\(fileName).png"))
    }

    /// The screenshot drawn upright at its own scale: a landscape iPad
    /// shot comes back as portrait pixels with an orientation flag, which
    /// App Store Connect doesn't honour. Drawing applies the flag, so the
    /// PNG has landscape pixels and no orientation tag.
    /// `Scripts/store-screenshots.sh` checks and fixes the files again.
    private static func uprightPNG(_ image: UIImage) -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.pngData { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}
