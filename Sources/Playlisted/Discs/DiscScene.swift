//
//  DiscScene.swift
//  Playlisted
//
//  The full-screen player's 3D scene (SceneKit): CDs printed with the album art in clear jewel
//  cases, a light or dark studio, and a row that slides left on every new song (earlier songs fanned
//  out on the left, the playing one in front with its case open and the disc turning).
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
        scene.lightingEnvironment.intensity = dark ? 1.1 : 1.15
        key.light!.intensity = dark ? 500 : 450
        key.light!.shadowColor = NSColor(white: 0, alpha: dark ? 0.22 : 0.08)
        camera.camera!.bloomIntensity = dark ? 0.2 : 0.05
    }

    static func background(dark: Bool) -> NSColor { dark ? NSColor(white: 0.04, alpha: 1) : NSColor(white: 0.94, alpha: 1) }
}

/// An equirectangular "photo studio": a dim room with long, sharp strip lights and two soft
/// boxes, so the clear cases get crisp highlights along their edges.
private func studio(dark: Bool) -> NSImage {
    let W = 2048, H = 1024
    return NSImage(size: NSSize(width: W, height: H), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let top = dark ? NSColor(white: 0.07, alpha: 1) : NSColor(white: 0.8, alpha: 1)
        let bot = dark ? NSColor(white: 0.01, alpha: 1) : NSColor(white: 0.5, alpha: 1)
        let g = CGGradient(colorsSpace: nil, colors: [bot.cgColor, top.cgColor] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: H), options: [])
        func box(_ r: CGRect, _ a: CGFloat, blur: CGFloat) {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: blur, color: NSColor(white: 1, alpha: a).cgColor)
            ctx.setFillColor(NSColor(white: 1, alpha: a).cgColor)
            ctx.fill(r)
            ctx.restoreGState()
        }
        box(CGRect(x: 0, y: 760, width: W, height: 14), 0.9, blur: 6)       // a ring of light high up
        box(CGRect(x: 0, y: 300, width: W, height: 8), 0.5, blur: 4)        // and a low one
        box(CGRect(x: 820, y: 660, width: 400, height: 170), 0.75, blur: 50)  // soft box in front
        for x in [200, 420, 1500, 1760] as [CGFloat] {                      // tall sharp strips
            box(CGRect(x: x, y: 380, width: 22, height: 520), 1, blur: 5)
        }
        box(CGRect(x: 1100, y: 520, width: 160, height: 90), 0.8, blur: 30)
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

// MARK: - Case materials

/// Faint scuffs for the clear lid: a roughness map, mostly mirror-smooth with fine hairlines.
private let scuffs: NSImage = {
    let S = 1024
    var rng = SystemRandomNumberGenerator()
    return NSImage(size: NSSize(width: S, height: S), flipped: false) { r in
        NSColor(white: 0.03, alpha: 1).setFill(); r.fill()
        for _ in 0..<110 {
            let x = CGFloat.random(in: 0...CGFloat(S), using: &rng), y = CGFloat.random(in: 0...CGFloat(S), using: &rng)
            let len = CGFloat.random(in: 8...60, using: &rng), a = CGFloat.random(in: 0...(.pi), using: &rng)
            let p = NSBezierPath()
            p.move(to: NSPoint(x: x, y: y))
            p.curve(to: NSPoint(x: x + cos(a) * len, y: y + sin(a) * len),
                    controlPoint1: NSPoint(x: x + cos(a + 0.3) * len * 0.4, y: y + sin(a + 0.3) * len * 0.4),
                    controlPoint2: NSPoint(x: x + cos(a - 0.2) * len * 0.7, y: y + sin(a - 0.2) * len * 0.7))
            p.lineWidth = CGFloat.random(in: 0.6...1.6, using: &rng)
            NSColor(white: CGFloat.random(in: 0.07...0.16, using: &rng), alpha: 1).setStroke()
            p.stroke()
        }
        return true
    }
}()

