//
//  DesignAuditTokenTests.swift
//  PixelHandCoreTests
//
//  The navy tokens the design audit (build 35) lifted out of hard-coded
//  colours: they keep their old values and read on every navy surface.
//

import Testing
@testable import PixelHandCore

@Suite("Design audit tokens")
struct DesignAuditTokenTests {

    private let navy: [RGBColor] = [
        PaletteTokens.Brand.screen,
        PaletteTokens.Brand.screenRaised,
        PaletteTokens.Brand.screenLift,
    ]

    @Test("Mist, amber and amber ink read as text on every navy surface")
    func readOnNavy() {
        for token in [PaletteTokens.Brand.mist, PaletteTokens.Brand.amber, PaletteTokens.Brand.amberInk] {
            for surface in navy {
                let ratio = RGBColor.contrast(token, surface)
                #expect(ratio >= 4.5, "\(token) on \(surface): \(ratio)")
            }
        }
    }

    @Test("Amber is the dark appearance's warning colour")
    func amberMatchesWarning() {
        #expect(PaletteTokens.warning.swatch(dark: true).color == PaletteTokens.Brand.amber)
    }

    @Test("The lifted tokens keep the values the views hard-coded (within one step)")
    func valuesUnchanged() {
        func close(_ a: RGBColor, _ r: Double, _ g: Double, _ b: Double) -> Bool {
            abs(a.red - r) <= 1.0 / 255 && abs(a.green - g) <= 1.0 / 255 && abs(a.blue - b) <= 1.0 / 255
        }
        #expect(close(PaletteTokens.Brand.mist, 0.81, 0.88, 1))
        #expect(close(PaletteTokens.Brand.amber, 1, 0.71, 0.28))
        #expect(close(PaletteTokens.Brand.amberInk, 1, 0.84, 0.6))
    }
}
