//
//  DiscScene.swift
//  Playlisted
//
//  The full-screen player's 3D scene (SceneKit): CDs printed with the album art, a light or dark
//  studio, and a row that slides left on every new song (earlier songs on the left, the playing
//  one in the middle, a blank disc on the right for "next", which Music doesn't share).
//  Everything here exists only while the full-screen player is open.
//

import AppKit
import SceneKit

// MARK: - Stage

/// Background, studio lighting for reflections, a soft shadow behind the discs, and the camera.
@MainActor
final class DiscStage {
    let scene = SCNScene()
    private let key = SCNNode()
    let camera = SCNNode()

    init(dark: Bool) {
        key.light = SCNLight()
        key.light!.type = .directional
        key.position = SCNVector3(-8, 12, 20)
        key.look(at: SCNVector3(0, 0, 0))
        key.light!.castsShadow = true
        key.light!.shadowMode = .deferred
        key.light!.orthographicScale = 34
        key.light!.shadowRadius = 14
        key.light!.shadowSampleCount = 24
        key.light!.shadowMapSize = CGSize(width: 4096, height: 4096)
        scene.rootNode.addChildNode(key)

        let back = SCNNode(geometry: SCNPlane(width: 300, height: 300))
        back.position.z = -9
        back.geometry!.firstMaterial!.lightingModel = .shadowOnly
        scene.rootNode.addChildNode(back)

        camera.camera = SCNCamera()
        camera.camera!.fieldOfView = 30
        camera.camera!.wantsHDR = true
        camera.camera!.wantsExposureAdaptation = false   // keep the background its real colour
        camera.camera!.bloomThreshold = 0.9
        camera.position = SCNVector3(0, -0.6, 41)
        scene.rootNode.addChildNode(camera)
        apply(dark: dark)
    }

    func apply(dark: Bool) {
        scene.background.contents = DiscStage.background(dark: dark)
        scene.lightingEnvironment.contents = studio(dark: dark)
        scene.lightingEnvironment.intensity = dark ? 0.75 : 1.0
        key.light!.intensity = dark ? 500 : 450
        key.light!.shadowColor = NSColor(white: 0, alpha: dark ? 0.5 : 0.1)
        camera.camera!.bloomIntensity = dark ? 0.2 : 0.05
    }

    static func background(dark: Bool) -> NSColor { dark ? NSColor(white: 0.04, alpha: 1) : NSColor(white: 0.94, alpha: 1) }
}

/// An equirectangular "photo studio": a gradient with a few soft boxes for the discs to reflect.
private func studio(dark: Bool) -> NSImage {
    let W = 1024, H = 512
    return NSImage(size: NSSize(width: W, height: H), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let top = dark ? NSColor(white: 0.10, alpha: 1) : NSColor(white: 0.78, alpha: 1)
        let bot = dark ? NSColor(white: 0.02, alpha: 1) : NSColor(white: 0.55, alpha: 1)
        let g = CGGradient(colorsSpace: nil, colors: [bot.cgColor, top.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: H), options: [])
        func box(_ r: CGRect, _ a: CGFloat) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 40, color: NSColor(white: 1, alpha: a).cgColor)
            ctx.setFillColor(NSColor(white: 1, alpha: a).cgColor)
            ctx.fill(r)
            ctx.restoreGState()
        }
        box(CGRect(x: 0, y: 360, width: W, height: 26), 0.55)
        box(CGRect(x: 380, y: 330, width: 260, height: 120), 1)
        box(CGRect(x: 120, y: 230, width: 60, height: 200), 0.9)
        box(CGRect(x: 800, y: 280, width: 110, height: 90), 0.8)
        return true
    }
}

// MARK: - Materials

