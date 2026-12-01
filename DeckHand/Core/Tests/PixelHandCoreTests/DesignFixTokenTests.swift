//
//  DesignFixTokenTests.swift
//  PixelHandCoreTests
//
//  The tokens the da-fixes lane added: the one motion table (DA-016/017),
//  the navy status and hairline tokens (DA-003/004), `onAccent` (DA-005),
//  the rail circle (DA-015), and the copy decisions (DA-031/035).
//

import Testing
@testable import PixelHandCore

@Suite("Design fix tokens")
struct DesignFixTokenTests {

    // MARK: Motion

    @Test("The motion table matches 02 §5 and the owner's panel fade")
    func motionTable() {
        #expect(MotionToken.quick.duration == 0.16)
        #expect(MotionToken.standard.duration == 0.24)
        #expect(MotionToken.spring.duration == 0.4)
        #expect(MotionToken.spring.curve == .spring(bounce: 0.15))
        #expect(MotionToken.hero.duration == 0.8)
        #expect(MotionToken.hero.curve == .spring(bounce: 0))
        #expect((0.15...0.2).contains(MotionToken.panelFade.duration))
        #expect(MotionToken.ambient.duration == LivePixelBreath.period)
    }

    @Test("Reduce Motion turns every token into the 160 ms fade and stops the loop")
    func reduceMotion() {
        for token in MotionToken.allCases {
            #expect(token.reduced(reduceMotion: false) == .token(token))
            let reduced = token.reduced(reduceMotion: true)
            if token == .ambient {
                #expect(reduced == .none)
            } else {
                #expect(reduced == .fade(duration: 0.16))
            }
        }
    }

    @Test("Hand-written timings map to the audit's tokens")
    func literalMapping() {
        #expect(MotionTokens.token(forDuration: 0.12) == .quick)
        #expect(MotionTokens.token(forDuration: 0.16) == .quick)
        #expect(MotionTokens.token(forDuration: 0.18) == .panelFade)
        #expect(MotionTokens.token(forDuration: 0.2) == .panelFade)
        #expect(MotionTokens.token(forDuration: 0.22) == .panelFade)
        #expect(MotionTokens.token(forDuration: 0.25) == .standard)
        #expect(MotionTokens.token(forDuration: 0.3) == .standard)
        #expect(MotionTokens.token(forDuration: 0.38, isSpring: true) == .spring)
        #expect(MotionTokens.token(forDuration: 0.8) == .hero)
    }

    // MARK: Colour

    @Test("Navy status and hairline tokens keep the values the views hard-coded")
    func navyTokens() {
        func close(_ a: RGBColor, _ r: Double, _ g: Double, _ b: Double) -> Bool {
            abs(a.red - r) <= 1.0 / 255 && abs(a.green - g) <= 1.0 / 255 && abs(a.blue - b) <= 1.0 / 255
        }
        #expect(close(PaletteTokens.Brand.statusOff, 0.29, 0.32, 0.44))
        #expect(close(PaletteTokens.Brand.spaceDot, 0.53, 0.63, 1))
        #expect(PaletteTokens.Brand.spaceDotRingOpacity > PaletteTokens.Brand.spaceDotFillOpacity)
        #expect(PaletteTokens.Brand.hairlineOnNavyOpacity == 0.09)
        #expect(PaletteTokens.Brand.plateLitOpacity == 0.18)
        #expect(PaletteTokens.Brand.plateLitOpacity > PaletteTokens.Brand.hairlineOnNavyOpacity)
    }

    @Test("The selected desktop dot's outline reads on navy as a UI part (3:1)")
    func spaceDotOnNavy() {
        let ring = PaletteTokens.Brand.spaceDot.composited(
            opacity: PaletteTokens.Brand.spaceDotRingOpacity, over: PaletteTokens.Brand.screen
        )
        #expect(RGBColor.contrast(ring, PaletteTokens.Brand.screen) >= 3)
    }

    @Test("onAccent is white in both appearances and reads on accent as bold text")
    func onAccent() {
        for dark in [false, true] {
            let text = PaletteTokens.onAccent.swatch(dark: dark)
            let fill = PaletteTokens.accent.swatch(dark: dark)
            #expect(text.color == .white)
            #expect(text.opacity == 1)
            // Segment labels are semibold: WCAG's large-text bar is 3:1.
            // Light is 6.0:1, dark 4.45:1.
            #expect(RGBColor.contrast(text.color, fill.color) >= 3)
        }
        #expect(!PaletteTokens.all.contains(PaletteTokens.onAccent))
    }

    // MARK: Size

    @Test("The rail circle is 62 pt and at least a hit target")
    func railCircle() {
        #expect(CanvasPlan.railCircle == 62)
        #expect(CanvasPlan.railCircle >= 44)
    }

    // MARK: Copy

