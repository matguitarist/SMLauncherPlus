import AppShellUpdates
import DownloadKit
import LauncherKitUI
import SMLauncherPlusKit
import SwiftData
import SwiftUI

/// S-030: whether a newer SuperMetroidRecomp exists. Ported from AM2R Launcher Plus: checked at most
/// once a day, the answer kept in the data folder so the banner shows offline too.
extension AppModel {
    func checkForGameUpdate(force: Bool = false) async {
        guard !checkingForUpdates, force || UpdateCheck.isDue(lastCheck: latestUpdate?.checkedAt) else { return }
        guard ((try? context.fetchCount(FetchDescriptor<Profile>())) ?? 0) > 0 else { return }
        checkingForUpdates = true
        defer { checkingForUpdates = false }
        updateCheckMessage = nil
        do {
            let latest = try await UpdateCheck.fetch(session: Self.installSession)
            log.post(.info, "Latest SuperMetroidRecomp: \(latest.version)", source: "Updates")
            latestUpdate = latest
            try? UpdateCheck.write(latest, to: DataFolder.latestUpdate)
            if force, let profile = currentProfile, availableUpdate(for: profile) == nil {
                updateCheckMessage = String(localized: "\(profile.name) has the latest version, \(profile.gameVersion).")
            }
        } catch {
            log.post(.warning, "Update check failed: \(error)", source: "Updates")
            if force { updateCheckMessage = error.message }
        }
    }

    /// Update can start: the current profile has a newer release, the game isn't running, nothing installs.
    var canUpdate: Bool {
        guard let profile = currentProfile, availableUpdate(for: profile) != nil else { return false }
        return !isPlaying && install == nil
    }

    /// Update from the banner, What's New, Settings or the Game menu (S-031).
    func update(_ profile: Profile) {
        sidebar = .play
        showWhatsNew = false
        startInstall(updating: profile)
    }

    /// The newer release for `profile`, or nil when it has the latest one (or nothing was checked yet).
    func availableUpdate(for profile: Profile) -> UpdateCheck.Latest? {
        guard let latestUpdate, ReleaseVersion.isNewer(latestUpdate.version, than: profile.gameVersion) else { return nil }
        return latestUpdate
    }
}

/// "SuperMetroidRecomp 0.4.7 is available" with What's New and Update, on the Play page.
struct UpdateBanner: View {
    @Environment(AppModel.self) private var model
    let latest: UpdateCheck.Latest
    let profile: Profile

    var body: some View {
        @Bindable var model = model
        HStack(spacing: Space.lg) {
            Label(String(localized: "SuperMetroidRecomp \(latest.version) is available"), systemImage: "arrow.down.circle.fill")
                .foregroundStyle(Palette.accentText)
                .fixedSize()
                .gridProbe("update-message", area: "update-banner")
            Spacer(minLength: Space.lg)
            Button("What's New") { model.showWhatsNew = true }
                .help(String(localized: "Read what changed since \(profile.gameVersion)"))
            Button("Update") { model.update(profile) }
                .buttonStyle(.borderedProminent)
                .disabled(model.isPlaying || model.install != nil)
                .help(model.isPlaying ? String(localized: "Quit the game to update")
                                      : String(localized: "Install \(latest.version) in this profile. Your saves, settings and mods stay. (⇧⌘U)"))
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .frame(minWidth: 480)
        .fixedSize()
        .cardBackground(Radius.banner)
        .gridArea("update-banner", inset: Space.md)
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $model.showWhatsNew) {
            LauncherKitUI.WhatsNewSheet(
                title: String(localized: "What's New in SuperMetroidRecomp \(latest.version)"),
                installedVersion: profile.gameVersion,
                versions: latest.notes(since: profile.gameVersion).map(\.versionChanges),
                repo: GameRelease.upstream,
                accentText: Palette.accentText,
                onUpdate: model.isPlaying ? nil : { model.update(profile) }
            )
        }
    }
}
