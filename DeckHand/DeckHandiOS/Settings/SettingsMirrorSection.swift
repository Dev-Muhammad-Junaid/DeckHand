//
//  SettingsMirrorSection.swift
//  DeckHandiOS
//
//  Settings › Screen: sharpness, frame rate, remembered layout,
//  follow cursor, HEVC video (S5), the Mac's sound (S17), Picture in
//  Picture (UX-041, Pro like the mirror). The stream stats switch is a
//  developer tool, so it lives in Diagnostics (DA-040).
//  Split out of SettingsView.swift (PH-010).
//

import SwiftUI

struct SettingsMirrorSection: View {
    @EnvironmentObject private var settings: DeckHandSettings

    var body: some View {
        Section {
            Picker("Sharpness", selection: $settings.mirrorSharpness) {
                ForEach(MirrorSharpness.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
                .accessibilityIdentifier("ph.settings.mirrorSharpness")
            .foregroundStyle(PixelHandTheme.ink)
            Text(settings.mirrorSharpness.detail)
                .font(.footnote)
                .foregroundStyle(PixelHandTheme.ink2)

            SettingBlock("Frame rate") {
                Picker("Frame rate", selection: $settings.mirrorFrameRate) {
                    ForEach(MirrorFrameRate.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                    .accessibilityIdentifier("ph.settings.mirrorFrameRate")
                .settingsChoicePickerStyle()
                .labelsHidden()
            }

            SettingsToggle("Remember size and position", glyph: PixelGlyphs.region, isOn: $settings.rememberMirrorLayout)

            SettingsToggle("Follow the pointer between displays", glyph: PixelGlyphs.displays, isOn: $settings.mirrorFollowsCursor)

            SettingsToggle(
                "Efficient video (HEVC)",
                glyph: PixelGlyphs.screen,
                subtitle: "Off sends still images instead.",
                isOn: $settings.mirrorPrefersHEVC
            )

            SettingsToggle(
                "Play the Mac’s sound",
                glyph: PixelGlyphs.soundOn,
                subtitle: "While the Screen is open, a moment behind.",
                isOn: $settings.mirrorPlaysMacAudio
            )

            if MirrorPiPController.isSupported {
                SettingsToggle(
                    "Keep watching in Picture in Picture",
                    glyph: PixelGlyphs.pictureInPicture,
                    subtitle: "When you leave Pixel Hand with the Screen open.",
                    isOn: $settings.mirrorPiPAutoStart
                )
                .requiresPro(.mirror)
            }

        } header: {
            SettingsSectionHeader("Screen", glyph: PixelGlyphs.screen)
        } footer: {
            // One or two sentences (VQ-053); each switch explains itself.
            Text("Sharpness and frame rate decide how much of your network the Screen uses. If the picture stutters, lower both.")
        }
    }
}
