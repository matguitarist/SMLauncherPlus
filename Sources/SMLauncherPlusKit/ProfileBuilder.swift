import ArchiveKit
import Foundation

/// Unpacks a verified SuperMetroidRecomp zip into a profile (S-003):
/// `<profiles>/<id>/game/` holds the game, `<profiles>/<id>/profile.json` says what it is.
/// Ported from AM2R Launcher Plus's ProfileBuilder: built in a staging folder, swapped in only when complete.
public enum ProfileBuilder {
    /// The game's executable, at the top of the zip's folder.
    public static let executable = "SuperMetroidSNESRecomp"

    public enum Failure: Error, Equatable, Sendable {
        /// The zip can't be listed or unpacked.
        case unreadableZip
        /// An entry would land outside the game folder ("../x", "/etc/x", or a link that points out).
        case unsafePath(String)
        /// No SuperMetroidSNESRecomp in the zip.
        case missingExecutable
        /// Moving the files into place failed (disk full, permissions).
        case copyFailed(String)
    }

    /// What the launcher records about a profile, next to its game folder.
    public struct Info: Codable, Equatable, Sendable {
        public var version: String
        public var installedAt: Date
        /// The ROM the profile was set up with.
        public var romSHA256: String
        /// The version kept in `previous/` by the last update, for Roll Back (S-031).
        public var previousVersion: String?

        public init(version: String, installedAt: Date = .now, romSHA256: String, previousVersion: String? = nil) {
            self.version = version
            self.installedAt = installedAt
            self.romSHA256 = romSHA256
            self.previousVersion = previousVersion
        }

        public static func read(from profile: URL) -> Info? {
            guard let data = try? Data(contentsOf: profile.appending(path: "profile.json")) else { return nil }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try? decoder.decode(Info.self, from: data)
        }

        func write(to profile: URL) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(self).write(to: profile.appending(path: "profile.json"), options: .atomic)
        }
    }

    /// Unpacks `zip` into `profile/game/` and writes `profile/profile.json`.
    /// `profile` is replaced only once the new game folder is complete.
    @discardableResult
    public static func build(zip: URL, profile: URL, info: Info) async throws(Failure) -> URL {
        let fm = FileManager.default
        let staging = profile.deletingLastPathComponent().appending(path: profile.lastPathComponent + ".partial", directoryHint: .isDirectory)
        try? fm.removeItem(at: staging)
        var finished = false
        defer { if !finished { try? fm.removeItem(at: staging) } }
        _ = try await unpack(zip, into: staging)
        do {
            try info.write(to: staging)
            // Swapped in one step, so a failure keeps the old profile whole; never remove it first (removeItem
            // stops halfway at a file it can't delete, after the saves have gone).
            if fm.fileExists(atPath: profile.path) {
                // The old profile is kept aside until the swap is done, then deleted as far as it can be:
                // a file that can't go stays in "<name>.old", never in the new profile.
                let old = profile.deletingLastPathComponent().appending(path: profile.lastPathComponent + ".old", directoryHint: .isDirectory)
                try? fm.removeItem(at: old)
                _ = try fm.replaceItemAt(profile, withItemAt: staging, backupItemName: old.lastPathComponent, options: .withoutDeletingBackupItem)
                try? fm.removeItem(at: old)
            } else {
                try fm.moveItem(at: staging, to: profile)
            }
        } catch {
            throw .copyFailed("\(error)")
        }
        finished = true
        return profile.appending(path: "game", directoryHint: .isDirectory)
    }

    /// Unpacks `zip` into `staging/game/` (created, and left to the caller to remove on failure),
    /// checks it holds the game, and returns that folder.
    static func unpack(_ zip: URL, into staging: URL) async throws(Failure) -> URL {
        let fm = FileManager.default
        let entries: [String]
        do { entries = try Zip.names(zip) } catch { throw .unreadableZip }
        let root = try commonRoot(of: entries)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            throw .copyFailed("\(error)")
        }
        let unpacked = staging.appending(path: "unpacked", directoryHint: .isDirectory)
        // ArchiveKit keeps the executable bit and links, and refuses a link that points out of the folder.
        do {
            try await Zip.unpack(zip, into: unpacked)
        } catch ArchiveError.unsafeEntry(let name) {
            throw .unsafePath(name)
        } catch {
            throw .unreadableZip
        }
        let top = root.isEmpty ? unpacked : unpacked.appending(path: root, directoryHint: .isDirectory)
        let game = staging.appending(path: "game", directoryHint: .isDirectory)
        do { try fm.moveItem(at: top, to: game) } catch { throw .copyFailed("\(error)") }
        try? fm.removeItem(at: unpacked)

        let binary = game.appending(path: executable)
        guard fm.isExecutableFile(atPath: binary.path) else { throw .missingExecutable }
        clearQuarantine(in: game)
        return game
    }

    /// The one folder every entry sits in ("supermetroid-0.4.6-macos-arm64/"), or "" when there isn't one.
    /// Refuses an entry that would land outside the folder it's unpacked into.
    static func commonRoot(of entries: [String]) throws(Failure) -> String {
        guard !entries.isEmpty else { throw .unreadableZip }
        for entry in entries {
            let parts = entry.split(separator: "/", omittingEmptySubsequences: false)
            if entry.hasPrefix("/") || entry.hasPrefix("~") || entry.contains("\\") || parts.contains("..") {
                throw .unsafePath(entry)
            }
        }
        let firsts = Set(entries.map { $0.split(separator: "/", maxSplits: 1).first.map(String.init) ?? $0 })
        guard firsts.count == 1, let only = firsts.first, entries.allSatisfy({ $0.hasPrefix(only + "/") }) else { return "" }
        return only + "/"
    }

    /// Removes com.apple.quarantine from every file, so macOS never asks before the game opens.
    /// A download by the launcher has none; this covers a zip the player brought in another way.
    static func clearQuarantine(in folder: URL) {
        let paths = [folder.path] + (FileManager.default.subpaths(atPath: folder.path) ?? []).map { folder.path + "/" + $0 }
        for path in paths { removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }

    /// True when the file carries com.apple.quarantine.
    public static func isQuarantined(_ file: URL) -> Bool {
        getxattr(file.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }
}
