//
//  PickerCardCopy.swift
//  PixelHandCore
//
//  The status line on a Mac's card in the picker. VG-052 (build 37): an
//  unpaired Mac looked like a ready one ("Nearby", mint dot, chevron);
//  now its card says it needs pairing and what a tap does. A Mac on the
//  same iCloud account is recognised without a code, so it isn't asked to
//  pair.
//

public enum PickerCardCopy {
    public static func statusLine(isPaired: Bool, isNearby: Bool, isSameICloud: Bool) -> String {
        let place = isNearby ? "Nearby" : "Remote"
        if isPaired { return "Paired · \(place)" }
        if isSameICloud { return place }
        return "Not paired · tap to pair · \(place)"
    }
}
