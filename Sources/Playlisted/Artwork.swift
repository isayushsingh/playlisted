//
//  Artwork.swift
//  Playlisted
//
//  Album artwork lookup and colour extraction for theming.
//

import AppKit

/// Album art from Apple's public iTunes Search API: prefers an exact title + artist match.
func itunesArt(title: String, artist: String, country: String) -> Data? {
    var comps = URLComponents(string: "https://itunes.apple.com/search")!
    comps.queryItems = [URLQueryItem(name: "term", value: "\(title) \(artist)"),
                        URLQueryItem(name: "entity", value: "song"),
                        URLQueryItem(name: "limit", value: "10"),
                        URLQueryItem(name: "country", value: country)]
    guard let url = comps.url,
          let obj = httpGetJSON(url) as? [String: Any],
          let results = obj["results"] as? [[String: Any]], !results.isEmpty else { return nil }
    let ak = artistKeys(artist), tk = titleKey(title)
    func artistOK(_ r: [String: Any]) -> Bool {
        ak.isEmpty || !artistKeys(r["artistName"] as? String ?? "").isDisjoint(with: ak)
    }
    let pick = results.first { titleKey($0["trackName"] as? String ?? "") == tk && artistOK($0) }
        ?? results.first { artistOK($0) }
    guard let s = pick?["artworkUrl100"] as? String,
          let big = URL(string: s.replacingOccurrences(of: "100x100bb", with: "1000x1000bb")) else { return nil }
    return httpGet(big)
}

/// The current track's artwork as stored in Music (AppleScript can only hand it over via a file).
func localArt() -> Data? {
    let path = NSTemporaryDirectory() + "playlisted-art-\(UUID().uuidString)"
    defer { try? FileManager.default.removeItem(atPath: path) }
    let script = """
    tell application "Music"
        set d to raw data of artwork 1 of current track
    end tell
    set f to open for access (POSIX file \(asLiteral(path))) with write permission
    try
        set eof f to 0
        write d to f
    end try
    close access f
    return "ok"
    """
    guard osa(script).ok else { return nil }
    return try? Data(contentsOf: URL(fileURLWithPath: path))
}

/// A stable hue for a string (FNV-1a hash), used to colour songs without artwork.
func hueFor(_ s: String) -> Double {
    var x: UInt32 = 2166136261
    for u in s.unicodeScalars { x = (x ^ u.value) &* 16777619 }
    return Double(x % 360) / 360
}

// MARK: - Colour from artwork

/// The most vivid colour in the image (sampled at 12×12), or its average if it's nearly grey.
func vibrantColor(_ img: NSImage) -> NSColor? {
    let w = 12, h = 12
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    var best: NSColor?
    var bestScore: CGFloat = -1
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, n: CGFloat = 0
    for x in 0..<w {
        for y in 0..<h {
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            r += c.redComponent; g += c.greenComponent; b += c.blueComponent; n += 1
            var hh: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            c.getHue(&hh, saturation: &s, brightness: &v, alpha: &a)
            let score = v > 0.15 ? s * v : 0
            if score > bestScore { bestScore = score; best = c }
        }
    }
    if bestScore < 0.12, n > 0 { return NSColor(srgbRed: r / n, green: g / n, blue: b / n, alpha: 1) }
    return best
}
