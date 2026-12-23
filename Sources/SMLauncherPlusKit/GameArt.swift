import CoreGraphics
import Foundation
import LauncherKit
import PictureKit

public typealias GameArt = LauncherKit.GameArt

public extension GameArt {
    /// The names the supported ROM goes by in front-ends: No-Intro first, then GoodSNES and plain.
    static let releaseNames = [
        "Super Metroid (Japan, USA) (En,Ja)",
        "Super Metroid (USA)",
        "Super Metroid (JU) [!]",
        "Super Metroid",
    ]

    /// Where front-ends keep Super Nintendo media, in the player's home folder. Missing ones are skipped.
    static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        standardRoots(
            systems: ["snes"],
            retroArchSystems: ["Nintendo - Super Nintendo Entertainment System"],
            home: home
        )
    }

    /// The names the game's files may have: the player's ROM file name first (front-ends name media after
    /// it), then the ROM's name inside its zip, then the release names. RetroArch writes &*/:`<>?\| as _.
    static func names(romFile: String?, member: String? = nil) -> [String] {
        candidateNames(romFiles: [romFile, member].compactMap { $0 }, releaseNames: releaseNames)
    }

    /// The first root that has anything for the game wins, so art from two front-ends is never mixed.
    static func find(romFile: String?, member: String? = nil, in roots: [URL]) -> GameArt {
        find(
            romFiles: [romFile, member].compactMap { $0 },
            releaseNames: releaseNames,
            in: roots,
            imageExtensions: PictureFile.imageExtensions
        )
    }

    /// A picture decoded at most `maxPixels` on its long side, off the main thread, straight from the
    /// player's file. Nothing is written anywhere.
    static func image(at url: URL, maxPixels: Int) -> CGImage? {
        Pictures.thumbnail(at: url, maxPixels: maxPixels)
    }
}
