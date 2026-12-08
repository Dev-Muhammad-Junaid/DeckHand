//
//  GestureCopy.swift
//  PixelHandCore
//
//  One set of words for the trackpad's gestures (VG-019, build 37):
//  onboarding, the pad's first-use hint and Settings used to disagree
//  ("switch desktops" against "sideways for Spaces"; "Tap, then hold to
//  drag" against "rest a finger until it buzzes"). Everything now says
//  "desktops" for Spaces and describes the drag the pad implements.
//

public enum GestureCopy {
    /// The word for Mission Control Spaces everywhere in the app.
    public static let desktopsWord = "desktops"

    /// Onboarding's trackpad bullet.
    public static let threeFingerBullet = "Three fingers sideways to switch desktops"
    /// Onboarding's drag bullet.
    public static let dragBullet = "Rest a finger until it buzzes to drag"
    /// The pad's first-use hint.
    public static let threeFingerHint = "Three fingers: swipe up for Mission Control, sideways to switch desktops."
    /// The pad's first-use hint.
    public static let dragHint = "Rest a finger until it buzzes, then move to drag."
    /// Settings › Mac gestures.
    public static let threeFingerSettings = "Three fingers: up for Mission Control, down for App Exposé, sideways to switch desktops."
    /// Settings › Pointer footer.
    public static let dragSettings = "To drag, rest a finger until it buzzes, then move; put a second finger down to lock the drag, and tap to drop."
    /// Settings › Several Macs › Swipe between Macs. The switch only acts
    /// with two or more Macs in reach (`MacRoster.swipeSwitchesMacs`).
    public static let swipeBetweenMacs = "With two or more Macs in reach, three fingers left or right switch Macs. With one, they switch desktops."

    /// Every gesture line, for the consistency test.
    public static let all: [String] = [
        threeFingerBullet, dragBullet, threeFingerHint, dragHint,
        threeFingerSettings, dragSettings, swipeBetweenMacs,
    ]
}

/// Where the Mac app comes from, and what onboarding shares to get it
/// there (VG-025): AirDrop or Messages to yourself, or Copy.
public enum MacAppLink {
    public static let urlString = "https://pixelhand.app/mac"
    /// Shown on the page.
    public static let shortText = "pixelhand.app/mac"
    /// The text shared with the link.
    public static let shareMessage = "Pixel Hand for Mac (free): open this on your Mac to install it."
    /// The button on onboarding's last page.
    public static let shareButtonTitle = "Send the link to my Mac"
    public static let copyButtonTitle = "Copy link"
}

/// The loupe's caption (VG-023, build 37): it had no title or hint.
public enum LoupeCopy {
    public static let caption = "Loupe · tap to place the caret, drag to select"
}
