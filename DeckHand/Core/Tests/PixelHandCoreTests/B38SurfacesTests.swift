//
//  B38SurfacesTests.swift
//  PixelHandCoreTests
//
//  Build 38, lane b38-surfaces: the build 37 visual guide findings in
//  onboarding, Ask, pairing, the picker, the Type panel and the loupe.
//

import Foundation
import Testing
@testable import PixelHandCore

@Suite("b38 VG-001 / VG-050: onboarding pins its buttons and sizes its art")
struct B38OnboardingLayoutTests {
    @Test("iPhone 17 Pro portrait: stacked, full art, one button row")
    func iPhonePortrait() {
        let layout = OnboardingLayout(width: 402, height: 790, accessibilityText: false)
        #expect(layout.arrangement == .stacked)
        #expect(layout.sceneSize == 248)
        #expect(!layout.stacksButtons)
    }

    @Test("AX3 on iPad portrait: the art shrinks and the buttons stack, still pinned")
    func iPadAX3() {
        let layout = OnboardingLayout(width: 834, height: 1150, accessibilityText: true)
        #expect(layout.arrangement == .stacked)
        #expect(layout.sceneSize <= 160 && layout.sceneSize > 0)
        #expect(layout.stacksButtons)
        // The pinned bar holds two button rows.
        #expect(layout.pinnedHeight >= 2 * 50)
    }

    @Test("iPhone 17e landscape: two columns, art fits above the pinned bar")
    func iPhone17eLandscape() {
        let layout = OnboardingLayout(width: 750, height: 369, accessibilityText: false)
        #expect(layout.arrangement == .twoColumns)
        #expect(layout.sceneSize > 0)
        #expect(layout.sceneSize + OnboardingLayout.topBarHeight + layout.pinnedHeight <= 369)
    }

    @Test("AX sizes in short landscape: no art, buttons in one row")
    func shortAX() {
        let layout = OnboardingLayout(width: 750, height: 369, accessibilityText: true)
        #expect(layout.sceneSize == 0)
        #expect(!layout.stacksButtons)
    }

    @Test("iPad Pro 13\" portrait stacks with bigger art; landscape keeps two columns")
    func iPad13() {
        let portrait = OnboardingLayout(width: 1032, height: 1356, accessibilityText: false)
        #expect(portrait.arrangement == .stacked)
        #expect(portrait.sceneSize > 340)
        let landscape = OnboardingLayout(width: 1376, height: 1012, accessibilityText: false)
        #expect(landscape.arrangement == .twoColumns)
    }
}

@Suite("b38 VG-019: one set of gesture words")
struct B38GestureCopyTests {
    @Test("Every gesture line says desktops, never Spaces")
    func desktops() {
        for line in GestureCopy.all {
            #expect(!line.contains("Spaces"), "\(line)")
        }
        #expect(GestureCopy.threeFingerBullet.contains(GestureCopy.desktopsWord))
        #expect(GestureCopy.threeFingerHint.contains(GestureCopy.desktopsWord))
        #expect(GestureCopy.threeFingerSettings.contains(GestureCopy.desktopsWord))
    }

    @Test("Every drag line describes resting a finger until it buzzes")
    func drag() {
        for line in [GestureCopy.dragBullet, GestureCopy.dragHint, GestureCopy.dragSettings] {
            #expect(line.lowercased().contains("rest a finger until it buzzes"), "\(line)")
        }
    }

    @Test("Swipe between Macs says it only switches with two or more Macs")
    func swipeBetweenMacs() {
        #expect(GestureCopy.swipeBetweenMacs.contains("two or more Macs"))
    }

    @Test("The Mac app link is a real https URL")
    func macLink() {
        #expect(URL(string: MacAppLink.urlString)?.scheme == "https")
        #expect(MacAppLink.urlString.hasSuffix(MacAppLink.shortText))
    }
}

@Suite("b38 VG-005 / VG-008: Ask's buttons keep one order and one primary")
struct B38AskActionsTests {
    private func planned(draft: Bool = false) -> AskFlow {
        var flow = AskFlow()
        flow.apply(.submit("open safari"))
        flow.apply(.planReady)
        flow.isDraft = draft
        return flow
    }

    @Test("Plan and result share the order Run · Save as key · Edit · New request")
    func order() {
        var flow = planned()
        #expect(flow.actions == [.run, .saveAsKey, .edit, .newRequest])
        flow.apply(.runStarted)
        flow.apply(.runEnded(succeeded: true))
        #expect(flow.actions == [.runAgain, .saveAsKey, .edit, .newRequest])
    }

