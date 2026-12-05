import Foundation
import Testing
@testable import SMLauncherPlusKit

/// S-050. Empty files stand in for the player's art: no picture is ever in the repo.
@Suite struct GameArtTests {
    static func media(_ files: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "GameArtTests-\(UUID())", directoryHint: .isDirectory)
        for file in files {
            let url = root.appending(path: file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        return root
    }

    @Test func esDEMediaIsFoundByTheROMsName() throws {
        let root = try Self.media([
            "fanart/My Super Metroid.jpg",
            "screenshots/My Super Metroid.png",
            "logos/My Super Metroid.png",
            "2dboxes/My Super Metroid.heic",
            "manuals/My Super Metroid.pdf",
            "fanart/Super Metroid (Japan, USA) (En,Ja).jpg",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(romFile: "My Super Metroid.zip", in: [root])
        #expect(art.backdrop?.lastPathComponent == "My Super Metroid.jpg" && art.backdrop?.pathComponents.contains("fanart") == true)
        #expect(art.logo?.pathComponents.contains("logos") == true && art.box?.pathExtension == "heic" && art.manual?.pathExtension == "pdf")
    }

    @Test func aRenamedROMStillFindsArtByTheReleaseName() throws {
        let root = try Self.media(["covers/Super Metroid (Japan, USA) (En,Ja).png", "screenshots/Super Metroid (Japan, USA) (En,Ja).png"])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(romFile: "sm.sfc", in: [root])
        #expect(art.box != nil && art.backdrop?.pathComponents.contains("screenshots") == true && art.logo == nil)
    }

    @Test func theROMsNameInsideItsZipIsTried() throws {
        let root = try Self.media(["logos/Super Metroid (U).png"])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(GameArt.find(romFile: "roms.zip", member: "Super Metroid (U).sfc", in: [root]).logo != nil)
    }

    @Test func retroArchThumbnailsAreFound() throws {
        let root = try Self.media(["Named_Boxarts/Super Metroid (USA).png", "Named_Snaps/Super Metroid (USA).png"])
        defer { try? FileManager.default.removeItem(at: root) }
        let art = GameArt.find(romFile: nil, in: [root])
        #expect(art.box != nil && art.backdrop != nil)
        #expect(GameArt.names(romFile: "A: B.sfc").contains("A_ B"))
    }

    @Test func theFirstFolderWithArtWinsAndNothingIsEmpty() throws {
        let empty = try Self.media(["fanart/Other Game.png"])
        let full = try Self.media(["logos/Super Metroid.png"])
        defer { try? FileManager.default.removeItem(at: empty); try? FileManager.default.removeItem(at: full) }
        let missing = URL(fileURLWithPath: "/nonexistent-\(UUID())")
        #expect(GameArt.find(romFile: nil, in: [missing, empty, full]).logo != nil)
        #expect(GameArt.find(romFile: nil, in: [missing, empty]).isEmpty)
    }

    @Test func theStandardRootsAreTheSNESFolders() {
        let roots = GameArt.standardRoots(home: URL(fileURLWithPath: "/Users/player")).map(\.path)
        #expect(roots.first == "/Users/player/Emulation/Media/snes")
        #expect(roots.contains("/Users/player/Library/Application Support/RetroArch/thumbnails/Nintendo - Super Nintendo Entertainment System"))
    }
}
