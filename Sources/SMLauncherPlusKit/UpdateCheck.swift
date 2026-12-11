import DownloadKit
import Foundation
@_exported import LauncherKit

/// Whether a newer SuperMetroidRecomp release exists (S-030).
/// GitHub is asked at most once a day, and the answer is kept in a small file so the Play page can say so offline.
public enum UpdateCheck {
    public static let interval: TimeInterval = UpdateSchedule.defaultInterval

    /// One release's notes, for What's New.
    public struct Notes: Codable, Equatable, Sendable {
        public var version: String
        public var published: Date?
        public var body: String
        public var page: URL?

        public init(version: String, published: Date?, body: String, page: URL?) {
            self.version = version
            self.published = published
            self.body = body
            self.page = page
        }

        public var versionChanges: VersionChanges {
            VersionChanges(tag: version, published: published, notes: body, page: page)
        }
    }

    /// The newest release when GitHub was last asked, with the notes of recent releases, newest first.
    public struct Latest: Codable, Equatable, Sendable {
        public var release: GameRelease
        public var notes: [Notes]
        public var checkedAt: Date

        public init(release: GameRelease, notes: [Notes], checkedAt: Date) {
            self.release = release
            self.notes = notes
            self.checkedAt = checkedAt
        }

        public var version: String { release.version }

        /// The notes of every release newer than `installed`, newest first.
        public func notes(since installed: String) -> [Notes] {
            notes.filter { ReleaseVersion.isNewer($0.version, than: installed) }
        }
    }

    public static func isDue(lastCheck: Date?, now: Date = .now) -> Bool {
        UpdateSchedule.isDue(lastCheck: lastCheck, interval: interval, now: now)
    }

    /// Asks GitHub for the latest release (with its checksum, as an install would) and recent notes.
    public static func fetch(session: URLSession = .shared, now: Date = .now) async throws(GameRelease.Failure) -> Latest {
        let release = try await GameRelease.latest(session: session)
        let notes = (try? await GameRelease.recentNotes(session: session)) ?? []
        return Latest(release: release, notes: notes, checkedAt: Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down)))
    }

    public static func read(from file: URL) -> Latest? {
        UpdateSchedule.readCache(Latest.self, from: file)
    }

    public static func write(_ latest: Latest, to file: URL) throws {
        try UpdateSchedule.writeCache(latest, to: file)
    }
}

extension GameRelease {
    public static let upstream = UpstreamRepo(owner: owner, repo: repo)

    /// The notes of the last 10 published releases, newest first (one API call).
    static func recentNotes(session: URLSession = .shared) async throws(Failure) -> [UpdateCheck.Notes] {
        do {
            return notes(from: try await GitHubRelease.all(owner: owner, repo: repo, limit: 10, token: nil, options: options(session)))
        } catch {
            throw Failure(error)
        }
    }

    static func notes(from releases: [GitHubRelease]) -> [UpdateCheck.Notes] {
        UpstreamRepo.offered(releases, includePrereleases: false)
            .map { UpdateCheck.Notes(version: $0.version, published: $0.published, body: $0.notes, page: $0.page) }
            .sorted { ReleaseVersion.isNewer($0.version, than: $1.version) }
    }
}
