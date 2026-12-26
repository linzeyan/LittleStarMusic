import Foundation

struct LibrarySong: Identifiable, Equatable {
    let id: String
    let song: Song
    let isMine: Bool
}

@MainActor
final class SongLibrary: ObservableObject {
    @Published private(set) var mine: [LibrarySong] = []
    let builtIn: [LibrarySong]
    private let folder: URL

    init(folder: URL? = nil) {
        self.folder =
            folder
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Songs", isDirectory: true)
        builtIn = Self.songs(in: Bundle.main.url(forResource: "Songs", withExtension: nil), isMine: false)
        reload()
    }

    func songs(for instrument: Instrument) -> [LibrarySong] {
        (mine + builtIn).filter { instrument == .keyboard || $0.song.hasGuitar }
    }

    func text(of id: String) -> String? {
        try? String(contentsOf: url(id), encoding: .utf8)
    }

    func save(_ text: String, id: String?) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: url(id ?? UUID().uuidString), atomically: true, encoding: .utf8)
        reload()
    }

    func delete(_ id: String) throws {
        try FileManager.default.removeItem(at: url(id))
        mine.removeAll { $0.id == id }
    }

    private func url(_ id: String) -> URL { folder.appendingPathComponent(id + ".txt") }

    private func reload() { mine = Self.songs(in: folder, isMine: true) }

    private static func songs(in folder: URL?, isMine: Bool) -> [LibrarySong] {
        guard let folder,
            let files = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.creationDateKey])
        else { return [] }
        let texts = files.filter { $0.pathExtension == "txt" }
        let ordered =
            isMine
            ? texts.sorted { created($0) > created($1) }
            : texts.sorted { $0.lastPathComponent < $1.lastPathComponent }
        return ordered.compactMap { file in
            guard let text = try? String(contentsOf: file, encoding: .utf8), let song = try? SongParser.parse(text)
            else { return nil }
            return LibrarySong(id: file.deletingPathExtension().lastPathComponent, song: song, isMine: isMine)
        }
    }

    private static func created(_ file: URL) -> Date {
        (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }
}
