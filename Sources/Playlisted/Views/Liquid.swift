//
//  Liquid.swift
//  Playlisted
//
//  Liquid Glass for the small controls (status tag, round buttons): real glass on macOS 26+,
//  a material fill before that. The island and panel themselves are plain dark.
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
