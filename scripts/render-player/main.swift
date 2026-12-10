//
//  Renders player.png and player-light.png (into the folder given as the first argument): the full-screen player with made-up songs
//  and generated covers (never real album art), using the app's own disc scene, with the right-hand
//  column drawn in the same fonts and sizes as the app. Run: scripts/render-player.sh
//

import AppKit
import SceneKit

// MARK: Made-up songs and covers

let palettes: [(NSColor, NSColor, NSColor)] = [
    (NSColor(red: 0.98, green: 0.45, blue: 0.18, alpha: 1), NSColor(red: 0.78, green: 0.12, blue: 0.16, alpha: 1), NSColor(red: 0.35, green: 0.04, blue: 0.06, alpha: 0.9)),
    (NSColor(red: 0.08, green: 0.14, blue: 0.36, alpha: 1), NSColor(red: 0.05, green: 0.08, blue: 0.2, alpha: 1), NSColor(red: 0.82, green: 0.86, blue: 0.3, alpha: 1)),
    (NSColor(red: 0.62, green: 0.6, blue: 0.3, alpha: 1), NSColor(red: 0.42, green: 0.4, blue: 0.16, alpha: 1), NSColor(red: 0.95, green: 0.92, blue: 0.7, alpha: 0.85)),
    (NSColor(red: 0.85, green: 0.86, blue: 0.88, alpha: 1), NSColor(red: 0.62, green: 0.64, blue: 0.68, alpha: 1), NSColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1)),
    (NSColor(red: 0.55, green: 0.2, blue: 0.75, alpha: 1), NSColor(red: 0.95, green: 0.35, blue: 0.55, alpha: 1), NSColor(white: 1, alpha: 0.92)),
    (NSColor(red: 0.1, green: 0.55, blue: 0.5, alpha: 1), NSColor(red: 0.05, green: 0.25, blue: 0.3, alpha: 1), NSColor(red: 1, green: 0.62, blue: 0.3, alpha: 1)),
]

func cover(_ title: String, _ artist: String, _ palette: Int, textOnTop: Bool) -> NSImage {
    let S: CGFloat = 1024
    let (a, b, ink) = palettes[palette % palettes.count]
    return NSImage(size: NSSize(width: S, height: S), flipped: false) { _ in
        let ctx = NSGraphicsContext.current!.cgContext
        let g = CGGradient(colorsSpace: nil, colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: S), end: CGPoint(x: S, y: 0), options: [])
        for (x, y, r, al) in [(300.0, 700.0, 380.0, 0.3), (760.0, 260.0, 300.0, 0.2)] {
            let rg = CGGradient(colorsSpace: nil, colors: [NSColor(white: 1, alpha: al).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(rg, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
        }
        let words = title.uppercased().split(separator: " ").map(String.init)
        let lines = words.count > 2 ? [words.prefix(words.count / 2).joined(separator: " "), words.suffix(words.count - words.count / 2).joined(separator: " ")] : words
        let size = min(170, 1500 / CGFloat(max(lines.map(\.count).max() ?? 1, 1)))
        let font = NSFont.systemFont(ofSize: size, weight: .black)
        for (i, w) in lines.enumerated() {
            let s = NSAttributedString(string: w, attributes: [.font: font, .foregroundColor: ink, .kern: -size * 0.04])
            let y = textOnTop ? 700 - CGFloat(i) * size * 0.9 : 140 + CGFloat(lines.count - 1 - i) * size * 0.9
            s.draw(at: NSPoint(x: (S - s.size().width) / 2, y: y))
        }
        let small = NSAttributedString(string: artist.uppercased(), attributes: [.font: NSFont.systemFont(ofSize: 32, weight: .semibold), .foregroundColor: ink, .kern: 8])
        small.draw(at: NSPoint(x: (S - small.size().width) / 2, y: textOnTop ? 170 : 860))
        return true
    }
}

let songs: [(String, String, Int, Bool)] = [
    ("Ocean Glass", "Harbor Lights", 5, true),
    ("Static Bloom", "Neon Parish", 4, false),
    ("Golden Hour Drive", "Saltwater", 2, true),
    ("Paper Lanterns", "The Velvet Hours", 0, true),
    ("Midnight Static", "Juniper Coast", 1, false),
]

// MARK: Drawing helpers (points, top-left origin)

func serif(_ size: CGFloat) -> NSFont {
    let base = NSFont.systemFont(ofSize: size)
    return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
}

func text(_ s: String, _ font: NSFont, _ color: NSColor, kern: CGFloat = 0) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern])
}

