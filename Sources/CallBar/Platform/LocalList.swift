import Foundation

enum ListReadIssue: Error, Equatable {
    case unreadable
    case newerVersion(Int)

    func message(for list: StoredListKind) -> String {
        switch self {
        case .unreadable: return "Couldn’t read \(list.displayName). Retry to reload the file."
        case .newerVersion: return "A newer version of CallBar saved \(list.displayName). Update CallBar to open it."
        }
    }
}

enum StoredListKind {
    case favorites
    case recents

    var displayName: String {
        switch self {
        case .favorites: return "Favorites"
        case .recents: return "Recents"
        }
    }
}

private struct ListFileHeader: Decodable {
    let schemaVersion: Int
}

private struct ListFile<Entry: Codable>: Codable {
    let schemaVersion: Int
    let entries: [Entry]
}

struct LocalList<Entry: Codable & Identifiable> {
    let url: URL
    private let validateEntries: ([Entry]) throws -> Void
    private let schemaVersion: Int
    private(set) var entries: [Entry] = []
    private(set) var readIssue: ListReadIssue?

    init(url: URL, schemaVersion: Int = 1, validate: @escaping ([Entry]) throws -> Void) {
        self.url = url
        self.schemaVersion = schemaVersion
        self.validateEntries = validate
        reload()
    }

    mutating func reload() {
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .secondsSince1970
            let version = try decoder.decode(ListFileHeader.self, from: data).schemaVersion
            guard version <= schemaVersion else { throw ListReadIssue.newerVersion(version) }
            guard version >= 1 else { throw ListReadIssue.unreadable }
            // Favorites v2 gives the existing array order meaning and keeps the v1 record layout.
            let file = try decoder.decode(ListFile<Entry>.self, from: data)
            try validate(file.entries)
            entries = file.entries
            readIssue = nil
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            entries = []
            readIssue = nil
        } catch {
            readIssue = error as? ListReadIssue ?? .unreadable
        }
    }

    mutating func commit(_ updated: [Entry]) throws {
        if let readIssue { throw readIssue }
        try validate(updated)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(ListFile(schemaVersion: schemaVersion, entries: updated))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        entries = updated
    }

    private func validate(_ entries: [Entry]) throws {
        guard Set(entries.map(\.id)).count == entries.count else { throw ListReadIssue.unreadable }
        try validateEntries(entries)
    }
}
