import Foundation
import LauncherKit

/// Why the game stopped, and the bug report the game's README asks for (S-005).
/// README, "Reporting a gameplay problem": the session log, every matching `logs/sm-replay-*` file,
/// `last_run_report.json`, and any `crash_report_*.json` or `crash_minidump_*.dmp`. Never the ROM.
public enum GameReport {
    /// Crash files, the failure rule and the zip come from LauncherKit's ProblemReport. A ROM never goes in a report,
    /// whatever it's called: the copier formats too.
    public static let problemReport = ProblemReport(excluded: ProblemReport.standardExcluded.union(["swc", "fig"]))

    /// The zip's name: "SuperMetroidRecomp report <date>.zip".
    public static let game = "SuperMetroidRecomp"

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
        where name == "last_run_report.json" || problemReport.isCrashFile(name) {
            files.append(game.appending(path: name))
        }
        return files.filter(problemReport.mayInclude)
    }

    /// Reads the game's own output ("[host +0.083s] renderer initialized", "[mods] …", plain lines) with
    /// LauncherKit's parser, which leaves out a time like "+infs" instead of crashing.
    public static let parser = GameLog.Parser()
}
