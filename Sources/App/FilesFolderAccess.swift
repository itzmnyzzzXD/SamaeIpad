// SPDX-License-Identifier: GPL-3.0-only
//
//  FilesFolderAccess.swift
//  Stores normal, user-approved access to one folder selected in Files.
//

import Foundation

enum FilesFolderAccess {
    private static let bookmarkKey = "Samae.userSelectedFilesFolder.v1"

    static func save(_ url: URL) throws -> URL {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        guard didStartAccessing || isReadable(url) else {
            throw FolderAccessError.notReadable
        }

        do {
            let bookmark = try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            return url
        } catch {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
            throw error
        }
    }

    static func restore() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else {
            return nil
        }

        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            return nil
        }

        let didStartAccessing = url.startAccessingSecurityScopedResource()
        guard didStartAccessing || isReadable(url) else {
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            return nil
        }

        if isStale {
            do {
                let refreshed = try url.bookmarkData(
                    options: [],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                UserDefaults.standard.set(refreshed, forKey: bookmarkKey)
            } catch {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
                UserDefaults.standard.removeObject(forKey: bookmarkKey)
                return nil
            }
        }

        return url
    }

    static func isReadable(_ url: URL) -> Bool {
        do {
            _ = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil,
                options: []
            )
            return true
        } catch {
            return false
        }
    }

    private enum FolderAccessError: LocalizedError {
        case notReadable

        var errorDescription: String? {
            "iPadOS did not provide readable access to the selected folder."
        }
    }
}
