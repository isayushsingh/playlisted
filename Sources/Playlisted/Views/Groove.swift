//
//  Groove.swift
//  Playlisted
//
//  The Playlisted mark: a record cut into list rows. Same geometry as Resources/Logo.svg.
//

import AppKit
import SwiftUI

extension Color {
    /// The Playlisted pink (#EA4F6F), used when there's no artwork to take colours from.
    static let brand = Color(red: 234 / 255, green: 79 / 255, blue: 111 / 255)
}

enum Groove {
    /// Horizontal cuts through the disc, in a 100 × 100 box with y pointing down.
    static let cuts: [ClosedRange<CGFloat>] = [27.3...32.3, 42.1...47.1, 56.9...61.9, 71.7...76.7]
    /// Radius of the centre hole (it sits on the middle row, touching its bottom edge).
    static let hole: CGFloat = 6.9

    /// Draws the mark filling `rect` in a context whose y axis points up (AppKit's default).
    static func draw(in rect: CGRect, ctx: CGContext, color: CGColor) {
        let s = rect.width / 100
        ctx.saveGState()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)   // the cuts clear only the mark
        ctx.setFillColor(color)
        ctx.fillEllipse(in: rect)
        ctx.setBlendMode(.clear)
        for c in cuts {
            ctx.fill(CGRect(x: rect.minX, y: rect.maxY - c.upperBound * s,
                            width: rect.width, height: (c.upperBound - c.lowerBound) * s))
        }
        let h = hole * s
        ctx.fillEllipse(in: CGRect(x: rect.midX - h, y: rect.midY - h, width: 2 * h, height: 2 * h))
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
}

/// The mark as a SwiftUI view; it fits the largest square in its frame.
struct GrooveMark: View {
    var color: Color = .primary
    var body: some View {
        Canvas { ctx, size in
            let d = min(size.width, size.height), s = d / 100
            let o = CGPoint(x: (size.width - d) / 2, y: (size.height - d) / 2)
            ctx.fill(Path(ellipseIn: CGRect(x: o.x, y: o.y, width: d, height: d)), with: .color(color))
            ctx.blendMode = .clear
            for c in Groove.cuts {
                ctx.fill(Path(CGRect(x: o.x, y: o.y + c.lowerBound * s,
                                     width: d, height: (c.upperBound - c.lowerBound) * s)), with: .color(.black))
            }
            let h = Groove.hole * s
            ctx.fill(Path(ellipseIn: CGRect(x: o.x + d / 2 - h, y: o.y + d / 2 - h, width: 2 * h, height: 2 * h)),
                     with: .color(.black))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