/// Soft rainbow on the silver parts: colour spokes around the centre that shift with the angle.
private let pearl = """
#pragma arguments
float iri;
#pragma body
float3 nn = normalize(_surface.normal);
float3 vv = normalize(_surface.view);
float ndv = clamp(dot(nn, vv), 0.0, 1.0);
float2 p = _surface.diffuseTexcoord - float2(0.5, 0.5);
float t = atan2(p.y, p.x) * 3.0 + ndv * 12.0 + length(p) * 10.0;
float3 rb = pow(0.5 + 0.5 * cos(6.2831 * (float3(0.0, 0.33, 0.67) + t / 6.2831)), float3(1.8));
float fres = pow(1.0 - ndv, 2.0);
_surface.diffuse.rgb = mix(_surface.diffuse.rgb, rb, clamp(iri * (0.5 + 1.5 * fres), 0.0, 1.0));
"""

private func flat(_ w: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: 4, height: 4), flipped: false) { r in
        NSColor(white: w, alpha: 1).setFill(); r.fill(); return true
    }
}

private func pbr(_ diffuse: Any, metal: CGFloat, rough: CGFloat, coat: CGFloat = 0, iri: CGFloat = 0) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .physicallyBased
    m.diffuse.contents = diffuse
    m.metalness.contents = metal
    m.roughness.contents = rough
    m.clearCoat.contents = coat
    m.clearCoatRoughness.contents = 0.03
    m.isDoubleSided = true
    if iri > 0 { m.shaderModifiers = [.surface: pearl]; m.setValue(iri, forKey: "iri") }
    return m
}

/// Printed label: matte ink with only a faint, soft sheen (so blacks stay black), the print
/// slightly embossed (art as a height map).
private func printed(_ art: NSImage) -> SCNMaterial {
    let m = pbr(art, metal: 0, rough: 0.92, coat: 0.08)
    m.clearCoatRoughness.contents = 0.5
    m.specular.contents = NSColor(white: 0.2, alpha: 1)
    m.normal.contents = art
    m.normal.intensity = 0.35
    return m
}

/// An unprinted disc: silver with a faint shimmer.
private func blankLabel() -> SCNMaterial { pbr(flat(0.86), metal: 0.85, rough: 0.2, iri: 0.12) }

// MARK: - Geometry

/// A flat ring facing up with planar UVs, so an image covers the whole disc.
private func ring(inner: CGFloat, outer: CGFloat, y: CGFloat, uvR: CGFloat, seg: Int = 160) -> SCNGeometry {
    var v: [SCNVector3] = [], n: [SCNVector3] = [], t: [CGPoint] = [], idx: [Int32] = []
    for i in 0...seg {
        let a = CGFloat(i) / CGFloat(seg) * 2 * .pi
        for r in [inner, outer] {
            let x = cos(a) * r, z = sin(a) * r
            v.append(SCNVector3(x, y, z)); n.append(SCNVector3(0, 1, 0))
            t.append(CGPoint(x: 0.5 + x / (2 * uvR), y: 0.5 + z / (2 * uvR)))
        }
        if i < seg {
            let b = Int32(i * 2)
            idx += [b, b + 2, b + 1, b + 1, b + 2, b + 3]
        }
    }
    return SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n), SCNGeometrySource(textureCoordinates: t)],
                       elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
}

/// A ring extruded with rounded edges, lying flat, face up.
private func bevelRing(inner: CGFloat, outer: CGFloat, depth: CGFloat, chamfer: CGFloat) -> SCNNode {
    let path = NSBezierPath(ovalIn: NSRect(x: -outer, y: -outer, width: outer * 2, height: outer * 2))
    path.append(NSBezierPath(ovalIn: NSRect(x: -inner, y: -inner, width: inner * 2, height: inner * 2)))
    path.windingRule = .evenOdd
    path.flatness = 0.004
    let shape = SCNShape(path: path, extrusionDepth: depth)
    shape.chamferRadius = chamfer
    shape.chamferMode = .both
    let n = SCNNode(geometry: shape)
    n.eulerAngles.x = -.pi / 2
    return n
}

// MARK: - One disc

/// A 120 mm CD at radius 6, a bit thicker than real for depth.
@MainActor
final class DiscNode {
    let slot = SCNNode()       // position / scale / opacity in the row
    let spin = SCNNode()       // turns around the disc's own axis
    private let label: SCNNode
    private(set) var art: NSImage?

