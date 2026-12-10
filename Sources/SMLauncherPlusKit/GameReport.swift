import Foundation
import LauncherKit
import ProcessKit

/// Why the game stopped, and the bug report the game's README asks for (S-005).
/// README, "Reporting a gameplay problem": the session log, every matching `logs/sm-replay-*` file,
/// `last_run_report.json`, and any `crash_report_*.json` or `crash_minidump_*.dmp`. Never the ROM.
public enum GameReport {
    /// The crash files in the game folder now. Compared before and after a run.
    public static func crashFiles(in game: URL) -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: game.path)) ?? []
        return Set(names.filter(isCrashFile))
    }

    static func isCrashFile(_ name: String) -> Bool {
        (name.hasPrefix("crash_report_") && name.hasSuffix(".json")) || (name.hasPrefix("crash_minidump_") && name.hasSuffix(".dmp"))
    }

    /// An exit code other than 0, or a crash file the run left, is a failure. Stop is never one:
    /// the player asked for it, whatever code the game quit with.
    public static func isFailure(status: Int32, stoppedByUser: Bool, crashFilesBefore: Set<String>, after: Set<String>) -> Bool {
        if stoppedByUser { return false }
        return status != 0 || !after.subtracting(crashFilesBefore).isEmpty
    }

    /// What goes in the report for one run: the launcher's capture of the session log, the replay files of
    /// that process (their names carry its pid), any `logs/sm-*.log` of that process, the run report and crash files.
    public static func files(game: URL, sessionLog: URL?, pid: Int32) -> [URL] {
        let fm = FileManager.default
        var files: [URL] = []
        if let sessionLog, fm.fileExists(atPath: sessionLog.path) { files.append(sessionLog) }
        let logs = game.appending(path: "logs", directoryHint: .isDirectory)
        let marker = "-\(pid)-"
        for name in ((try? fm.contentsOfDirectory(atPath: logs.path)) ?? []).sorted()
        where name.hasPrefix("sm-") && name.contains(marker) {
            files.append(logs.appending(path: name))
        }
        for name in ((try? fm.contentsOfDirectory(atPath: game.path)) ?? []).sorted()
        where name == "last_run_report.json" || isCrashFile(name) {
            files.append(game.appending(path: name))
        }
        return files.filter { !isROM($0) }
    }

    /// A ROM never goes in a report, whatever it's called.
    static func isROM(_ url: URL) -> Bool {
        ["sfc", "smc", "swc", "fig", "zip", "7z"].contains(url.pathExtension.lowercased())
    }

    public enum Failure: Error, Equatable, Sendable {
        case nothingToReport
        case zipFailed
    }

    /// Zips `files` with `about` as about.txt into `folder`, named "SuperMetroidRecomp report <date>.zip".
    public static func makeZip(files: [URL], about: String, in folder: URL, date: Date = .now) throws(Failure) -> URL {
        let fm = FileManager.default
        guard !files.isEmpty else { throw .nothingToReport }
        let stamp = date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: "-")
        var zip = folder.appending(path: "SuperMetroidRecomp report \(stamp).zip")
        var n = 2
        while fm.fileExists(atPath: zip.path) {
            zip = folder.appending(path: "SuperMetroidRecomp report \(stamp) \(n).zip")
            n += 1
        }
        let staging = fm.temporaryDirectory.appending(path: "SMLauncherPlus-report-\(UUID())", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try Data(about.utf8).write(to: staging.appending(path: "about.txt"))
        } catch { throw .zipFailed }
        // -j: the files side by side, without the player's folder names. -q quiet.
        let output: Shell.Output
        do {
            output = try Shell.runSync("/usr/bin/zip", ["-q", "-j", zip.path, staging.appending(path: "about.txt").path] + files.map(\.path),
                                       options: Shell.Options(stdout: .discard, stderr: .discard))
        } catch { throw .zipFailed }
        guard output.succeeded else {
            try? fm.removeItem(at: zip)
            throw .zipFailed
        }
        return zip
    }

    /// Reads the game's own output ("[host +0.083s] renderer initialized", "[mods] …", plain lines) with
    /// LauncherKit's parser, which leaves out a time like "+infs" instead of crashing.
    public static let parser = GameLog.Parser()
}