/// Clear acrylic: barely tinted, sharp reflections that get stronger toward the edges.
private func acrylic(_ alpha: CGFloat) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .physicallyBased
    m.diffuse.contents = NSColor(white: 0.5, alpha: alpha)
    m.metalness.contents = 0
    m.roughness.contents = scuffs
    m.clearCoat.contents = 1
    m.clearCoatRoughness.contents = 0.01
    m.transparencyMode = .dualLayer
    m.isDoubleSided = true
    return m
}

/// Light caught in the lid: two soft diagonal bands and a bright edge, added on top of whatever is
/// behind (the physically based lid alone is almost invisible against black).
private let sheen: NSImage = {
    let W: CGFloat = 1420, H: CGFloat = 1240
    return NSImage(size: NSSize(width: W, height: H), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        NSColor.black.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
        func band(_ x0: CGFloat, _ width: CGFloat, _ a: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x: W / 2, y: H / 2)
            ctx.rotate(by: -0.62)
            let c = [NSColor(white: 1, alpha: 0).cgColor, NSColor(white: 1, alpha: a).cgColor, NSColor(white: 1, alpha: 0).cgColor]
            let g = CGGradient(colorsSpace: nil, colors: c as CFArray, locations: [0, 0.5, 1])!
            ctx.clip(to: CGRect(x: x0 - width / 2, y: -H, width: width, height: H * 2))
            ctx.drawLinearGradient(g, start: CGPoint(x: x0 - width / 2, y: 0), end: CGPoint(x: x0 + width / 2, y: 0), options: [])
            ctx.restoreGState()
        }
        band(-260, 420, 0.16)
        band(-10, 70, 0.22)
        band(380, 220, 0.08)
        // A thin bright edge all round, strongest along the top and the opening side.
        ctx.setLineWidth(5)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.5).cgColor)
        ctx.stroke(CGRect(x: 6, y: 6, width: W - 12, height: H - 12))
        ctx.setLineWidth(3)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.9).cgColor)
        ctx.strokeLineSegments(between: [CGPoint(x: 10, y: H - 8), CGPoint(x: W - 10, y: H - 8), CGPoint(x: W - 8, y: H - 10), CGPoint(x: W - 8, y: 10)])
        return true
    }
}()

private func sheenLayer(_ strength: CGFloat) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .constant
    m.diffuse.contents = sheen
    m.blendMode = .add
    m.writesToDepthBuffer = false
    m.transparency = strength
    m.isDoubleSided = true
    return m
}

/// The tray: black plastic with a soft gloss.
private func trayPlastic() -> SCNMaterial {
    let m = pbr(NSColor(white: 0.03, alpha: 1), metal: 0, rough: 0.32, coat: 0.5)
    m.clearCoatRoughness.contents = 0.12
    return m
}

/// The spine card: the album's colour, the title and artist running up it.
private func spineCard(title: String, artist: String, art: NSImage?) -> NSImage {
    let W: CGFloat = 1400, H: CGFloat = 120
    let base = art.flatMap(vibrantColor) ?? NSColor(hue: CGFloat(hueFor(title)), saturation: 0.55, brightness: 0.6, alpha: 1)
    let bg = (base.usingColorSpace(.deviceRGB) ?? base).blended(withFraction: 0.45, of: .black) ?? base
    return NSImage(size: NSSize(width: H, height: W), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        bg.setFill(); NSRect(x: 0, y: 0, width: H, height: W).fill()
        for i in 0..<900 {   // paper grain
            let x = CGFloat((i * 7919) % Int(H)), y = CGFloat((i * 104729) % Int(W))
            NSColor(white: i % 2 == 0 ? 1 : 0, alpha: 0.05).setFill()
            NSRect(x: x, y: y, width: 2, height: 2).fill()
        }
        // Reading bottom to top, as on a shelf.
        ctx.translateBy(x: H / 2, y: W / 2)
        ctx.rotate(by: .pi / 2)
        let ink = NSColor(white: 1, alpha: 0.94)
        let a = NSAttributedString(string: artist.uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 44, weight: .heavy), .foregroundColor: ink, .kern: 3])
        let t = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 44, weight: .regular), .foregroundColor: ink.withAlphaComponent(0.8)])
        let maxW = W - 120
        a.draw(at: NSPoint(x: -W / 2 + 60, y: -26))
        let tw = min(t.size().width, maxW - a.size().width - 60)
        t.draw(in: NSRect(x: W / 2 - 60 - tw, y: -26, width: tw, height: 60))
        return true
    }
}