    init() {
        let R: CGFloat = 6, H: CGFloat = 0.22, top = H / 2 + 0.003
        let body = bevelRing(inner: 1.7, outer: R, depth: H, chamfer: 0.07)
        body.geometry!.firstMaterial = pbr(NSColor(white: 0.82, alpha: 1), metal: 0.9, rough: 0.16)
        spin.addChildNode(body)
        label = SCNNode(geometry: ring(inner: 2.15, outer: R - 0.14, y: top, uvR: R - 0.14))
        label.geometry!.firstMaterial = blankLabel()
        spin.addChildNode(label)
        let band = SCNNode(geometry: ring(inner: 1.7, outer: 2.15, y: top, uvR: R))
        band.geometry!.firstMaterial = pbr(flat(0.85), metal: 1, rough: 0.1, iri: 0.28)
        spin.addChildNode(band)
        let lip = SCNNode(geometry: ring(inner: R - 0.14, outer: R - 0.05, y: top, uvR: R))
        lip.geometry!.firstMaterial = pbr(flat(0.85), metal: 1, rough: 0.1, iri: 0.3)
        spin.addChildNode(lip)
        let hub = bevelRing(inner: 0.75, outer: 1.7, depth: H * 0.85, chamfer: 0.05)
        let hm = pbr(NSColor(white: 0.85, alpha: 0.22), metal: 0, rough: 0.05, coat: 0.3)
        hm.transparencyMode = .dualLayer
        hub.geometry!.firstMaterial = hm
        spin.addChildNode(hub)
        let stack = SCNNode(geometry: SCNTorus(ringRadius: 1.24, pipeRadius: 0.055))
        stack.position.y = H * 0.42
        stack.scale = SCNVector3(1, 0.7, 1)
        let sm = pbr(NSColor(white: 0.9, alpha: 0.5), metal: 0, rough: 0.05, coat: 0.6)
        sm.transparencyMode = .dualLayer
        stack.geometry!.firstMaterial = sm
        spin.addChildNode(stack)

        spin.eulerAngles.y = CGFloat.random(in: 0...(2 * .pi))
        let tilt = SCNNode()   // leaning back and turned a little, like a disc tossed on a table
        tilt.eulerAngles = SCNVector3(CGFloat.pi / 2 - 0.62, -0.3, 0.2)
        tilt.addChildNode(spin)
        slot.addChildNode(tilt)
    }

    func print(_ image: NSImage?) {
        guard image !== art || image == nil else { return }
        art = image
        label.geometry!.firstMaterial = image.map(printed) ?? blankLabel()
    }
}

/// Artwork for songs without any: a colour from the title and the title in big type.
func discFallbackArt(title: String, artist: String) -> NSImage {
    let S: CGFloat = 1024
    let h = CGFloat(hueFor(title))
    return NSImage(size: NSSize(width: S, height: S), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let a = NSColor(hue: h, saturation: 0.6, brightness: 0.62, alpha: 1)
        let b = NSColor(hue: h, saturation: 0.75, brightness: 0.3, alpha: 1)
        let g = CGGradient(colorsSpace: nil, colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: S), end: CGPoint(x: S, y: 0), options: [])
        let ink = NSColor(hue: h, saturation: 0.25, brightness: 1, alpha: 0.92)
        let words = title.uppercased().split(separator: " ").map(String.init)
        let lines = words.count > 2
            ? [words.prefix(words.count / 2).joined(separator: " "), words.suffix(words.count - words.count / 2).joined(separator: " ")]
            : words
        let size = min(170, 1500 / CGFloat(max(lines.map(\.count).max() ?? 1, 1)))
        let font = NSFont.systemFont(ofSize: size, weight: .black)
        for (i, w) in lines.enumerated() {
            let s = NSAttributedString(string: w, attributes: [.font: font, .foregroundColor: ink, .kern: -size * 0.04])
            s.draw(at: NSPoint(x: (S - s.size().width) / 2, y: 700 - CGFloat(i) * size * 0.9))
        }
        let small = NSAttributedString(string: artist.uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 32, weight: .semibold), .foregroundColor: ink, .kern: 8])
        small.draw(at: NSPoint(x: (S - small.size().width) / 2, y: 170))
        return true
    }
}

