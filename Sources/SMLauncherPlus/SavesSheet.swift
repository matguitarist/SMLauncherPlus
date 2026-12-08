import AppKit
import AppShellUpdates
import SMLauncherPlusKit
import SwiftUI

extension DataFolder {
    /// `Backups/<profile id>/`: zipped copies of a profile's saves (S-033).
    static func backups(for profile: UUID) -> URL {
        url.appending(path: "Backups/\(profile.uuidString)", directoryHint: .isDirectory)
    }
}

extension SaveBackup.Failure {
    var message: String {
        switch self {
        case .noSaves: String(localized: "This profile has no saves yet. Play and save once, then back up.")
        case .notABackup: String(localized: "This zip has no Super Metroid saves in it.")
        case .failed(let reason): String(localized: "Unable to finish: \(reason)")
        }
    }
}

/// S-033: back up a profile's saves, restore one, and a backup before each update.
/// Ported from AM2R Launcher Plus.
extension AppModel {
    /// Profile › Back Up Saves (⌘B): opens the Saves sheet and makes a backup there.
    func startBackup(_ profile: Profile) {
        backupsFor = profile
        Task { _ = await backUpSaves(profile) }
    }

    /// Zips the profile's `saves/` into Backups/<id>/. `label` marks automatic ones ("before update to 0.4.11").
    @discardableResult
    func backUpSaves(_ profile: Profile, label: String? = nil) async -> URL? {
        guard !backingUp else { return nil }
        backingUp = true
        defer { backingUp = false }
        backupError = nil
        backupMessage = nil
        let saves = SaveLayout.superMetroid.saves(game: profile.gameFolder), folder = DataFolder.backups(for: profile.uuid), name = profile.name
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<URL, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) { return .success(try await SaveBackup(.superMetroid).backup(saves: saves, into: folder, profileName: name, label: label)) } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let zip):
            log.post(.info, "Backed up the saves of \(name) to \(zip.path)", source: "Backups")
            if label == nil { backupMessage = String(localized: "Backed up as \(zip.deletingPathExtension().lastPathComponent).") }
            return zip
        case .failure(let failure):
            log.post(.error, "Back up \(name): \(failure)", source: "Backups")
            backupError = failure.message
            return nil
        }
    }

    /// Puts a backup back. The current saves are backed up first ("before restore"), so a restore can be undone.
    @discardableResult
    func restoreSaves(_ profile: Profile, from zip: URL) async -> Bool {
        guard game?.profileID != profile.uuid, !backingUp else { return false }
        let saves = SaveLayout.superMetroid.saves(game: profile.gameFolder)
        let hasSaves = ProfileFiles(.superMetroid).hasSaves(game: profile.gameFolder)
        if hasSaves, await backUpSaves(profile, label: String(localized: "before restore")) == nil { return false }
        backingUp = true
        defer { backingUp = false }
        let scoped = zip.startAccessingSecurityScopedResource()
        defer { if scoped { zip.stopAccessingSecurityScopedResource() } }
        let result = await Task.detached(priority: .userInitiated) { () async -> Result<Void, SaveBackup.Failure> in
            do throws(SaveBackup.Failure) { return .success(try await SaveBackup(.superMetroid).restore(zip, into: saves)) } catch { return .failure(error) }
        }.value
        switch result {
        case .success:
            log.post(.info, "Restored the saves of \(profile.name) from \(zip.path)", source: "Backups")
            backupMessage = hasSaves
                ? String(localized: "Restored \(zip.deletingPathExtension().lastPathComponent). The saves from before are in the list, marked “before restore”.")
                : String(localized: "Restored \(zip.deletingPathExtension().lastPathComponent).")
            return true
        case .failure(let failure):
            log.post(.error, "Restore \(profile.name) from \(zip.lastPathComponent): \(failure)", source: "Backups")
            backupError = failure.message
            return false
        }
    }
}

/// The save backups of one profile (S-033), in LauncherKitUI's sheet: back up now, restore one (asks first),
/// restore from a zip.
struct SavesSheet: View {
    @Environment(AppModel.self) private var model
    let profile: Profile

    private var playingThis: Bool { model.game?.profileID == profile.uuid }

    var body: some View {
        SaveBackupsSheet(profileName: profile.name, folder: DataFolder.backups(for: profile.uuid), layout: .superMetroid,
                         isPlaying: playingThis, isBusy: model.backingUp,
                         message: model.backupMessage, error: model.backupError,
                         backUp: { await model.backUpSaves(profile) },
                         restore: { await model.restoreSaves(profile, from: $0) })
    }
}
