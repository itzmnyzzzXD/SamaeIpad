// SPDX-License-Identifier: GPL-3.0-only
//
//  RootView.swift
//  Samae root: Tools / Backups / Settings tabs, first-run welcome.
//

import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updates: UpdateModel
    @AppStorage("Facet.acceptedWelcome.v2") private var acceptedWelcome = false
    @State private var tab = UIDevice.current.userInterfaceIdiom == .pad ? 0 : 1
    @State private var chromeTouchPoint = CGPoint(x: 0.5, y: 0.5)
    @State private var chromeIsTouching = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LiquidChromeBackground(
                    touchPoint: chromeTouchPoint,
                    touchActive: chromeIsTouching
                )

                Group {
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        TabView(selection: $tab) {
                            NavigationStack { PadDashboardView() }
                                .tabItem { Label(L("Dashboard"), systemImage: "rectangle.grid.2x2") }
                                .tag(0)
                            NavigationStack { ToolsView() }
                                .tabItem { Label(L("Tools"), systemImage: "square.grid.2x2") }
                                .tag(1)
                            NavigationStack { BackupsView() }
                                .tabItem { Label(L("Backups"), systemImage: "clock.arrow.circlepath") }
                                .tag(2)
                            NavigationStack { SettingsView() }
                                .tabItem { Label(L("Settings"), systemImage: "gearshape") }
                                .tag(3)
                        }
                        .tabViewStyle(.sidebarAdaptable)
                        .background(Color.clear)
                    } else {
                        TabView(selection: $tab) {
                            NavigationStack { ToolsView() }
                                .tabItem { Label(L("Tools"), systemImage: "square.grid.2x2") }
                                .tag(1)
                            NavigationStack { BackupsView() }
                                .tabItem { Label(L("Backups"), systemImage: "clock.arrow.circlepath") }
                                .tag(2)
                            NavigationStack { SettingsView() }
                                .tabItem { Label(L("Settings"), systemImage: "gearshape") }
                                .tag(3)
                        }
                        .background(Color.clear)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let width = max(proxy.size.width, 1)
                        let height = max(proxy.size.height, 1)
                        chromeTouchPoint = CGPoint(
                            x: min(max(value.location.x / width, 0), 1),
                            y: min(max(value.location.y / height, 0), 1)
                        )
                        chromeIsTouching = true
                    }
                    .onEnded { _ in
                        chromeIsTouching = false
                    }
            )
        }
        .preferredColorScheme(.dark)
        .tint(.blue)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .task { await model.bootstrap() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccessStatus()
        }
        .task { await updates.checkIfDue() }
        .sheet(isPresented: Binding(get: { !acceptedWelcome }, set: { _ in })) {
            WelcomeView { acceptedWelcome = true }
        }
        .fullScreenCover(isPresented: $model.isRespringing) {
            NeoSpringView()
        }
        .onAppear {
            if RespringBridge.consumePending() {
                model.respring()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .facetTriggerRespring)) { _ in
            _ = RespringBridge.consumePending()
            model.respring()
        }
    }
}

/// App icon rendered as a small rounded logo for headers.
struct BrandMark: View {
    var size: CGFloat = 44
    var body: some View {
        Image("AppMark")
            .resizable()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}