// MARK: - History (kept while the app runs and saved between launches: titles and artists only)

struct DiscEntry {
    let id: Int
    let key: String
    let title: String
    let artist: String
    var art: NSImage?
}

struct DiscHistory {
    private(set) var entries: [DiscEntry] = []
    private(set) var cur = -1
    private var nextID = 0
    /// Where the list is saved (tests pass their own).
    var defaults: UserDefaults = .standard
    static let limit = 12
    private static let defaultsKey = "discHistory"

    /// The song now playing. Returns the direction the row moves: 1 = forward (slide left),
    /// -1 = back to the previous disc (slide right), 0 = same song.
    mutating func show(title: String, artist: String, art: NSImage?) -> Int {
        let key = title + "|" + artist
        if cur >= 0, entries[cur].key == key { if let art { entries[cur].art = art }; return 0 }
        var dir = 1
        if cur + 1 < entries.count, entries[cur + 1].key == key {
            cur += 1
        } else if cur >= 1, entries[cur - 1].key == key {
            cur -= 1; dir = -1
        } else {
            entries.removeSubrange((cur + 1)..<entries.count)
            entries.append(DiscEntry(id: nextID, key: key, title: title, artist: artist, art: art))
            nextID += 1
            cur = entries.count - 1
            if entries.count > DiscHistory.limit { entries.removeFirst(); cur -= 1 }
        }
        if let art { entries[cur].art = art }
        save()
        return dir
    }

    mutating func setArt(_ art: NSImage, id: Int) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].art = art
    }

    func save() {
        let list = entries.map { [$0.title, $0.artist] }
        defaults.set(["songs": list, "cur": cur], forKey: DiscHistory.defaultsKey)
    }

    static func load(from defaults: UserDefaults = .standard) -> DiscHistory {
        var h = DiscHistory()
        h.defaults = defaults
        guard let d = defaults.dictionary(forKey: defaultsKey),
              let list = d["songs"] as? [[String]] else { return h }
        for pair in list where pair.count == 2 {
            h.entries.append(DiscEntry(id: h.nextID, key: pair[0] + "|" + pair[1], title: pair[0], artist: pair[1], art: nil))
            h.nextID += 1
        }
        h.cur = min(d["cur"] as? Int ?? h.entries.count - 1, h.entries.count - 1)
        return h
    }
}

// MARK: - The row

@MainActor
final class DiscRow {
    let root = SCNNode()
    init() {
        // The playing disc sits a bit left of centre; the info column is on the right.
        root.position = SCNVector3(-0.6, 0.6, 0)
    }
    private var nodes: [Int: DiscNode] = [:]   // by history entry id
    private(set) var current: DiscNode?
    static let keep = 4                        // past songs on screen

    var playing = true { didSet { current?.spin.isPaused = !playing } }

    /// The history entry whose disc `node` belongs to (any part of it).
    func entryID(for node: SCNNode) -> Int? {
        var n: SCNNode? = node
        while let x = n {
            if let hit = nodes.first(where: { $0.value.slot === x }) { return hit.key }
            n = x.parent
        }
        return nil
    }

    /// Where a disc sits for offset k (0 = playing, -1 = previous, +1 = next); hidden outside.
    private static func scale(_ k: Int) -> CGFloat { k == 0 ? 1 : max(0.6, 0.9 - CGFloat(abs(k) - 1) * 0.08) }
    private static func depth(_ k: Int) -> CGFloat { -CGFloat(abs(k)) * 1.6 }
    /// How big a disc looks: its scale, shrunk again by perspective the further back it sits.
    private static func apparent(_ k: Int) -> CGFloat { scale(k) * 41 / (41 - depth(k)) }

