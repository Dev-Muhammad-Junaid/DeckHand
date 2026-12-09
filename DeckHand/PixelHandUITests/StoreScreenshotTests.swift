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
//  Run on the iPhone 6.9" and iPad 13" simulators (status bar overridden
//  first, see Screenshots.md):
//
//    TEST_RUNNER_PH_STORE_OUT=~/Developer/DeckHand-review-notes/store-screenshots \
//    xcodebuild test -project DeckHand.xcodeproj -scheme DeckHandiOS \
//      -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
//      -only-testing:PixelHandUITests/StoreScreenshotTests
//
//  Each shot is attached to the .xcresult, and with PH_STORE_OUT set it is
//  also written as `<device>/<NN>-<name>-<orientation>.png`. A step that
//  can't be reached is recorded as `missing-<id>` and fails the test, so a
//  changed identifier shows up instead of a wrong picture.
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

    /// 1. The trackpad with the Mac's screen. iPad: landscape, the whole
    ///    shell (Macs, screen over the pad, the Deck's Now column).
    func testStore01_TrackpadAndScreen() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        if !isPad { tap("ph.tab.pointer") }
        settle()
        shot("01-trackpad")
    }

    /// 2. The Screen: the mirror with the picture pointer.
    func testStore02_Screen() {
        launch(orientation: .portrait)
        if element("ph.tab.screen").waitForExistence(timeout: 3) { tap("ph.tab.screen") }
        settle()
        shot("02-screen")
    }

    /// 3. The Deck's Now page: the front app's essentials and habits.
    func testStore03_Now() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        openDeck(tab: "ph.deck.tab.now")
        settle()
        shot("03-now")
    }

    /// 4. The Deck's pages: the front app's page and its Action.
    func testStore04_DeckPages() {
        launch(orientation: .portrait)
        openDeck(tab: "ph.deck.tab.pages")
        settle()
        shot("04-deck-pages")
    }

    /// 5. The Type panel.
    func testStore05_TypePanel() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        tap("ph.dock.keyboard")
        _ = element("ph.type.panel").waitForExistence(timeout: 3)
        settle()
        shot("05-type-panel")
    }

    /// 6. The ⌘K palette: type part of a command and run it.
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

    /// 7. All your Macs: the Macs list (iPad sidebar, iPhone sheet).
    func testStore07_Macs() {
        launch(orientation: isPad ? .landscapeLeft : .portrait)
        tap("ph.header.macPill")
        settle()
        shot("07-macs")
    }

    /// 8. iPad only: portrait, Screen over the pad beside the Deck.
    func testStore08_PadPortrait() throws {
        try XCTSkipUnless(isPad, "iPad only")
        launch(orientation: .portrait)
        settle()
        shot("08-portrait")
    }

    // MARK: - Subscription review screenshot

    /// The paywall on the free plan, for each subscription's review
    /// screenshot in App Store Connect (`Subscription.md` §4). Needs the
    /// scheme's StoreKit configuration so the prices load.
    func testStorePaywall() {
        launch(orientation: .portrait, extraArguments: ["-storeDemo.paywall", "YES", "-store.developerUnlock", "NO"])
        XCTAssertTrue(element("ph.paywall.subscribe").waitForExistence(timeout: 10), "The paywall's purchase button (ph.paywall.subscribe)")
        settle(3)
        shot("paywall")
    }

    // MARK: - Helpers

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func launch(orientation: UIDeviceOrientation, extraArguments: [String] = []) {
        XCUIDevice.shared.orientation = orientation
        app = XCUIApplication()
        app.launchEnvironment["PH_DEMO_STORE"] = "1"
        app.launchArguments += [
            "-settings.hasCompletedOnboarding", "YES",
            "-settings.appearance", "light",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            "-qa.resetTypePanelPlace", "YES",
        ] + extraArguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCUIDevice.shared.orientation = orientation
        settle()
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
                element(id).tap()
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

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String) {
        let el = element(id)
        guard el.waitForExistence(timeout: 5), el.isHittable else {
            shot("missing-\(id)")
            XCTFail("Couldn't reach \(id) for the store screenshot")
            return
        }
        el.tap()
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
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent("\(fileName).png"))
    }
}