// MARK: - One disc, in its case

/// A round soft glow in one colour, fading to nothing at the edges (an ellipse on the plane).
private func haloMaterial(_ c: NSColor) -> SCNMaterial {
    let px = 256
    let col = c.usingColorSpace(.deviceRGB) ?? c
    let img = NSImage(size: NSSize(width: px, height: px), flipped: false) { r in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
        let cs = CGColorSpaceCreateDeviceRGB()
        let stops: [CGFloat] = [0, 0.4, 0.75, 1]
        // Bright colours (yellow, lime) glow much harder than dark ones (red, blue) at the same
        // alpha, so the glow is evened out by the colour's luminance.
        let lum = 0.2126 * col.redComponent + 0.7152 * col.greenComponent + 0.0722 * col.blueComponent
        let k = min(1, 0.38 / max(lum, 0.05))
        let alphas: [CGFloat] = [0.5 * k, 0.26 * k, 0.07 * k, 0]
        let colors = alphas.map { col.withAlphaComponent($0).cgColor } as CFArray
        let g = CGGradient(colorsSpace: cs, colors: colors, locations: stops)!
        let mid = CGPoint(x: r.midX, y: r.midY)
        ctx.drawRadialGradient(g, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: r.width / 2, options: [])
        return true
    }
    let m = SCNMaterial()
    m.lightingModel = .constant
    m.diffuse.contents = img
    m.writesToDepthBuffer = false
    m.readsFromDepthBuffer = true
    return m
}

/// A CD in a jewel case, in centimetres: case 14.2 × 12.4 × 1, disc radius 6. A black tray with a
/// spine card, the printed disc, and a clear lid hinged on the left.
@MainActor
final class DiscNode {
    let slot = SCNNode()       // position / scale / opacity in the row
    let pose = SCNNode()       // how the case is turned in the row
    private let lift = SCNNode()  // the playing case comes forward
    /// Just under the middle of the tray: where the "Now playing" tag hangs.
    let mark = SCNNode()
    let spin = SCNNode()       // the disc, turning around its own axis
    private let label: SCNNode
    private let hinge = SCNNode()
    private let glint = SCNNode(geometry: SCNPlane(width: 14.2, height: 12.4))
    private let spines: [SCNNode]
    private let booklet = SCNNode(geometry: SCNPlane(width: 12.0, height: 12.0))   // inside the lid, seen when open
    private let halo = SCNNode(geometry: SCNPlane(width: 24, height: 19))         // soft album-coloured light behind
    private(set) var art: NSImage?
    private var title = "", artist = ""
    private(set) var isOpen = false

    static let caseW: CGFloat = 14.2, caseH: CGFloat = 12.4
    /// Where the disc sits in the case (right of the spine).
    static let discCentre = SCNVector3(0.45, 0, 0.27)

