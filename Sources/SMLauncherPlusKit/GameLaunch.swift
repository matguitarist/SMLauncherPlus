import DownloadKit
import Foundation
import LauncherKit

/// How the launcher starts SuperMetroidRecomp (S-004).
public enum GameLaunch {
    /// Straight into the game with the player's ROM and the profile's config.ini,
    /// skipping the game's own launcher (checked in the self-test: it reaches the title screen).
    public static func arguments(rom: URL, config: URL, extra: [String] = []) -> [String] {
        ["--rom", rom.path, "--no-launcher", "--config", config.path] + extra
    }

    /// The game reads only a plain .sfc on disk (a pipe is refused: it checks the size first).
    /// A plain, unheadered ROM file is passed where it is. A zipped or headered one is unpacked with LauncherKit's
    /// `TemporaryROM` into a private folder under `root` (mode 700) for this run only; `discard` deletes it when
    /// the game quits, `TemporaryROM.removeLeftovers` at the next launch. The owner's rule: never a lasting copy (CLAUDE.md).
    public enum ROMProblem: Error, Equatable, Sendable {
        /// The ROM isn't where it was (moved, renamed, disk unplugged).
        case missing
        /// It's there but no longer the checked ROM.
        case changed
        /// The temporary copy couldn't be written.
        case unwritable
    }

    /// Prepares the ROM for one run. `sha256` is the hash it had when it was checked.
    public static func prepareROM(_ rom: ROMCheck.ROM, root: URL) async throws(ROMProblem) -> TemporaryROM {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rom.url.path) else { throw .missing }
        if rom.kind == .file, !rom.headered {
            return .inPlace(rom.url)
        }
        guard var bytes = try? await ROMCheck.read(rom.member, in: rom.url, kind: rom.kind) else { throw .missing }
        if rom.headered, bytes.count % 1024 == 512 { bytes = bytes.dropFirst(512) }
        let hash = SHA256Hex.of(bytes)
        guard hash == rom.sha256 else { throw .changed }

        do { return try TemporaryROM.write(bytes, name: "Super Metroid.sfc", root: root) } catch { throw .unwritable }
    }
}
