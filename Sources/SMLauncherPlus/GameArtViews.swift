import AppKit
import SMLauncherPlusKit
import SwiftUI

/// S-050: the player's own art for the game, found in their front-end's media folder and read in place.
/// Ported from Metroid Advance Launcher Plus (S-043 there).
extension AppModel {
    static let showsArtKey = "showsGameArt"
    static let artFolderKey = "gameArtFolder"

    /// Where to look: the folder the player chose, then the usual front-end folders. Test and snapshot
    /// runs look only at their own placeholder art, never at the owner's.
    var artRoots: [URL] {
        if Store.isOverridden { return [DataFolder.url.appending(path: "SeedArt/snes", directoryHint: .isDirectory)] }
        return (artFolder.map { [$0] } ?? []) + GameArt.standardRoots()
    }

    /// Looks again for the game's art, by its ROM's file name and its release names.
    func refreshArt() {
        guard showsArt else { gameArt = GameArt(); return }
        let roots = artRoots
        let romFile = rom?.url.lastPathComponent
        let member = rom.map(\.member).flatMap { $0.isEmpty ? nil : $0 }
        Task {
            let found = await Task.detached(priority: .utility) { GameArt.find(romFile: romFile, member: member, in: roots) }.value
            gameArt = found
            if !found.isEmpty {
                log.post(.debug, "Art: \([found.backdrop, found.logo, found.box, found.manual].compactMap { $0 }.count) files in \(found.backdrop?.deletingLastPathComponent().deletingLastPathComponent().path ?? "")", source: "Art")
            }
        }
    }
}

/// Decoded pictures, kept in memory only. Never written anywhere.
@MainActor final class ArtCache {
    static let shared = ArtCache()
    private var images: [String: CGImage] = [:]

    func image(_ url: URL, maxPixels: Int) async -> CGImage? {
        let key = "\(maxPixels)|\(url.path)"
        if let image = images[key] { return image }
        let image = await Task.detached(priority: .utility) { GameArt.image(at: url, maxPixels: maxPixels) }.value
        if images.count > 40 { images.removeAll() }
        images[key] = image
        return image
    }
}

/// One of the player's pictures, loaded off the main thread.
struct ArtImage: View {
    let url: URL
    let maxPixels: Int
    var contentMode: ContentMode = .fit
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: contentMode)
            } else {
                Color.clear
            }
        }
        .task(id: url) { image = await ArtCache.shared.image(url, maxPixels: maxPixels) }
    }
}

/// The game's fan art behind its Play page, faded into the window.
struct ArtBackdrop: View {
    let url: URL

    var body: some View {
        Color.clear
            .overlay { ArtImage(url: url, maxPixels: 1600, contentMode: .fill).opacity(0.45) }
            .overlay {
                LinearGradient(colors: [Color(nsColor: .windowBackgroundColor).opacity(0.35), Color(nsColor: .windowBackgroundColor)],
                               startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Settings › General › Game Art: on or off, and which folder.
struct GameArtSection: View {
    @Environment(AppModel.self) private var model
    @State private var choosing = false

    var body: some View {
        @Bindable var model = model
        Section {
            Toggle("Show my game art", isOn: $model.showsArt)
            LabeledContent("Folder") {
                HStack {
                    Text(verbatim: model.artFolder.map { $0.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~") }
                         ?? String(localized: "Found automatically"))
                        .truncationMode(.middle)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                    Button("Choose…") { choosing = true }
                    if model.artFolder != nil {
                        Button("Automatic") { model.artFolder = nil }
                    }
                }
            }
            .disabled(!model.showsArt)
        } header: {
            Text("Game Art")
        } footer: {
            Text("Box art, logo, fan art and manual from your emulation front-end's media folder for Super Nintendo, such as ~/Emulation/Media/snes or ES-DE's. They're read where they are, never copied.")
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.artFolder = url }
        }
    }
}
