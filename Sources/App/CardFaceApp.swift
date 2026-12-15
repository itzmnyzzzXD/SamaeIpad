// SPDX-License-Identifier: GPL-3.0-only
//
//  SamaeApp.swift
//

import SwiftUI
import UIKit

@main
struct SamaeApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var springboard = SpringBoardModel()
    @StateObject private var statusBar = StatusBarModel()
    @StateObject private var tones = ToneModel()
    @StateObject private var iconTheme = IconThemeModel()
    @StateObject private var badges = BadgeModel()
    @StateObject private var updates = UpdateModel()

    init() {
        StorageMigration.run()
        Hotd0g.consumeSavedTokens()
        UIDocumentPickerViewController.samaeInstallFolderPickerFix()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(springboard)
                .environmentObject(statusBar)
                .environmentObject(tones)
                .environmentObject(iconTheme)
                .environmentObject(badges)
                .environmentObject(updates)
        }
    }
}