    @Test("One primary per state; Stop is never the primary")
    func primary() {
        var flow = planned()
        #expect(flow.primaryAction() == .run)
        #expect(planned(draft: true).primaryAction() == .saveAsKey)
        #expect(flow.primaryAction(droppedPart: true) == .edit)
        flow.apply(.runStarted)
        #expect(flow.primaryAction() == nil)
        flow.apply(.runEnded(succeeded: true))
        #expect(flow.primaryAction() == .newRequest)
    }

    @Test("A dropped part of the request is a warning note; other notes stay quiet")
    func notes() {
        let plan = AskPlan(
            request: "go to apple.comnew tab",
            steps: [.action(.launchApp(bundleID: "com.apple.Safari"))],
            notes: ["Didn’t understand “new tab”.", "From the Action library: Safari · Open a site."],
            source: .parser
        )
        #expect(plan.droppedPart)
        #expect(plan.warningNotes == ["Didn’t understand “new tab”."])
        #expect(plan.infoNotes == ["From the Action library: Safari · Open a site."])
        let clean = AskPlan(request: "x", steps: [], notes: ["Kept the first 8 steps."], source: .parser)
        #expect(!clean.droppedPart)
    }
}

@Suite("b38 VG-007 / VG-006: Ask's plan reads in words")
struct B38AskPlanCopyTests {
    @Test("The answer token reads as words, never {answer}")
    func answerToken() {
        #expect(AskStep.typeText(AskMeStep.answerToken).summary() == "Type your answer")
        #expect(AskStep.typeText("\(AskMeStep.answerToken)\n").summary() == "Type your answer then Return")
        let mixed = AskStep.typeText("Hi \(AskMeStep.answerToken)").summary()
        #expect(!mixed.contains(AskMeStep.answerToken))
        #expect(mixed.contains("your answer"))
        // Plain text is unchanged.
        #expect(AskStep.typeText("hello").summary() == "Type “hello”")
    }

    @Test("Only the question step says it asks; typing its answer says nothing")
    func askMeCaptions() {
        let plan = AskPlan(
            request: "message someone",
            steps: [.ask(prompt: "Which chat?"), .typeText(AskMeStep.answerToken)],
            source: .parser
        )
        #expect(AskStepCaption.caption(at: 0, in: plan) == "Asks you first")
        #expect(AskStepCaption.caption(at: 1, in: plan) == nil)
    }

    @Test("Without questions, only the first step that confirms says Asks first")
    func firstConfirmOnly() {
        let plan = AskPlan(
            request: "type twice",
            steps: [.action(.launchApp(bundleID: "com.apple.TextEdit")), .typeText("a"), .typeText("b")],
            source: .parser
        )
        #expect(AskStepCaption.caption(at: 0, in: plan) == nil)
        #expect(AskStepCaption.caption(at: 1, in: plan) == "Asks first")
        #expect(AskStepCaption.caption(at: 2, in: plan) == nil)
        #expect(AskStepCaption.caption(at: 9, in: plan) == nil)
    }

    @Test("The result line names what ran")
    func doneLine() {
        let one = AskPlan(request: "r", steps: [.typeText("hello")], source: .parser)
        #expect(AskRunSummary.done(plan: one, macName: "Studio") == "Done on Studio: Type “hello”.")
        let three = AskPlan(request: "r", steps: [.typeText("a"), .typeText("b"), .typeText("hello")], source: .parser)
        #expect(AskRunSummary.done(plan: three, macName: "Studio") == "Done on Studio: 3 steps, ending with Type “hello”.")
        let none = AskPlan(request: "r", steps: [], source: .parser)
        #expect(AskRunSummary.done(plan: none, macName: "Studio") == "Done on Studio.")
    }
}

@Suite("b38 VG-026 / VG-052 / VG-055: pairing, picker and Settings copy")
struct B38SurfaceCopyTests {
    @Test("The pairing sheet says where the code is, not that the Mac isn't connected")
    func pairing() {
        let line = PairingSheetLayout.fieldCaption(targetName: "Studio")
        #expect(line.contains("menu bar"))
        #expect(!line.contains("Not connected"))
        #expect(!line.hasPrefix("The code showing"))
    }

