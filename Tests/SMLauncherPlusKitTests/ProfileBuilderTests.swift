import Foundation
import ProcessKit
import Testing
@testable import SMLauncherPlusKit

/// S-003. A made-up release zip stands in for the real one: a top folder with a shell script
/// named like the game, its libs and a config.ini.
@Suite struct ProfileBuilderTests {
    static func tempFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ProfileBuilderTests-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Zips `files` (path -> contents) under `top/` with /usr/bin/zip, keeping links as links.
    static func makeZip(in folder: URL, top: String = "supermetroid-0.4.6-macos-arm64", files: [String: String],
                        executable: Bool = true, links: [String: String] = [:]) throws -> URL {
        let source = folder.appending(path: "source", directoryHint: .isDirectory)
        let base = source.appending(path: top, directoryHint: .isDirectory)
        for (path, contents) in files {
            let file = base.appending(path: path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: file)
        }
        if executable {
            let game = base.appending(path: ProfileBuilder.executable)
            try Data("#!/bin/sh\necho game\n".utf8).write(to: game)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: game.path)
        }
        for (path, target) in links {
            try FileManager.default.createSymbolicLink(atPath: base.appending(path: path).path, withDestinationPath: target)
        }
        let zip = folder.appending(path: "release.zip")
        try Shell.runSync("/usr/bin/zip", ["-q", "-r", "-y", zip.path, top], in: source).check()
        try FileManager.default.removeItem(at: source)
        return zip
    }

    @Test func theZipUnpacksIntoTheProfilesGameFolder() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = try Self.makeZip(in: folder, files: ["config.ini": "[General]\n", "libs/libpng16.16.dylib": "png"])
        let profile = folder.appending(path: "Profiles/ABC", directoryHint: .isDirectory)
        let info = ProfileBuilder.Info(version: "0.4.6", installedAt: Date(timeIntervalSince1970: 1_800_000_000), romSHA256: SupportedROM.sha256)
        let game = try await ProfileBuilder.build(zip: zip, profile: profile, info: info)

        #expect(game == profile.appending(path: "game", directoryHint: .isDirectory))
        #expect(FileManager.default.isExecutableFile(atPath: game.appending(path: "SuperMetroidSNESRecomp").path))
        #expect(FileManager.default.fileExists(atPath: game.appending(path: "libs/libpng16.16.dylib").path))
        #expect(FileManager.default.fileExists(atPath: game.appending(path: "config.ini").path))
        #expect(ProfileBuilder.Info.read(from: profile) == info)
        #expect(!ProfileBuilder.isQuarantined(game.appending(path: "SuperMetroidSNESRecomp")))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Profiles").path) == ["ABC"])
    }

    @Test func pathsThatEscapeTheFolderAreRefused() async throws {
        #expect(throws: ProfileBuilder.Failure.unsafePath("a/../../evil")) { try ProfileBuilder.commonRoot(of: ["a/", "a/../../evil"]) }
        #expect(throws: ProfileBuilder.Failure.unsafePath("/etc/passwd")) { try ProfileBuilder.commonRoot(of: ["/etc/passwd"]) }
        #expect(throws: ProfileBuilder.Failure.unsafePath("..\\evil")) { try ProfileBuilder.commonRoot(of: ["..\\evil"]) }
        #expect(try ProfileBuilder.commonRoot(of: ["sm/", "sm/game", "sm/libs/a.dylib"]) == "sm/")
        #expect(try ProfileBuilder.commonRoot(of: ["game", "libs/a.dylib"]) == "")
    }

    @Test func aLinkPointingOutsideIsRefusedAndNothingIsKept() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = try Self.makeZip(in: folder, files: ["config.ini": ""], links: ["escape": "/etc"])
        let profile = folder.appending(path: "Profiles/ABC", directoryHint: .isDirectory)
        await #expect(throws: ProfileBuilder.Failure.unsafePath("supermetroid-0.4.6-macos-arm64/escape")) {
            try await ProfileBuilder.build(zip: zip, profile: profile, info: .init(version: "0.4.6", romSHA256: ""))
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Profiles/ABC").path))
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Profiles/ABC.partial").path))
    }

    /// Reinstalling over a profile must never leave it half-deleted: either the new game is in place, or the
    /// old profile is whole. A folder that can't be deleted made removeItem stop halfway, after the saves had gone.
    @Test func aReplaceThatFailsKeepsTheOldProfile() async throws {
        let folder = try Self.tempFolder()
        let profile = folder.appending(path: "Profiles/ABC", directoryHint: .isDirectory)
        let locked = profile.appending(path: "zz-locked", directoryHint: .isDirectory)
        defer {
            for path in [locked.path, folder.appending(path: "Profiles/ABC.old/zz-locked").path] {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            }
            try? FileManager.default.removeItem(at: folder)
        }
        let save = profile.appending(path: "game/saves/save.srm")
        try FileManager.default.createDirectory(at: save.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("save".utf8).write(to: save)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: locked.appending(path: "file"))
        for n in 0..<40 { try Data("\(n)".utf8).write(to: profile.appending(path: "log-\(n).txt")) }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        let zip = try Self.makeZip(in: folder, files: ["config.ini": ""])
        let built = try? await ProfileBuilder.build(zip: zip, profile: profile, info: .init(version: "0.4.6", romSHA256: ""))
        let isNew = ProfileBuilder.Info.read(from: profile)?.version == "0.4.6"
            && FileManager.default.isExecutableFile(atPath: profile.appending(path: "game/SuperMetroidSNESRecomp").path)
        let isOld = FileManager.default.fileExists(atPath: save.path) && ProfileBuilder.Info.read(from: profile) == nil
            && (0..<40).allSatisfy { FileManager.default.fileExists(atPath: profile.appending(path: "log-\($0).txt").path) }
        #expect(built == nil ? isOld : isNew, "half a profile: new \(isNew), old \(isOld)")
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Profiles/ABC.partial").path))
    }

    @Test func aZipWithoutTheGameIsRefused() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let zip = try Self.makeZip(in: folder, files: ["README.md": "hi"], executable: false)
        await #expect(throws: ProfileBuilder.Failure.missingExecutable) {
            try await ProfileBuilder.build(zip: zip, profile: folder.appending(path: "P"), info: .init(version: "1", romSHA256: ""))
        }
        let notZip = folder.appending(path: "not.zip")
        try Data("nope".utf8).write(to: notZip)
        await #expect(throws: ProfileBuilder.Failure.unreadableZip) {
            try await ProfileBuilder.build(zip: notZip, profile: folder.appending(path: "P"), info: .init(version: "1", romSHA256: ""))
        }
    }

    @Test func aQuarantineFlagIsCleared() async throws {
        let folder = try Self.tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "game")
        try Data().write(to: file)
        let flag = "0081;00000000;Safari;"
        _ = flag.withCString { setxattr(file.path, "com.apple.quarantine", $0, strlen($0), 0, XATTR_NOFOLLOW) }
        #expect(ProfileBuilder.isQuarantined(file))
        ProfileBuilder.clearQuarantine(in: folder)
        #expect(!ProfileBuilder.isQuarantined(file))
    }
}