func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSImage {
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight).applying(.init(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
}

func drawCentered(_ img: NSImage, at c: CGPoint) {
    img.draw(in: NSRect(x: c.x - img.size.width / 2, y: c.y - img.size.height / 2, width: img.size.width, height: img.size.height),
             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

/// The app's hand-drawn loop (same maths as LoopShape in DiscScreen.swift).
func loop(_ points: [CGPoint]) -> NSBezierPath {
    let p = NSBezierPath()
    let n = points.count
    let cx = points.map(\.x).reduce(0, +) / CGFloat(n), cy = points.map(\.y).reduce(0, +) / CGFloat(n)
    let turns: CGFloat = 1.13, steps = 220, start = CGFloat(n) * 0.62
    for s in 0...steps {
        let u = CGFloat(s) / CGFloat(steps) * turns
        let f = start + u * CGFloat(n)
        let i = Int(floor(f)) % n, j = (i + 1) % n, t = f - floor(f)
        let q = CGPoint(x: points[i].x + (points[j].x - points[i].x) * t, y: points[i].y + (points[j].y - points[i].y) * t)
        let a = u * 2 * .pi
        let k = 1.07 + 0.018 * sin(a * 2 + 1.3) + 0.012 * sin(a * 5 + 0.4) + 0.045 * u
        let pt = CGPoint(x: cx + (q.x - cx) * k, y: cy + (q.y - cy) * k)
        if s == 0 { p.move(to: pt) } else { p.line(to: pt) }
    }
    return p
}

// MARK: Render

@MainActor
func render(dark: Bool, to path: String) {
    let W: CGFloat = 1440, H: CGFloat = 900, scale: CGFloat = 2
    let ink = dark ? NSColor.white : NSColor(white: 0.07, alpha: 1)

    let stage = DiscStage(dark: dark)
    let row = DiscRow()
    stage.scene.rootNode.addChildNode(row.root)
    var h = DiscHistory()
    h.defaults = UserDefaults(suiteName: "playlisted-render")!
    for (t, a, p, top) in songs { _ = h.show(title: t, artist: a, art: cover(t, a, p, textOnTop: top)) }
    row.sync(h, dir: 0, animated: false)
    // A pleasing turn for each disc (they spin in the app).
    for (i, n) in row.root.childNodes.enumerated() {
        n.childNodes.first?.childNodes.first?.eulerAngles.y = [0.4, 2.2, 1.1, 2.9, 0.15][i % 5]
    }

    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    r.scene = stage.scene
    r.pointOfView = stage.camera
    let shot = r.snapshot(atTime: 0, with: CGSize(width: W * scale, height: H * scale), antialiasingMode: .multisampling4X)
    // Disc outline in screen points (the renderer's viewport is the snapshot size, in pixels).
    let ring = row.currentOutline().map { p -> CGPoint in
        let q = r.projectPoint(p)
        return CGPoint(x: q.x / scale, y: H - q.y / scale)
    }

    let img = NSImage(size: NSSize(width: W, height: H), flipped: true) { _ in
        shot.draw(in: NSRect(x: 0, y: 0, width: W, height: H), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        ink.withAlphaComponent(0.9).setStroke()
        let lp = loop(ring); lp.lineWidth = 2.2; lp.lineCapStyle = .round; lp.lineJoinStyle = .round; lp.stroke()

        // Top-right buttons
        for (i, name) in ["xmark", dark ? "sun.max" : "moon", "quote.bubble.fill"].enumerated() {
            let c = CGPoint(x: W - 48 - 17.5 - CGFloat(i) * 43, y: 52 + 17.5)
            ink.withAlphaComponent(0.07).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - 17.5, y: c.y - 17.5, width: 35, height: 35)).fill()
            drawCentered(symbol(name, 13, .semibold, ink.withAlphaComponent(0.8)), at: c)
        }

        // Right column, vertically centred
        let colW = min(560, max(380, W * 0.24)), x0 = W - max(56, W * 0.06) - colW
        let rows: [(String, [String])] = [("ARTIST", ["Juniper Coast"]), ("ALBUM", ["Night Signals"]),
                                          ("SAVED IN", ["late night drives", "pop that slaps"]),
                                          ("ADDED", ["3 days ago"]), ("UP NEXT", ["Ocean Drive · Saltwater"])]
        let titleSize = colW * 0.105
        let rowsH = rows.reduce(CGFloat(0)) { $0 + 1 + 18 + CGFloat($1.1.count) * 17 + CGFloat($1.1.count - 1) * 3 }
        let total = titleSize * 1.2 + 12 + rowsH + 34 + 70 + 34 + 14 + 16 + 60
        var y = (H - total) / 2

        text("MIDNIGHT STATIC", serif(titleSize), ink, kern: -1).draw(at: NSPoint(x: x0, y: y))
        y += titleSize * 1.2 + 12
        for (label, values) in rows {
            ink.withAlphaComponent(0.3).setFill()
            NSRect(x: x0, y: y, width: colW, height: 1).fill()
            y += 1 + 9
            text(label, .systemFont(ofSize: 9, weight: .semibold), ink.withAlphaComponent(0.55), kern: 1.6).draw(at: NSPoint(x: x0, y: y + 4))
            for v in values {
                let s = text(v, .systemFont(ofSize: 14, weight: .medium), ink)
                s.draw(at: NSPoint(x: x0 + colW - s.size().width, y: y))
                y += 17 + 3
            }
            y += 9 - 3
        }
        y += 34
        text("We were neon in a quiet town", serif(26), ink.withAlphaComponent(0.95), kern: -0.4).draw(at: NSPoint(x: x0, y: y + 18))
        y += 70 + 34

        // Progress with times, then the transport
        let mono = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let t1 = text("1:23", mono, ink.withAlphaComponent(0.55)), t2 = text("-2:11", mono, ink.withAlphaComponent(0.55))
        t1.draw(at: NSPoint(x: x0 + 44 - t1.size().width, y: y))
        t2.draw(at: NSPoint(x: x0 + colW - 44, y: y))
        let bx = x0 + 44 + 14, bw = colW - 2 * (44 + 14), by = y + 6
        ink.withAlphaComponent(0.15).setFill()
        NSBezierPath(roundedRect: NSRect(x: bx, y: by, width: bw, height: 3), xRadius: 1.5, yRadius: 1.5).fill()
        ink.setFill()
        NSBezierPath(roundedRect: NSRect(x: bx, y: by, width: bw * 0.39, height: 3), xRadius: 1.5, yRadius: 1.5).fill()
        y += 14 + 16
        let mid = x0 + colW / 2, cy = y + 30
        drawCentered(symbol("backward.fill", 18, .semibold, ink.withAlphaComponent(0.8)), at: CGPoint(x: mid - 30 - 30 - 20, y: cy))
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: mid - 30, y: cy - 30, width: 60, height: 60)).fill()
        drawCentered(symbol("pause.fill", 22, .bold, dark ? .black : .white), at: CGPoint(x: mid, y: cy))
        drawCentered(symbol("forward.fill", 18, .semibold, ink.withAlphaComponent(0.8)), at: CGPoint(x: mid + 30 + 30 + 20, y: cy))
        return true
    }

    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: W, height: H))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/assets"
MainActor.assumeIsolated {
    render(dark: true, to: out + "/player.png")
    render(dark: false, to: out + "/player-light.png")
}
UserDefaults.standard.removePersistentDomain(forName: "playlisted-render")
