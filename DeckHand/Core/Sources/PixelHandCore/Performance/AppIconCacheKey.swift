//
//  AppIconCacheKey.swift
//  PixelHandCore – Performance
//
//  The key the remote caches a decoded app icon under (perf lane). Icons
//  arrive as PNG or HEIC bytes in the Mac's app list; the views decoded
//  them with `UIImage(data:)` inside `body`, again on every redraw of the
//  dock, the strip, the Deck and the app switcher. The cache decodes each
//  icon once. The key changes when the icon's bytes do (a new list after
//  an app update), without hashing whole icons on every lookup: the
//  bundle ID, the byte count and a hash of the first and last 64 bytes
//  (a PNG's or HEIC's header, and the end of its compressed data).
//

import Foundation

public enum AppIconCacheKey {
    /// Bytes hashed at each end.
    public static let sampledBytes = 64

    public static func make(bundleID: String, data: Data) -> String {
        let head = data.prefix(sampledBytes)
        let tail = data.count > sampledBytes ? data.suffix(sampledBytes) : Data()
        var hash: UInt32 = 2_166_136_261
        for byte in head { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        for byte in tail { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return "\(bundleID)|\(data.count)|\(String(hash, radix: 16))"
    }
}
