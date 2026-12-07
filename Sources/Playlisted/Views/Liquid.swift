//
//  Liquid.swift
//  Playlisted
//
//  "Liquid" look for the island: Liquid Glass (macOS 26+, behind-window blur before that),
//  slowly drifting album-coloured blobs, a glass rim, and glass controls.
//

import AppKit
import SwiftUI

extension View {
    /// Liquid Glass in `shape` on macOS 26+, a material fill on older systems.
    @ViewBuilder
    func liquidGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)   // Liquid Glass APIs ship with the macOS 26 SDK (Xcode 26)
        if #available(macOS 26.0, *) {
            self.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            self.background(shape.fill(.ultraThinMaterial))
        }
        #else
        self.background(shape.fill(.ultraThinMaterial))
        #endif
    }
}

/// Blur of whatever is behind the window (pre-macOS 26 stand-in for Liquid Glass).
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Smoked glass + blurred album art + rim, used by the open island and the menu-bar panel.
/// `notchH` > 0 adds a black band at the top so the island melts into the notch.
struct LiquidFill<S: Shape>: View {
    @ObservedObject var m: Model
    let shape: S
    var notchH: CGFloat = 0
    /// Horizontal centre of the album glow (0…1) and darkness of the smoke layer.
    var glowX: CGFloat = 0.5
    var smoke: Double = 0.72

    var body: some View {
        ZStack {
            glass
            // Smoked: dark enough to read over any wallpaper or bright page.
            Color.black.opacity(smoke)
            AmbientArt(m: m, x: glowX)
            // Solid black under the notch so the island still reads as growing out of it.
            if notchH > 0 {
            LinearGradient(stops: [.init(color: .black, location: 0),
                                   .init(color: .black, location: 0.55),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: notchH + 22)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .clipShape(shape)
        .overlay(
            shape.stroke(LinearGradient(colors: [.white.opacity(0.05), .white.opacity(0.32), .white.opacity(0.08)],
                                        startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
    }

    @ViewBuilder var glass: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(Glass.regular.tint(m.tint.opacity(0.65)), in: shape)
        } else {
            fallbackGlass
        }
        #else
        fallbackGlass
        #endif
    }

    var fallbackGlass: some View {
        ZStack {
            BehindWindowBlur()
            m.tint.opacity(0.6)
        }
    }
}

/// The album art, hugely blurred and saturated, glowing up from the bottom of the island.
/// Falls back to drifting colour orbs when there's no artwork.
struct AmbientArt: View {
    @ObservedObject var m: Model
    var x: CGFloat = 0.5
    var body: some View {
        Group {
            if let art = m.artwork {
                GeometryReader { g in
                    Image(nsImage: art)
                        .resizable()
                        .scaledToFill()
                        .frame(width: g.size.width * 1.2, height: g.size.height * 1.4)
                        .position(x: g.size.width * x, y: g.size.height * 0.75)
                        .blur(radius: 46)
                        .saturation(1.7)
                        .opacity(0.6)
                }
            } else {
                LiquidBlobs(m: m).blendMode(.screen).opacity(0.5)
            }
        }
        // Fade it out towards the top so the notch area stays black.
        .mask(LinearGradient(colors: [.clear, .black.opacity(0.6), .black], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
    }
}

/// Three soft orbs in the album's colours, drifting slowly (only rendered while the island is open).
struct LiquidBlobs: View {
    @ObservedObject var m: Model
    var body: some View {
        let base = NSColor(m.accent).usingColorSpace(.sRGB) ?? .systemPink
        let h = Double(base.hueComponent)
        let s = Double(max(base.saturationComponent, 0.35))
        let colors = [
            Color(hue: h, saturation: s, brightness: 0.95),
            Color(hue: (h + 0.08).truncatingRemainder(dividingBy: 1), saturation: s * 0.9, brightness: 0.85),
            Color(hue: (h + 0.92).truncatingRemainder(dividingBy: 1), saturation: s, brightness: 0.7),
        ]
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let w = g.size.width, ht = g.size.height
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        let d = Double(i)
                        Circle()
                            .fill(colors[i])
                            .frame(width: w * (0.55 - d * 0.08), height: w * (0.55 - d * 0.08))
                            .blur(radius: 40)
                            .position(x: w * (0.5 + 0.32 * cos(t * (0.21 + d * 0.07) + d * 2.1)),
                                      y: ht * (0.55 + 0.3 * sin(t * (0.17 + d * 0.05) + d * 1.3)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
