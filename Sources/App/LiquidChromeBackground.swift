// SPDX-License-Identifier: GPL-3.0-only
//
//  LiquidChromeBackground.swift
//  Native SwiftUI/Metal interpretation of the supplied LiquidChrome settings.
//

import SwiftUI

struct LiquidChromeBackground: View {
    let touchPoint: CGPoint
    let touchActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startDate = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            GeometryReader { proxy in
                Rectangle()
                    .fill(Color.black)
                    .colorEffect(
                        ShaderLibrary.default.liquidChrome(
                            .float2(SIMD2<Float>(Float(proxy.size.width), Float(proxy.size.height))),
                            .float(Float(context.date.timeIntervalSince(startDate))),
                            .float2(SIMD2<Float>(Float(touchPoint.x), Float(touchPoint.y))),
                            .float(touchActive ? 1.0 : 0.0),
                            .float(0.41),
                            .float(0.8),
                            .float(3.0),
                            .float(0.3),
                            .float(3.1),
                            .float(3.5),
                            .float(2.0),
                            .float(2.0),
                            .float(1.5),
                            .float(1.05)
                        )
                    )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
