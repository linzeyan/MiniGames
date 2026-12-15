import Foundation

/// One painting on the wall, as `tools/make_gallery.py` wrote it into
/// `gallery_manifest.json`: what it is, where the image came from and under
/// which license.
nonisolated struct Painting: Codable, Equatable, Identifiable {
    nonisolated struct Text: Codable, Equatable {
        let zh: String
        let en: String

        /// The app's language: English when the app runs in English.
        var current: String { GalleryCatalog.isEnglish ? en : zh }
    }

    let id: String
    let title: Text
    let artist: Text
    let artistDied: Int
    let year: Text
    let museum: Text
    let accession: String
    let source: String
    let imageURL: String
    let license: String
    let licenseURL: String
    let about: Text
    let width: Int
    let height: Int

    var aspect: Double { Double(width) / Double(height) }
    var imageName: String { "gallery_\(id).avif" }
    var thumbName: String { "gallery_\(id)_thumb.jpg" }

    /// "CC0 1.0" / "Public Domain Mark 1.0", as the credits name them.
    var licenseName: String { license == "CC0" ? "CC0 1.0" : "Public Domain Mark 1.0" }
}

nonisolated enum GalleryCatalog {
    static let paintings: [Painting] = {
        guard let url = Bundle.main.url(forResource: "gallery_manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Painting].self, from: data) else { return [] }
        return list
    }()

    static let ids = Set(paintings.map(\.id))

    static func painting(_ id: String) -> Painting? { paintings.first { $0.id == id } }

    static var isEnglish: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("en") == true }
}

/// Masterpiece Jigsaw's save: the paintings hung on the wall and every
/// half-done board, by painting and tier. The record (paintings collected)
/// also goes to `ScoreStore`.
nonisolated struct GallerySave: GameSave, Equatable {
    static let schema = 1
    static var initial: GallerySave { GallerySave(collected: [], boards: [:]) }

    /// A board in progress: the cut itself and the pieces already home.
    nonisolated struct Board: Codable, Equatable {
        let painting: String
        let tier: Int
        let cols: Int
        let rows: Int
        let knobs: String
        let seed: Int
        var placed: [Int]
        var touched: Date?
    }

    static let maxBoards = 40

    /// Painting ids, sorted.
    var collected: [String]
    /// Keyed by `key(painting:tier:)`.
    var boards: [String: Board]

    static func key(painting: String, tier: Int) -> String { "\(painting).\(tier)" }

    var record: Int { collected.count }

    func board(painting: String, tier: Int) -> Board? { boards[Self.key(painting: painting, tier: tier)] }

    mutating func store(_ session: GalleryRules.Session, at now: Date = .now) {
        var board = session.board
        board.touched = now
        boards[Self.key(painting: session.painting, tier: session.tier)] = board
        keepRecentBoards()
    }

    /// Past `maxBoards`, the boards left alone longest go.
    private mutating func keepRecentBoards() {
        guard boards.count > Self.maxBoards else { return }
        let recent = boards.sorted {
            ($0.value.touched ?? .distantPast, $0.key) > ($1.value.touched ?? .distantPast, $1.key)
        }
        boards = Dictionary(uniqueKeysWithValues: recent.prefix(Self.maxBoards).map { ($0.key, $0.value) })
    }

    /// The picture is done: it hangs on the wall and its board is cleared.
    mutating func collect(_ session: GalleryRules.Session) {
        boards[Self.key(painting: session.painting, tier: session.tier)] = nil
        collected = Array(Set(collected).union([session.painting])).sorted()
    }

    /// Collections are a union; a board both devices have keeps every piece
    /// either placed, as long as it's the same cut.
    static func merge(newer: GallerySave, older: GallerySave) -> GallerySave {
        var boards = older.boards
        for (key, board) in newer.boards {
            if var other = boards[key], other.cols == board.cols, other.rows == board.rows,
               other.knobs == board.knobs, other.seed == board.seed {
                other.placed = Array(Set(other.placed).union(board.placed)).sorted()
                other.touched = [other.touched, board.touched].compactMap { $0 }.max()
                boards[key] = other
            } else {
                boards[key] = board
            }
        }
        var merged = GallerySave(collected: Array(Set(newer.collected).union(older.collected)).sorted(), boards: boards)
        merged.keepRecentBoards()
        return merged
    }

    /// A painting a later version took down drops out, and so does a board
    /// that no longer makes a valid cut.
    mutating func dropUnknownContent() {
        let known = GalleryCatalog.ids
        collected = collected.filter(known.contains)
        boards = boards.filter { key, board in
            key == Self.key(painting: board.painting, tier: board.tier) && known.contains(board.painting)
                && GalleryRules.Session(board: board) != nil
        }
    }
}
