// SPDX-License-Identifier: GPL-3.0-only
//
//  PadDashboardView.swift
//  iPad-first launcher with searchable tools, pinned favourites, and recents.
//

import SwiftUI
import UIKit

private enum DashboardCategory: String, CaseIterable, Identifiable {
    case all
    case personalization
    case display
    case system
    case library

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L("All")
        case .personalization: return L("Personalization")
        case .display: return L("Display")
        case .system: return L("System")
        case .library: return L("Library")
        }
    }
}

private struct DashboardTool: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let category: DashboardCategory
    let tint: Color
}

struct PadDashboardView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("Samae.iPadDashboard.favourites.v1") private var favouritesRaw = ""
    @AppStorage("Samae.iPadDashboard.recents.v1") private var recentsRaw = ""
    @State private var searchText = ""
    @State private var selectedCategory: DashboardCategory = .all

    private let columns = [GridItem(.adaptive(minimum: 228, maximum: 360), spacing: 14)]

    private var catalogue: [DashboardTool] {
        [
            .init(id: "icons", title: L("Custom App Icons"), subtitle: L("Browse themes and customize icons"), symbol: "app.dashed", category: .personalization, tint: .pink),
            .init(id: "badges", title: L("App Badges"), subtitle: L("Set or clear app badges"), symbol: "app.badge", category: .personalization, tint: .red),
            .init(id: "wallpapers", title: L("Wallpapers"), subtitle: L("Explore wallpaper packs"), symbol: "photo.on.rectangle.angled", category: .personalization, tint: .cyan),
            .init(id: "resolution", title: L("Change Resolution"), subtitle: L("Display presets and dimensions"), symbol: "rectangle.expand.vertical", category: .display, tint: .indigo),
            .init(id: "status", title: L("Status Bar"), subtitle: L("Carrier, clock, battery and indicators"), symbol: "cellularbars", category: .display, tint: .blue),
            .init(id: "camera", title: L("Camera"), subtitle: L("Camera options and settings"), symbol: "camera.aperture", category: .display, tint: .teal),
            .init(id: "passcode", title: L("Passcode Theme"), subtitle: L("Browse passcode artwork"), symbol: "circle.grid.3x3.fill", category: .system, tint: .purple),
            .init(id: "dialer", title: L("Dialer Theme"), subtitle: L("Customize dialer artwork"), symbol: "circle.grid.cross.fill", category: .system, tint: .green),
            .init(id: "tweaks", title: L("System Tweaks"), subtitle: L("Browse available preference groups"), symbol: "switch.2", category: .system, tint: .orange),
            .init(id: "profiles", title: L("Configuration Profiles"), subtitle: L("Review profile switches"), symbol: "checklist", category: .system, tint: .gray),
            .init(id: "actions", title: L("System Actions"), subtitle: L("Additional device actions"), symbol: "wrench.and.screwdriver.fill", category: .system, tint: .brown),
            .init(id: "tones", title: L("Call Recording Tones"), subtitle: L("View tone options"), symbol: "phone.badge.waveform", category: .system, tint: .orange),
            .init(id: "wallet", title: L("Wallet Card Face"), subtitle: L("View available pass artwork"), symbol: "creditcard", category: .library, tint: .green),
            .init(id: "backups", title: L("Backups"), subtitle: L("Review saved backups"), symbol: "clock.arrow.circlepath", category: .library, tint: .blue),
            .init(id: "settings", title: L("Settings"), subtitle: L("Appearance, language and updates"), symbol: "gearshape", category: .library, tint: .secondary)
        ]
    }

    private var favouriteIDs: Set<String> {
        Set(favouritesRaw.split(separator: "|").map(String.init))
    }

    private var recentIDs: [String] {
        recentsRaw.split(separator: "|").map(String.init)
    }

    private var filteredTools: [DashboardTool] {
        catalogue.filter { tool in
            let categoryMatches = selectedCategory == .all || tool.category == selectedCategory
            let queryMatches = searchText.isEmpty ||
                tool.title.localizedCaseInsensitiveContains(searchText) ||
                tool.subtitle.localizedCaseInsensitiveContains(searchText)
            return categoryMatches && queryMatches
        }
    }

    private var favouriteTools: [DashboardTool] {
        catalogue.filter { favouriteIDs.contains($0.id) }
    }

    private var recentTools: [DashboardTool] {
        recentIDs.compactMap { id in catalogue.first(where: { $0.id == id }) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                deviceSummary

                if !favouriteTools.isEmpty {
                    toolSection(L("Pinned Favourites"), subtitle: L("Your most-used shortcuts"), tools: favouriteTools)
                } else {
                    emptyFavourites
                }

                if !recentTools.isEmpty {
                    toolSection(L("Recently Opened"), subtitle: L("Pick up where you left off"), tools: recentTools)
                }

                catalogueSection
            }
            .frame(maxWidth: 1180, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(L("Dashboard"))
        .navigationBarTitleDisplayMode(.large)
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 18) {
            BrandMark(size: 68)
                .shadow(color: .black.opacity(0.12), radius: 12, y: 5)

            VStack(alignment: .leading, spacing: 5) {
                Text(L("Your Samae workspace"))
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                Text(L("A more spacious way to explore your tools on iPad."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private var deviceSummary: some View {
        HStack(spacing: 0) {
            summaryItem(symbol: "ipad.landscape", title: L("Device"), value: UIDevice.current.localizedModel)
            Divider().frame(height: 42)
            summaryItem(symbol: "gear", title: L("System Version"), value: "iPadOS " + UIDevice.current.systemVersion)
            Divider().frame(height: 42)
            summaryItem(symbol: "square.grid.2x2", title: L("Available Tools"), value: String(catalogue.count))
        }
        .padding(.vertical, 15)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        }
    }

    private func summaryItem(symbol: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private var emptyFavourites: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Pin your favourite tools"))
                .font(.headline)
            Text(L("Use the star on any tool card to keep it here for faster access."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func toolSection(_ title: String, subtitle: String, tools: [DashboardTool]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading(title, subtitle: subtitle)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(tools) { tool in
                    toolCard(tool)
                }
            }
        }
    }

    private var catalogueSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading(L("Explore Tools"), subtitle: L("Search, filter and open any Samae feature."))

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(L("Search tools"), text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Clear Search"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DashboardCategory.allCases) { category in
                        Button {
                            selectedCategory = category
                        } label: {
                            Text(category.title)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(
                                    selectedCategory == category ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.055),
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule().strokeBorder(
                                        selectedCategory == category ? Color.accentColor.opacity(0.35) : Color.clear,
                                        lineWidth: 1
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(selectedCategory == category ? Color.accentColor : Color.primary)
                    }
                }
            }

            if filteredTools.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(filteredTools) { tool in
                        toolCard(tool)
                    }
                }
            }
        }
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func toolCard(_ tool: DashboardTool) -> some View {
        HStack(spacing: 10) {
            NavigationLink {
                destination(for: tool)
                    .onAppear { recordRecent(tool.id) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: tool.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tool.tint)
                        .frame(width: 44, height: 44)
                        .background(tool.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(tool.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(tool.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                toggleFavourite(tool.id)
            } label: {
                Image(systemName: favouriteIDs.contains(tool.id) ? "star.fill" : "star")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(favouriteIDs.contains(tool.id) ? Color.orange : Color.secondary)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(favouriteIDs.contains(tool.id) ? L("Remove Favourite") : L("Add Favourite"))
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        }
    }

    @ViewBuilder
    private func destination(for tool: DashboardTool) -> some View {
        switch tool.id {
        case "icons": IconThemeTool()
        case "badges": BadgeTool()
        case "wallpapers": PosterTool()
        case "resolution": ResolutionTool()
        case "status": StatusBarTool()
        case "camera": SpringBoardTool(domains: [.camera], titleKey: "Camera")
        case "passcode": LockScreenTool(refreshSpringBoard: { model.respring() })
        case "dialer": DialerThemeTool()
        case "tweaks":
            SpringBoardTool(
                domains: [.springboard, .globalPreferences, .sharingd, .coreAnimation, .safari, .pasteboard, .accessibility, .coreMotion, .appStore, .backboardd],
                titleKey: "System Tweaks"
            )
        case "profiles": ProfilesTool()
        case "actions": SystemActionsView()
        case "tones": CallToneTool()
        case "wallet": WalletCardTool()
        case "backups": BackupsView()
        case "settings": SettingsView()
        default: ToolsView()
        }
    }

    private func toggleFavourite(_ id: String) {
        var values = favouriteIDs
        if values.contains(id) {
            values.remove(id)
        } else {
            values.insert(id)
        }
        favouritesRaw = catalogue.map(\.id).filter { values.contains($0) }.joined(separator: "|")
    }

    private func recordRecent(_ id: String) {
        var values = recentIDs.filter { $0 != id }
        values.insert(id, at: 0)
        recentsRaw = values.prefix(8).joined(separator: "|")
    }
}
