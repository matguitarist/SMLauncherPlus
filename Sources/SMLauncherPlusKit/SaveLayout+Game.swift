@_exported import LauncherKit

// Profile names, copying a profile, keeping its saves, and save backups come from LauncherKit (S-032, S-033).

public extension SaveLayout {
    /// Super Metroid writes its battery save as save.srm (and keeps save.srm.bak) in `saves/`. The player's settings
    /// and the preloaded mods' state are kept beside the saves when a profile is deleted. A copy leaves out the build
    /// kept for Roll Back, and an update or roll back still in progress.
    static let superMetroid = SaveLayout(
        folder: "saves",
        settings: ["config.ini", "keybinds.ini", "controllers.json", "sm-video.ini", "mods/preloaded/state.toml"],
        isBackup: { names in names.contains { $0.hasSuffix(".srm") || $0.hasSuffix(".srm.bak") } },
        notCopied: ["previous", "update.partial", "rollback.partial"])
}
