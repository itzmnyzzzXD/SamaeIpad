// SPDX-License-Identifier: GPL-3.0-only
//
//  AppModel.swift
//

import Foundation
import SwiftUI
import UIKit

final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private let tag: String

    init(tag: String = "facet") { self.tag = tag }

    func add(_ line: String) {
        lock.lock(); lines.append(line); lock.unlock()
        NSLog("[Samae] %@", line)
        SamaeLog.shared.append("[\(tag)] \(line)")
    }

    var snapshot: [String] {
        lock.lock(); defer { lock.unlock() }
        return lines
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var cards: [WalletCard] = []
    @Published var backups: [BackupEntry] = []
    @Published var errorText: String?
    @Published var alertMessage: String?
    @Published var log: [String] = []
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var diagnostics = ""
    @Published var isRespringing = false
    @Published var filesFolderURL: URL?
    @Published var accessTestResult: String?
    @Published var filesFolderError: String?

    /// Present the WebKit-based NeoSpring respring (ported from GestaltX).
    func respring() {
        guard !isRespringing else { return }
        SamaeLog.shared.append("[springboard] respring requested (NeoSpring)")
        isRespringing = true
    }

    var cardsRoot: String? { CardStore.shared.cardsRoot }
    var accessMethod: String { CardStore.shared.accessMethod }
    var hasFilesFolderAccess: Bool {
        guard let filesFolderURL else { return false }
        return FilesFolderAccess.isReadable(filesFolderURL)
    }
    var hasUnsandboxedAccess: Bool { Hotd0g.isUnsandboxed }

    var filesFolderDetail: String {
        if let filesFolderURL {
            return String(format: L("Selected folder: %@"), filesFolderURL.lastPathComponent)
        }
        if hasUnsandboxedAccess {
            return L("System access is already available in this installation.")
        }
        return L("Choose a folder from Files to grant access only to that folder.")
    }

    var folderSetupInstruction: String {
        if hasFilesFolderAccess {
            return L("The selected-folder permission applies only to that folder. It does not grant access to protected iOS system directories.")
        }
        return L("Choose a folder in the Files picker. This permission applies only to the folder you select; it does not unlock protected iOS system folders.")
    }

    /// Reopen the saved, user-selected Files bookmark and verify that its
    /// security scope still works. This never requests access to system paths.
    func refreshAccessStatus() {
        if let filesFolderURL, FilesFolderAccess.isReadable(filesFolderURL) {
            return
        }
        filesFolderURL = FilesFolderAccess.restore()
        if let filesFolderURL {
            SamaeLog.shared.append("[access] restored selected Files folder: \(filesFolderURL.lastPathComponent)")
        } else {
            SamaeLog.shared.append("[access] no readable Files folder bookmark is saved")
        }
    }

    func bootstrap() async {
        guard cards.isEmpty else { return }
        Hotd0g.installLogger()
        SamaeLog.shared.append("[app] Facet \(Brand.version) (\(Brand.build)) · iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)")
        SamaeLog.shared.append("[app] signing: " + Hotd0g.signingSummary())
        // Remove the legacy exploit-carrier bookmark. Files folder selection is
        // now kept as ordinary, folder-scoped app access only.
        Hotd0g.clearSavedCarrier()
        refreshAccessStatus()
        if let filesFolderURL {
            SamaeLog.shared.append("[access] selected Files folder: \(filesFolderURL.lastPathComponent)")
        } else if hasUnsandboxedAccess {
            SamaeLog.shared.append("[access] system access is already available in this installation")
        } else {
            SamaeLog.shared.append("[access] no selected Files folder is available")
        }
        if hasUnsandboxedAccess && Hotd0g.bundleMismatch() {
            SamaeLog.shared.append("[app] system-enabled installation has a mismatched application identifier")
            alertMessage = L("This system-enabled installation has an application identifier that does not match the expected app identity.")
        }
        if hasUnsandboxedAccess {
            await rescan(showSpinner: cards.isEmpty)
        } else {
            // A Files folder permission is scoped to that folder. Do not try
            // to scan Wallet's protected system directory during normal startup.
            errorText = L("Wallet scanning requires system-level access that is not available in this installation.")
            backups = await Task.detached { CardStore.shared.backups() }.value
            SamaeLog.shared.append("[wallet] startup scan skipped: system-level access is unavailable")
        }
        await runSelfTestIfNeeded()
        await runFacetSelfTestIfNeeded()
        if ProcessInfo.processInfo.environment["FACET_RESPRING"] != nil {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            respring()
        }
    }

    /// Saves a security-scoped bookmark for the folder the user explicitly
    /// selected in Files. It grants access to that folder only.
    func setFilesFolder(_ url: URL) {
        do {
            let previousURL = filesFolderURL
            let savedURL = try FilesFolderAccess.save(url)
            if let previousURL {
                previousURL.stopAccessingSecurityScopedResource()
            }
            filesFolderURL = savedURL
            filesFolderError = nil
            SamaeLog.shared.append("[access] selected Files folder: \(url.lastPathComponent)")
        } catch {
            filesFolderError = L("The selected Files folder could not be opened: ") + error.localizedDescription
            SamaeLog.shared.append("[access] Files folder selection failed: \(error.localizedDescription)")
        }
    }

    /// Reports only permissions that belong to this app or the folder the user
    /// selected. It does not probe protected iOS system directories or XPC grants.
    func testAccess() {
        refreshAccessStatus()

        var lines: [String] = []
        if let filesFolderURL {
            lines.append("Files folder: \(filesFolderURL.lastPathComponent)")
            lines.append("Folder permission: \(FilesFolderAccess.isReadable(filesFolderURL) ? "OK — readable" : "Unavailable — select the folder again")")
        } else {
            lines.append("Files folder: not selected")
        }

        if hasUnsandboxedAccess {
            lines.append("System access: available in this installation")
        } else {
            lines.append("System access: not available through a Files folder selection")
            lines.append("A Files folder permission applies only to that selected folder. It does not grant access to protected iOS system directories.")
        }

        let text = lines.joined(separator: "\n")
        NSLog("[Samae] access-test\n%@", text)
        accessTestResult = text
    }

    /// 命令行自检：-e '{"FACET_SELFTEST":"statusbar"}'。
    /// statusbar / tone / all 打印对应通道诊断。
    private func runFacetSelfTestIfNeeded() async {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["FACET_SELFTEST"], !mode.isEmpty else { return }
        NSLog("[Samae] selftest mode=%@", mode)

        if mode == "statusbar" || mode == "all" {
            let diag: String = await Task.detached { StatusBarStore.shared.diagnostics() }.value
            NSLog("[Samae] statusBar diagnostics:\n%@", diag)
            SamaeLog.shared.append("[selftest] statusbar:\n\(diag)")
        }
        if mode == "statuswrite" {
            var cfg = StatusBarConfig()
            cfg.carrierOn = true
            cfg.carrier = "FACET"
            cfg.batteryOn = true
            cfg.battery = 42
            let result: String = await Task.detached(priority: .userInitiated) {
                do {
                    try StatusBarStore.shared.apply(cfg) { NSLog("[Samae] %@", $0) }
                    return "ok"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statuswrite %@", result)
            SamaeLog.shared.append("[selftest] statuswrite \(result)")
        }
        if mode == "statusread" {
            let desc: String = await Task.detached(priority: .userInitiated) {
                let classic = "/private/var/mobile/Library/SpringBoard/statusBarOverrides"
                var parts: [String] = []
                if let data = (try? Hotd0g.readOptional(classic)) ?? nil {
                    parts.append("classic=\(FacetStatusBarDescribe(data))")
                } else {
                    parts.append("classic=absent")
                }
                if let archive = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil {
                    try? archive.write(to: URL(fileURLWithPath: NSHomeDirectory() + "/Documents/StatusBarOverrides.archive"))
                    let names = StatusBarArchive.carrierNames(from: archive)
                    let utf8 = archive.range(of: Data("FACET".utf8)) != nil
                    let utf16le = archive.range(of: Data([0x46,0x00,0x41,0x00,0x43,0x00,0x45,0x00,0x54,0x00])) != nil
                    let utf16be = archive.range(of: Data([0x00,0x46,0x00,0x41,0x00,0x43,0x00,0x45,0x00,0x54])) != nil
                    let head = archive.prefix(8).map { String(format: "%02x", $0) }.joined()
                    parts.append("archive=\(archive.count)B carrier=\(names?.primary ?? "-")/\(names?.secondary ?? "-") facet=\(utf8 || utf16le || utf16be) head=\(head)")
                } else {
                    parts.append("archive=absent")
                }
                return parts.joined(separator: " | ")
            }.value
            NSLog("[Samae] statusread %@", desc)
            SamaeLog.shared.append("[selftest] statusread \(desc)")
        }
        if mode == "statusrestore" {
            let result: String = await Task.detached(priority: .userInitiated) {
                do {
                    try StatusBarStore.shared.restore { NSLog("[Samae] %@", $0) }
                    let cfg = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("Samae/statusBar-config.json")
                    try? FileManager.default.removeItem(at: cfg)
                    return "restored"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statusrestore %@", result)
            SamaeLog.shared.append("[selftest] statusrestore \(result)")
        }
        if mode == "statusbars" {
            let bars = Int(env["FACET_BARS"] ?? "4") ?? 4
            let result: String = await Task.detached(priority: .userInitiated) {
                guard let data = StatusBarArchive.data(primaryCarrier: "FACET",
                                                       secondaryCarrier: nil,
                                                       primaryBars: bars,
                                                       secondaryBars: nil) else {
                    return "build failed"
                }
                do {
                    try Hotd0g.writeCreating(StatusBarArchive.path, data)
                    let readback = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil
                    return "wrote bars=\(bars) \(data.count)B readback=\(readback?.count ?? 0)B"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statusbars %@", result)
            SamaeLog.shared.append("[selftest] statusbars \(result)")
        }
        if mode == "statuscopy" {
            let result: String = await Task.detached(priority: .userInitiated) {
                let src = URL(fileURLWithPath: NSHomeDirectory() + "/Documents/test.archive")
                guard let data = try? Data(contentsOf: src) else { return "no test.archive" }
                do {
                    try Hotd0g.writeCreating(StatusBarArchive.path, data)
                    let readback = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil
                    return "copied \(data.count)B readback=\(readback?.count ?? 0)B"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statuscopy %@", result)
            SamaeLog.shared.append("[selftest] statuscopy \(result)")
        }
        if mode == "tone" || mode == "all" {
            let diag: String = await Task.detached { ToneStore.shared.diagnostics() }.value
            NSLog("[Samae] tone diagnostics:\n%@", diag)
        }
        if mode == "all" {
            let diag: String = await Task.detached { CardStore.shared.diagnostics() }.value
            NSLog("[Samae] card diagnostics:\n%@", diag)
        }
    }

    /// 命令行自检：-e '{"CARDFACE_SELFTEST":"apply"}' 启动后直接把测试图写进一张卡，
    /// 方便用 devicectl --console 做无人值守验证；"restore" 则还原最近一次备份。
    private func runSelfTestIfNeeded() async {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["CARDFACE_SELFTEST"], !mode.isEmpty else { return }
        NSLog("[CardFace] selftest mode=%@", mode)
        guard let root = CardStore.shared.cardsRoot else {
            NSLog("[CardFace] selftest: no cards root")
            return
        }
        let wanted = env["CARDFACE_CARD"] ?? ""
        var card = cards.first { !wanted.isEmpty && $0.id.localizedCaseInsensitiveContains(wanted) }
        if card == nil {
            card = cards.first { $0.artworkHash != "-" && !$0.organization.contains("Apple") }
        }
        if card == nil { card = cards.first }
        guard let target = card else {
            NSLog("[CardFace] selftest: no cards")
            return
        }
        let dir = root + "/" + target.id + ".pkpass"
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted()
        NSLog("[CardFace] selftest card=%@ org=%@ files=%@", target.id, target.organization,
              names.joined(separator: ","))

        if mode == "restore" {
            if let backup = backups.first(where: { $0.cardID == target.id }) {
                await restore(backup)
                NSLog("[CardFace] selftest restored %@", backup.id)
            } else {
                NSLog("[CardFace] selftest: no backup for %@", target.id)
            }
            return
        }

        let image = Skins.testImage(label: "SELFTEST \(target.id.prefix(8))")
        guard let png = Skins.png(from: Skins.normalize(image), size: Skins.cardSize) else {
            NSLog("[CardFace] selftest: png failed")
            return
        }
        await apply(pngData: png, to: target)
        NSLog("[CardFace] selftest done alert=%@", alertMessage ?? "-")
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted()
        NSLog("[CardFace] selftest after files=%@", files.joined(separator: ","))
    }

    func rescan(showSpinner: Bool = true) async {
        guard hasUnsandboxedAccess else {
            cards = []
            errorText = L("Wallet scanning requires system-level access that is not available in this installation.")
            backups = await Task.detached { CardStore.shared.backups() }.value
            SamaeLog.shared.append("[wallet] scan skipped: system-level access is unavailable")
            return
        }
        if showSpinner { busy = true; busyTitle = L("Scanning Wallet…") }
        defer { busy = false }
        let store = CardStore.shared
        let result: Result<[WalletCard], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.scan()) } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let cards):
            self.cards = cards
            self.errorText = nil
            SamaeLog.shared.append("[wallet] scan: \(cards.count) cards via \(store.accessMethod)")
        case .failure(let error):
            self.errorText = error.localizedDescription
            SamaeLog.shared.append("[wallet] scan failed: \(error.localizedDescription)")
        }
        backups = await Task.detached { store.backups() }.value
    }

    func apply(pngData: Data, to card: WalletCard) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Writing") + " \(card.displayName)…"
        log = []
        let collector = LineCollector(tag: "wallet")
        let store = CardStore.shared
        let result: Result<CardStore.ApplyResult, Error> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try store.apply(pngData: pngData, to: card, log: { collector.add($0) }))
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let applied):
            alertMessage = String(format: L("Wrote %d files (sha256 %@…). Force-quit Wallet and reopen it to refresh the artwork."), applied.written, String(applied.artworkHash.prefix(12)))
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
        await rescan(showSpinner: false)
    }

    func restore(_ entry: BackupEntry) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring") + " \(entry.cardName)…"
        log = []
        let collector = LineCollector(tag: "backups")
        let store = CardStore.shared
        let result: Result<Int, Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.restore(backupID: entry.id, log: { collector.add($0) })) }
            catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let count):
            alertMessage = String(format: L("Restored %d files. Force-quit Wallet and reopen it to apply."), count)
        case .failure(let error):
            alertMessage = L("Restore failed: ") + error.localizedDescription
        }
        await rescan(showSpinner: false)
    }

    func deleteBackup(_ entry: BackupEntry) {
        CardStore.shared.deleteBackup(backupID: entry.id)
        backups = CardStore.shared.backups()
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached(priority: .userInitiated) {
            CardStore.shared.diagnostics()
        }.value
        diagnostics = text
        busy = false
    }

}