    init(dark: Bool = true) {
        defer { setDark(dark) }
        let box = SCNNode()          // the whole case, a little smaller so it lines up like the old discs
        box.scale = SCNVector3(0.74, 0.74, 0.74)
        lift.addChildNode(box)
        mark.position = SCNVector3(DiscNode.discCentre.x, -6.4, 0.3)
        box.addChildNode(mark)
        pose.addChildNode(lift)
        slot.addChildNode(pose)

        // A soft glow in the album's colour behind the playing case (hidden on the others).
        halo.position = SCNVector3(-2.5, 0, -2.2)
        halo.opacity = 0
        halo.castsShadow = false
        halo.renderingOrder = -5
        pose.addChildNode(halo)

        // Tray, a dark well for the disc, and the toothed hub.
        let tray = SCNNode(geometry: SCNBox(width: 14.0, height: 12.2, length: 0.62, chamferRadius: 0.09))
        tray.geometry!.firstMaterial = trayPlastic()
        tray.position.z = -0.12
        box.addChildNode(tray)
        let well = SCNNode(geometry: SCNCylinder(radius: 6.2, height: 0.02))
        well.geometry!.firstMaterial = pbr(NSColor(white: 0.015, alpha: 1), metal: 0, rough: 0.5)
        well.eulerAngles.x = .pi / 2
        well.position = SCNVector3(DiscNode.discCentre.x, 0, 0.2)
        box.addChildNode(well)
        let hub = SCNNode(geometry: SCNCylinder(radius: 0.66, height: 0.36))
        hub.geometry!.firstMaterial = pbr(NSColor(white: 0.06, alpha: 1), metal: 0.2, rough: 0.18, coat: 0.8)
        hub.eulerAngles.x = .pi / 2
        hub.position = SCNVector3(DiscNode.discCentre.x, 0, 0.3)
        box.addChildNode(hub)
        for i in 0..<12 {
            let a = CGFloat(i) / 12 * 2 * .pi
            let tooth = SCNNode(geometry: SCNBox(width: 0.42, height: 0.08, length: 0.22, chamferRadius: 0.03))
            tooth.geometry!.firstMaterial = hub.geometry!.firstMaterial
            tooth.position = SCNVector3(DiscNode.discCentre.x + cos(a) * 0.48, sin(a) * 0.48, 0.5)
            tooth.eulerAngles.z = a
            box.addChildNode(tooth)
        }
        // Four little clips round the disc, like the ones a tray has.
        for (dx, dy) in [(-1.0, -1.0), (-1.0, 1.0), (1.0, -1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
            let clip = SCNNode(geometry: SCNTorus(ringRadius: 1.05, pipeRadius: 0.1))
            clip.geometry!.firstMaterial = trayPlastic()
            clip.eulerAngles.x = .pi / 2
            clip.scale = SCNVector3(1, 1, 0.6)
            clip.position = SCNVector3(DiscNode.discCentre.x + dx * 5.05, dy * 4.75, 0.2)
            box.addChildNode(clip)
        }

        // Spine card: on the front strip left of the disc, and on the case's left side.
        let front = SCNNode(geometry: SCNPlane(width: 0.95, height: 11.8))
        front.position = SCNVector3(-6.35, 0, 0.2)
        let side = SCNNode(geometry: SCNPlane(width: 0.95, height: 11.9))
        side.position = SCNVector3(-7.12, 0, -0.05)
        side.eulerAngles.y = -.pi / 2
        spines = [front, side]
        for n in spines { box.addChildNode(n) }

        // The disc.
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
        let clear = bevelRing(inner: 0.75, outer: 1.7, depth: H * 0.85, chamfer: 0.05)
        let hm = pbr(NSColor(white: 0.85, alpha: 0.22), metal: 0, rough: 0.05, coat: 0.3)
        hm.transparencyMode = .dualLayer
        clear.geometry!.firstMaterial = hm
        spin.addChildNode(clear)
        spin.eulerAngles.y = CGFloat.random(in: 0...(2 * .pi))
        let flatten = SCNNode()        // the disc's own up (+y) points out of the case (+z)
        flatten.eulerAngles.x = .pi / 2
        flatten.position = DiscNode.discCentre
        flatten.addChildNode(spin)
        box.addChildNode(flatten)

        // The lid: clear, with thicker edges that catch the light, hinged on the left.
        hinge.position = SCNVector3(-7.1, 0, 0.47)
        box.addChildNode(hinge)
        let lid = SCNNode(geometry: SCNBox(width: 14.2, height: 12.4, length: 0.12, chamferRadius: 0.06))
        lid.geometry!.firstMaterial = acrylic(0.025)
        lid.position.x = 7.1
        hinge.addChildNode(lid)
        glint.geometry!.firstMaterial = sheenLayer(1)
        glint.position = SCNVector3(7.1, 0, 0.065)
        glint.renderingOrder = 10
        hinge.addChildNode(glint)
        let rim = acrylic(0.3)
        for (w, h, x, y) in [(14.2, 0.3, 7.1, 6.05), (14.2, 0.3, 7.1, -6.05), (0.3, 12.4, 0.15, 0), (0.3, 12.4, 14.05, 0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            let bar = SCNNode(geometry: SCNBox(width: w, height: h, length: 0.3, chamferRadius: 0.1))
            bar.geometry!.firstMaterial = rim
            bar.position = SCNVector3(x, y, -0.12)
            hinge.addChildNode(bar)
        }
        for y in [-3.4, 3.4] as [CGFloat] {   // the two tabs on the opening side
            let tab = SCNNode(geometry: SCNBox(width: 0.18, height: 1.3, length: 0.55, chamferRadius: 0.06))
            tab.geometry!.firstMaterial = rim
            tab.position = SCNVector3(14.25, y, -0.3)
            hinge.addChildNode(tab)
        }
        // The booklet: the cover printed inside the lid, facing in, so it faces you once the lid is open.
        booklet.eulerAngles.y = .pi
        booklet.position = SCNVector3(7.4, 0, -0.09)
        booklet.opacity = 0
        hinge.addChildNode(booklet)
        updateSpine()
    }

    func print(_ image: NSImage?) {
        guard image !== art || image == nil else { return }
        art = image
        label.geometry!.firstMaterial = image.map(printed) ?? blankLabel()
        updateSpine()
    }

    func setTitle(_ t: String, artist a: String) {
        guard t != title || a != artist else { return }
        title = t; artist = a
        updateSpine()
    }

    private func updateSpine() {
        let m = pbr(spineCard(title: title, artist: artist, art: art), metal: 0, rough: 0.7)
        for n in spines { n.geometry!.firstMaterial = m }
        let b = pbr(art ?? NSColor(white: 0.85, alpha: 1), metal: 0, rough: 0.55, coat: 0.15)
        booklet.geometry!.firstMaterial = b
        halo.geometry!.firstMaterial = haloMaterial(art.flatMap(vibrantColor) ?? NSColor(hue: CGFloat(hueFor(title)), saturation: 0.55, brightness: 0.8, alpha: 1))
    }

    /// Added light shows on black; on the light background it's toned down.
    func setDark(_ dark: Bool) { glint.geometry!.firstMaterial!.transparency = dark ? 1 : 0.35 }

    /// The playing song's case opens like a book: the lid swings out to the left (through the
    /// front, as a hand would open it) and lies almost flat, showing the cover booklet inside, the
    /// spine in the middle and the turning disc in the tray. A soft glow in the album's colour
    /// lights the wall behind it. Animated by the caller's SCNTransaction.
    func setOpen(_ open: Bool) {
        isOpen = open
        lift.position.z = open ? 0.8 : 0
        hinge.eulerAngles.y = open ? -.pi * 0.84 : 0
        booklet.opacity = open ? 1 : 0
        halo.opacity = open ? 1 : 0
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
    var dark = true { didSet { nodes.values.forEach { $0.setDark(dark) } } }
    init(dark: Bool = true) {
        self.dark = dark
        // The playing disc sits a bit left of centre; the info column is on the right.
        fit(width: 1440, height: 900)
    }
    /// Fits the row to the screen: the playing case centred on the screen's height (level with the
    /// info column), its right edge just short of that column, so the row runs in from the
    /// top-left and stops where the controls begin. Same maths as the column in DiscScreen.
    func fit(width: CGFloat, height: CGFloat) {
        guard width > 0, height > 0 else { return }
        let halfH: CGFloat = 41 * tan(15 * .pi / 180)          // camera: 30° field of view at z 41
        let colW = min(560, max(380, width * 0.24)), pad = max(56, width * 0.06)
        let colLeft = ((width - pad - colW) / width - 0.5) * 2 * halfH * (width / height)
        // Narrower screens (16:10) get a slightly smaller row so four cases still fit.
        let z = DiscRow.size * min(1, (width / height) / 1.78 * 1.04)
        root.scale = SCNVector3(z, z, z)
        root.position = SCNVector3(colLeft - 1.5 - DiscRow.reach * z, -1.5 * z / DiscRow.size, 0)
    }

    private var nodes: [Int: DiscNode] = [:]   // by history entry id
    private(set) var current: DiscNode?
    static let keep = 4                        // past songs on screen
    static let size: CGFloat = 0.95            // the whole row's scale
    /// How far the playing case reaches right of its centre, in row units.
    static let reach: CGFloat = 5.6
    static let lidRoom: CGFloat = 7            // extra gap left of the playing case for its open lid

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
            x += CGFloat(dir) * 3.2 * (apparent(a) + apparent(b)) * 41 / (41 - (depth(a) + depth(b)) / 2)
            i = b
        }
        let hidden = k > 0 || k < -DiscRow.keep   // nothing right of the playing disc: the info column is there
        // Room for the playing case's open lid, which lies to its left.
        if k < 0 { x -= DiscRow.lidRoom }
        // A straight line rising to the top-left.
        return (SCNVector3(x, -x * 0.5, depth(k)), scale(k), hidden ? 0 : 1)
    }

    /// How a case is turned: the playing one almost faces you, older ones turn edge-on, fanned
    /// like a hand of cards.
    static func turn(_ k: Int) -> SCNVector3 {
        // The open case faces you more squarely, so its lid doesn't swing out at the camera.
        let d = CGFloat(min(abs(k), DiscRow.keep + 1))
        // Each step back leans further over, like a wave breaking toward the playing case.
        return SCNVector3(-0.26 + 0.1 * d, 0.42 + 0.24 * d, 0.1 + 0.2 * d)
    }

    private func place(_ n: DiscNode, _ k: Int) {
        let (p, s, a) = DiscRow.pose(k)
        n.slot.position = p
        n.slot.scale = SCNVector3(s, s, s)
        n.slot.opacity = a
        n.pose.eulerAngles = DiscRow.turn(k)
    }

    private func make(at k: Int, hidden: Bool) -> DiscNode {
        let n = DiscNode(dark: dark)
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
                    n.setTitle(e.title, artist: e.artist)
                    if let a = e.art { n.print(a) } else if n.art == nil { n.print(DiscRow.art(e)) }
                    targets.append((n, k))
                } else {
                    let n = make(at: animated ? k + dir : k, hidden: animated)
                    n.setTitle(e.title, artist: e.artist)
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
        let playingID = h.cur >= 0 ? es[h.cur].id : nil
        for (n, k) in targets { place(n, k) }
        for (id, n) in nodes { n.setOpen(id == playingID) }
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

    /// Where the "Now playing" tag goes: just under the playing case, in world coordinates,
    /// ignoring the small mouse tilt of the row. Nil when nothing is playing.
    func currentMark() -> SCNVector3? {
        guard let n = current else { return nil }
        let p = n.mark.convertPosition(SCNVector3Zero, to: root)
        return SCNVector3(p.x + root.position.x, p.y + root.position.y, p.z + root.position.z)
    }
}
