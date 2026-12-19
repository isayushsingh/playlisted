//
//  ArtStore.swift
//  Playlisted
//
//  Album covers for the window, straight from Music (no network): one per album, read in batches
//  (one AppleScript run per ~24 covers, ~0.2 s each run), shrunk to 160 px and cached in
//  ~/Library/Caches/Playlisted/art so the next launch is instant.
//

import AppKit
import SwiftUI

@MainActor
final class ArtStore: ObservableObject {
    static let shared = ArtStore()

    @Published private(set) var images: [String: NSImage] = [:]
    /// Albums Music has no cover for (don't ask again this session).
    private var missing = Set<String>()
    private var queued: [String: String] = [:]      // album key → a track ID on that album
    private var inFlight = Set<String>()
    private var flushScheduled = false
    /// Tests: never talk to Music; covers come from `preload`.
    var offline = false

    nonisolated static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Playlisted/art", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    nonisolated static func file(_ key: String) -> URL {
        var x: UInt64 = 1469598103934665603
        for b in key.utf8 { x = (x ^ UInt64(b)) &* 1099511628211 }
        return dir.appendingPathComponent(String(x, radix: 16) + ".jpg")
    }

    func preload(_ key: String, _ image: NSImage) { images[key] = image }

    /// Asks for an album's cover; it appears in `images` when ready.
    func request(_ key: String, trackID: String) {
        guard images[key] == nil, !missing.contains(key), !inFlight.contains(key), queued[key] == nil, !offline else { return }
        queued[key] = trackID
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.flush() }
    }

    private func flush() {
        flushScheduled = false
        let batch = Array(queued.prefix(24))
        guard !batch.isEmpty else { return }
        for (k, _) in batch { queued[k] = nil; inFlight.insert(k) }
        DispatchQueue.global(qos: .utility).async {
            var found: [String: NSImage] = [:]
            var ask: [(key: String, id: String, file: URL)] = []
            for (k, id) in batch {
                let f = Self.file(k)
                if let img = NSImage(contentsOf: f) { found[k] = img } else { ask.append((k, id, f)) }
            }
            if !ask.isEmpty, musicRunning() {
                let raw = ask.map { ($0.id, $0.file.path + ".raw") }
                _ = osa(artBatchScript(raw))
                for a in ask {
                    let rawURL = URL(fileURLWithPath: a.file.path + ".raw")
                    defer { try? FileManager.default.removeItem(at: rawURL) }
                    guard let img = NSImage(contentsOf: rawURL), let small = shrink(img, to: 160) else { continue }
                    if let jpg = small.jpegData { try? jpg.write(to: a.file) }
                    found[a.key] = small
                }
            }
            DispatchQueue.main.async {
                for (k, _) in batch {
                    self.inFlight.remove(k)
                    if let img = found[k] { self.images[k] = img } else { self.missing.insert(k) }
                }
                if !self.queued.isEmpty { self.flush() }
            }
        }
    }
}

/// Writes each track's first artwork to its path (skips tracks without one). Read-only for Music.
func artBatchScript(_ items: [(id: String, path: String)]) -> String {
    let list = "{" + items.map { "{\(asLiteral($0.id)), \(asLiteral($0.path))}" }.joined(separator: ", ") + "}"
    return """
    repeat with pair in \(list)
        try
            set d to missing value
            tell application "Music"
                set t to (first track of library playlist 1 whose persistent ID is (item 1 of pair))
                if (count of artworks of t) > 0 then set d to raw data of artwork 1 of t
            end tell
            if d is not missing value then
                set f to open for access (POSIX file (item 2 of pair)) with write permission
                try
                    set eof f to 0
                    write d to f
                end try
                close access f
            end if
        end try
    end repeat
    return "ok"
    """
}

func shrink(_ img: NSImage, to side: CGFloat) -> NSImage? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    img.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    let out = NSImage(size: NSSize(width: side, height: side))
    out.addRepresentation(rep)
    return out
}

extension NSImage {
    var jpegData: Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }
}