    @Test("Pro feature names follow the Screen and Deck nouns")
    func proFeatureNames() {
        #expect(SubscriptionCopy.title(.mirror) == "Screen")
        #expect(SubscriptionCopy.title(.decks) == "Deck and Actions")
        #expect(SubscriptionCopy.headline(for: .mirror) == "Screen is part of Pixel Hand Pro")
        // "Live mirror" stays only in the paywall's feature description.
        #expect(SubscriptionCopy.detail(.mirror).contains("live mirror"))
        for feature in ProFeature.allCases {
            #expect(!SubscriptionCopy.title(feature).localizedCaseInsensitiveContains("mirror"))
            #expect(!SubscriptionCopy.title(feature).localizedCaseInsensitiveContains("chip"))
        }
        #expect(!SubscriptionCopy.freePlanDetail.localizedCaseInsensitiveContains("chip"))
        #expect(!SubscriptionCopy.freePlanDetail.localizedCaseInsensitiveContains("mirror"))
        #expect(SubscriptionCopy.freePlanDetail.contains("Deck and Actions"))
    }

    @Test("Apple's Shortcuts app keeps its own name; a key runs a Mac shortcut")
    func shortcutsNouns() {
        #expect(Action.macShortcut(name: "Tidy").summary() == "Run the Mac shortcut “Tidy”")
        #expect(DeckPage(id: "p", title: "", kind: .shortcuts, keys: []).displayTitle() == "Mac shortcuts")
    }
}

@Suite("Hit targets (DA-046)")
struct HitTargetPlanTests {
    @Test("Small visuals grow to 44 pt; large ones don't")
    func outset() {
        #expect(HitTargetPlan.outset(forVisual: 36) == 4)
        #expect(HitTargetPlan.outset(forVisual: 32) == 6)
        #expect(HitTargetPlan.outset(forVisual: 28) == 8)
        #expect(HitTargetPlan.outset(forVisual: 44) == 0)
        #expect(HitTargetPlan.outset(forVisual: 60) == 0)
        #expect(36 + 2 * HitTargetPlan.outset(forVisual: 36) == HitTargetPlan.minimum)
    }

    @Test("Neighbours never overlap: the outset stops at half the gap")
    func gap() {
        #expect(HitTargetPlan.outset(forVisual: 36, gap: 8) == 4)
        #expect(HitTargetPlan.outset(forVisual: 32, gap: 8) == 4)
        #expect(HitTargetPlan.outset(forVisual: 32, gap: 0) == 0)
    }

    @Test("A tap along the page dots picks the slot under it, gaps included")
    func pageDots() {
        // 20 pt dots with a 6 pt gap: 26 pt slots.
        #expect(HitTargetPlan.pageIndex(atX: 0, slotWidth: 26, count: 4) == 0)
        #expect(HitTargetPlan.pageIndex(atX: 25.9, slotWidth: 26, count: 4) == 0)
        #expect(HitTargetPlan.pageIndex(atX: 26, slotWidth: 26, count: 4) == 1)
        #expect(HitTargetPlan.pageIndex(atX: 500, slotWidth: 26, count: 4) == 3)
        #expect(HitTargetPlan.pageIndex(atX: -10, slotWidth: 26, count: 4) == 0)
        #expect(HitTargetPlan.pageIndex(atX: 10, slotWidth: 26, count: 0) == nil)
    }
}

@Suite("Adaptive line limit (DA-041)")
struct AdaptiveLineLimitTests {
    @Test("One line becomes two at the accessibility sizes; nothing changes below them")
    func lines() {
        #expect(AdaptiveLineLimit.lines(1, isAccessibilitySize: false) == 1)
        #expect(AdaptiveLineLimit.lines(1, isAccessibilitySize: true) == 2)
        #expect(AdaptiveLineLimit.lines(2, isAccessibilitySize: true) == 4)
    }
}

@Suite("Send tray label (DA-042)")
struct SendTrayLabelTests {
    @Test("The drag hint drops out at the accessibility sizes")
    func trayLabel() {
        #expect(TransferCopy.trayLabel(isAccessibilitySize: true) == "To send")
        #expect(TransferCopy.trayLabel(isAccessibilitySize: false).hasPrefix("To send · "))
    }
}

@Suite("Shell key commands (DA-047)")
struct ShellKeyCommandTests {
    @Test("No two commands share a chord")
    func unique() {
        let chords = ShellKeyCommand.allCases.map(\.chord)
        #expect(Set(chords).count == chords.count)
    }

    @Test("None collides with the app's or iPadOS's shortcuts")
    func noCollisions() {
        let reserved = Set(ShellKeyCommand.appReserved + ShellKeyCommand.systemReserved)
        for command in ShellKeyCommand.allCases {
            #expect(!reserved.contains(command.chord), "\(command) is \(command.chord)")
        }
    }

    @Test("Every command carries ⌘, and the surfaces are ⌃⌘1–3 in tab order")
    func shape() {
        for command in ShellKeyCommand.allCases {
            #expect(command.chord.modifiers.contains(.command))
            #expect(command.chord.key.count == 1)
        }
        #expect(ShellKeyCommand.pointer.chord.description == "⌃⌘1")
        #expect(ShellKeyCommand.screen.chord.description == "⌃⌘2")
        #expect(ShellKeyCommand.deck.chord.description == "⌃⌘3")
        #expect(ShellKeyCommand.settings.chord.description == "⌘,")
        #expect(ShellKeyCommand.keyboard.title(keyboardShown: true) == "Hide keyboard")
        #expect(ShellKeyCommand.screen.title() == "Screen")
    }
}