    private static func pose(_ k: Int) -> (SCNVector3, CGFloat, CGFloat) {
        // Step from the playing disc outward, each pair of neighbours spaced by their apparent
        // sizes, so the edges overlap by the same amount all along the row.
        var x: CGFloat = 0
        let dir = k < 0 ? -1 : 1
        var i = 0
        while i != k {
            let a = i, b = i + dir
            x += CGFloat(dir) * 5.2 * (apparent(a) + apparent(b)) * 41 / (41 - (depth(a) + depth(b)) / 2)
            i = b
        }
        let hidden = k > 0 || k < -DiscRow.keep   // nothing right of the playing disc: the info column is there
        return (SCNVector3(x, x * 0.19, depth(k)), scale(k), hidden ? 0 : 1)
    }

    private func place(_ n: DiscNode, _ k: Int) {
        let (p, s, a) = DiscRow.pose(k)
        n.slot.position = p
        n.slot.scale = SCNVector3(s, s, s)
        n.slot.opacity = a
    }

    private func make(at k: Int, hidden: Bool) -> DiscNode {
        let n = DiscNode()
        place(n, k)
        if hidden { n.slot.opacity = 0 }
        root.addChildNode(n.slot)
        return n
    }

    private static func art(_ e: DiscEntry) -> NSImage { e.art ?? discFallbackArt(title: e.title, artist: e.artist) }

    /// Brings the discs in line with the history. `dir` says which side new discs come in from.
    func sync(_ h: DiscHistory, dir: Int, animated: Bool) {
        let es = h.entries
        let lo = max(0, h.cur - DiscRow.keep), hi = h.cur
        var targets: [(DiscNode, Int)] = []
        var gone: [DiscNode] = []

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        let live = Set(es.map(\.id))
        for (id, n) in nodes where !live.contains(id) { gone.append(n); nodes[id] = nil }
        if h.cur >= 0 {
            for i in lo...hi {
                let e = es[i], k = i - h.cur
                if let n = nodes[e.id] {
                    if let a = e.art { n.print(a) } else if n.art == nil { n.print(DiscRow.art(e)) }
                    targets.append((n, k))
                } else {
                    let n = make(at: animated ? k + dir : k, hidden: animated)
                    n.print(DiscRow.art(e))
                    nodes[e.id] = n
                    targets.append((n, k))
                }
            }
        }
        for (id, n) in nodes {
            guard let i = es.firstIndex(where: { $0.id == id }) else { continue }
            if i < lo || i > hi { targets.append((n, i - h.cur)); gone.append(n); nodes[id] = nil }
        }
        SCNTransaction.commit()

        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 1.1 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
        for (n, k) in targets { place(n, k) }
        for n in gone where !targets.contains(where: { $0.0 === n }) { n.slot.opacity = 0 }
        SCNTransaction.completionBlock = { gone.forEach { $0.slot.removeFromParentNode() } }
        SCNTransaction.commit()

        // Only the playing disc turns.
        let now = h.cur >= 0 ? nodes[es[h.cur].id] : nil
        if now !== current {
            current?.spin.removeAction(forKey: "spin")
            current?.spin.isPaused = false
            current = now
            current?.spin.runAction(.repeatForever(.rotateBy(x: 0, y: -.pi * 2, z: 0, duration: 40)), forKey: "spin")
        }
        current?.spin.isPaused = !playing
    }

    /// Re-prints discs whose artwork arrived, without moving anything.
    func refreshArt(_ h: DiscHistory) {
        for e in h.entries { if let a = e.art, let n = nodes[e.id] { n.print(a) } }
    }

    /// Outline of the playing disc in the row's own space (ignoring the mouse tilt), for the
    /// hand-drawn circle: points on a ring just outside the rim, in world coordinates.
    func currentOutline(segments: Int = 64) -> [SCNVector3] {
        guard let tilt = current?.spin.parent else { return [] }
        let r: CGFloat = 6.0
        return (0..<segments).map { i in
            let a = CGFloat(i) / CGFloat(segments) * 2 * .pi
            let p = tilt.convertPosition(SCNVector3(cos(a) * r, 0, sin(a) * r), to: root)
            return SCNVector3(p.x + root.position.x, p.y + root.position.y, p.z + root.position.z)
        }
    }
}