    @Test("An unpaired Mac's card says it needs pairing; a paired or same-iCloud one doesn't")
    func picker() {
        #expect(PickerCardCopy.statusLine(isPaired: false, isNearby: true, isSameICloud: false) == "Not paired · tap to pair · Nearby")
        #expect(PickerCardCopy.statusLine(isPaired: true, isNearby: true, isSameICloud: false) == "Paired · Nearby")
        #expect(PickerCardCopy.statusLine(isPaired: false, isNearby: false, isSameICloud: true) == "Remote")
    }

    @Test("Settings names the Now tab, and the loopback link without jargon")
    func settings() {
        #expect(NowPageCopy.learnSubtitle.hasPrefix("The Now tab"))
        #expect(NowPageCopy.learnSubtitle.hasSuffix("."))
        #expect(LinkKind.loopback.displayName == "Local")
    }

    @Test("The loupe has a caption naming tap and drag")
    func loupe() {
        #expect(LoupeCopy.caption.contains("tap"))
        #expect(LoupeCopy.caption.contains("drag"))
    }
}

@Suite("b38 VG-035 / VG-038 / VG-048 / VG-049: Type panel and loupe geometry")
struct B38TypePanelTests {
    @Test("A floating panel opens under the shell header when there's room")
    func headerKeepOut() {
        let geometry = TypePanelGeometry(
            container: PanelRect(x: 0, y: 24, width: 834, height: 1146),
            windowWidth: 834, windowHeight: 1194,
            headerKeepOut: 56
        )
        #expect(geometry.style == .floating)
        #expect(geometry.room.minY == 24 + 56 + TypePanelGeometry.gap)
        let top = geometry.frame(for: TypePanelPlacement(x: 0.5, y: 0), height: 300)
        #expect(top.minY >= 24 + 56)
    }

    @Test("A short room keeps the whole height; a docked panel never keeps the header out")
    func keepOutFallsBack() {
        let short = TypePanelGeometry(
            container: PanelRect(x: 0, y: 24, width: 834, height: 1146),
            windowWidth: 834, windowHeight: 1194,
            keyboardMinY: 300,
            headerKeepOut: 56
        )
        #expect(short.room.minY == 24 + TypePanelGeometry.gap)
        let docked = TypePanelGeometry(
            container: PanelRect(x: 59, y: 0, width: 756, height: 381),
            windowWidth: 874, windowHeight: 402,
            headerKeepOut: 56
        )
        #expect(docked.style == .docked)
        #expect(docked.room.minY == TypePanelGeometry.gap)
    }

    @Test("The numpad shrinks its rows to a short room instead of running past it")
    func numpadFitsShortRoom() {
        let roomy = TypePanelLayout(width: 874, height: 402, keyboard: .none, panelWidth: 740, showsNumpad: true)
        let room = roomy.heightRange.lowerBound - 30
        let short = TypePanelLayout(width: 874, height: 402, keyboard: .none, panelWidth: 740, roomHeight: room, showsNumpad: true)
        #expect(short.panelHeight <= room + 1)
        #expect(short.panelHeight < roomy.panelHeight)
        // Never under the floor.
        let tiny = TypePanelLayout(width: 874, height: 402, keyboard: .none, panelWidth: 740, roomHeight: 80, showsNumpad: true)
        let numpad = try! #require(tiny.grid(.numpad))
        #expect(numpad.rect.height / Double(NumpadKey.rows) >= TypePanelLayout.shortRowFloor - 0.5)
    }

    @Test("Key legends are words, not dot-matrix caps")
    func wordLegends() {
        #expect(TypeKey.remote(.pageUp).wordLegend == "PgUp")
        #expect(TypeKey.remote(.escape).wordLegend == "Esc")
        #expect(TypeKey.function(5).wordLegend == "F5")
        #expect(TypeKey.remote(.up).wordLegend == nil)
    }

    @Test("A crop larger than the display shrinks on both axes, keeping its aspect")
    func loupeKeepsAspect() {
        let tall = LoupeRect(x: 0.2, y: -0.1, width: 0.6, height: 1.2)
        let kept = LoupeLook.inside(tall)
        #expect(abs(kept.height - 1) < 1e-9)
        #expect(abs(kept.width / kept.height - 0.5) < 1e-9)
        #expect(kept.y >= 0 && kept.y + kept.height <= 1 + 1e-9)
        #expect(kept.x >= 0 && kept.x + kept.width <= 1 + 1e-9)
    }
}
