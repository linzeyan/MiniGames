import Foundation
import Testing
@testable import SmallGame

/// Masterpiece Jigsaw's save and its paintings: a half-done board comes
/// back with the same cut and the same pieces home, two devices never lose
/// each other's paintings or pieces, a painting taken down can't break a
/// save, and every painting shipped is public domain with its source on record.
struct GallerySaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    private func painting(_ id: String) throws -> Painting {
        try #require(GalleryCatalog.painting(id))
    }

    /// Leave halfway, come back: the same pieces are home in the same cut,
    /// and the tray deals the rest in the same order.
    @Test func aHalfDoneBoardComesBackAsItWasLeft() throws {
        let store = store(#function)
        var session = GalleryRules.Session(painting: try painting("great_wave"), tier: 56)
        for piece in session.dealOrder.prefix(23) {
            session.place(piece)
        }
        var save = GallerySave.initial
        save.store(session)
        store.save(save, for: .gallery)
        let loaded = store.load(GallerySave.self, for: .gallery)
        let board = try #require(loaded.board(painting: "great_wave", tier: 56))
        let resumed = try #require(GalleryRules.Session(board: board))
        #expect(resumed == session)
        #expect(resumed.placed.count == 23)
        #expect(resumed.tray(bordersOnly: false) == session.tray(bordersOnly: false))
    }

    @Test func finishingHangsThePaintingAndClearsItsBoard() throws {
        var session = GalleryRules.Session(painting: try painting("milkmaid"), tier: 12)
        var save = GallerySave.initial
        session.place(0)
        save.store(session)
        save.store(GalleryRules.Session(painting: try painting("milkmaid"), tier: 30))
        for piece in 0..<session.cut.count {
            session.place(piece)
        }
        save.collect(session)
        save.collect(session)
        #expect(save.collected == ["milkmaid"])
        #expect(save.record == 1)
        #expect(save.board(painting: "milkmaid", tier: 12) == nil)
        #expect(save.board(painting: "milkmaid", tier: 30) != nil, "the other tier's board stays")
    }

    /// Paintings hung on either device stay hung; a board both devices
    /// worked on keeps every piece either placed.
    @Test func mergeTakesTheUnionOfPaintingsAndPieces() throws {
        let wave = GalleryRules.Session(painting: try painting("great_wave"), tier: 30)
        var phone = wave, tablet = wave
        phone.place(1)
        phone.place(2)
        tablet.place(2)
        tablet.place(7)
        var newer = GallerySave(collected: ["irises"], boards: [:])
        newer.store(phone)
        var older = GallerySave(collected: ["bedroom", "irises"], boards: [:])
        older.store(tablet)
        older.store(GalleryRules.Session(painting: try painting("ginevra"), tier: 99))
        let merged = GallerySave.merge(newer: newer, older: older)
        #expect(merged.collected == ["bedroom", "irises"])
        #expect(merged.board(painting: "great_wave", tier: 30)?.placed == [1, 2, 7])
        #expect(merged.board(painting: "ginevra", tier: 99) != nil)
    }

    @Test func aBoardCutDifferentlyOnTheOtherDeviceKeepsTheNewerOne() throws {
        let session = GalleryRules.Session(painting: try painting("socrates"), tier: 12)
        var newer = GallerySave.initial
        var board = session.board
        board.placed = [0]
        newer.boards[GallerySave.key(painting: "socrates", tier: 12)] = board
        var older = GallerySave.initial
        let other = GallerySave.Board(painting: "socrates", tier: 12, cols: 3, rows: 4,
                                      knobs: String(repeating: "1", count: 17), seed: 5, placed: [3, 4])
        older.boards[GallerySave.key(painting: "socrates", tier: 12)] = other
        #expect(GallerySave.merge(newer: newer, older: older).board(painting: "socrates", tier: 12) == board)
    }

    /// Past the cap, the board left alone longest goes — not the one just
    /// played, and not one the player came back to.
    @Test func theBoardLeftAloneLongestMakesRoom() throws {
        let paintings = Array(GalleryCatalog.paintings.prefix(GallerySave.maxBoards + 1))
        var save = GallerySave.initial
        for (minute, painting) in paintings.dropLast().enumerated() {
            var session = GalleryRules.Session(painting: painting, tier: 12)
            session.place(0)
            save.store(session, at: Date(timeIntervalSince1970: Double(minute) * 60))
        }
        var revisited = GalleryRules.Session(painting: paintings[0], tier: 12)
        revisited.place(1)
        save.store(revisited, at: Date(timeIntervalSince1970: 100_000))
        save.store(GalleryRules.Session(painting: paintings[GallerySave.maxBoards], tier: 12),
                   at: Date(timeIntervalSince1970: 100_060))
        #expect(save.boards.count == GallerySave.maxBoards)
        #expect(save.board(painting: paintings[1].id, tier: 12) == nil)
        #expect(save.board(painting: paintings[0].id, tier: 12)?.placed == [1])
        #expect(save.board(painting: paintings[GallerySave.maxBoards].id, tier: 12) != nil)
    }

    /// Two devices' boards together still fit the cap; boards saved before
    /// boards carried a time count as the oldest.
    @Test func mergingKeepsTheMostRecentBoards() throws {
        let paintings = Array(GalleryCatalog.paintings.prefix(GallerySave.maxBoards))
        var newer = GallerySave.initial, older = GallerySave.initial
        for (index, painting) in paintings.enumerated() {
            let session = GalleryRules.Session(painting: painting, tier: 30)
            newer.store(session, at: Date(timeIntervalSince1970: Double(index)))
            older.boards[GallerySave.key(painting: painting.id, tier: 12)] =
                GalleryRules.Session(painting: painting, tier: 12).board
        }
        let merged = GallerySave.merge(newer: newer, older: older)
        #expect(merged.boards.count == GallerySave.maxBoards)
        #expect(merged.boards.values.allSatisfy { $0.tier == 30 })
    }

    /// A painting a later version took down drops out alone, as does a
    /// board that no longer makes a valid cut.
    @Test func unknownPaintingsAndBrokenBoardsDropOnlyThemselves() throws {
        let json = #"""
        {"schema":1,"data":{"collected":["irises","mona_lisa"],"boards":{
        "mona_lisa.12":{"painting":"mona_lisa","tier":12,"cols":3,"rows":4,"knobs":"10101010101010101",
        "seed":1,"placed":[1]},
        "irises.12":{"painting":"irises","tier":12,"cols":3,"rows":4,"knobs":"1010","seed":1,"placed":[1]},
        "bedroom.12":{"painting":"bedroom","tier":12,"cols":4,"rows":3,"knobs":"10101010101010101",
        "seed":3,"placed":[0,99]},
        "harvesters.12":{"painting":"harvesters","tier":12,"cols":4,"rows":3,"knobs":"10101010101010101","seed":3,
        "placed":[0,5]}}}}
        """#
        let save = try SaveStore.read(Data(json.utf8), as: GallerySave.self).save
        #expect(save.collected == ["irises"])
        #expect(Array(save.boards.keys) == ["harvesters.12"])
        #expect(save.board(painting: "harvesters", tier: 12)?.placed == [0, 5])
    }

    /// The shipped schema-1 save — two paintings hung and a 56-piece Great
    /// Wave (cut 9 × 6 = 54) with 30 pieces home — still reads with every piece in place.
    @Test func theSchemaOneFixtureKeepsItsPaintingsAndPieces() throws {
        let data = try Data(contentsOf: Self.fixtures.appending(path: "gallery/schema-1.json"))
        let save = try SaveStore.read(data, as: GallerySave.self).save
        #expect(save.collected == GalleryFixture.collected)
        let board = try #require(save.board(painting: GalleryFixture.painting, tier: GalleryFixture.tier))
        #expect(board.placed.count == GalleryFixture.placed)
        let session = try #require(GalleryRules.Session(board: board))
        #expect(session.cut.count == GalleryFixture.pieces)
    }

    /// iCloud holds 1 MB for every game together, so a player who starts
    /// every painting at every tier still saves under 64 KB: only the boards
    /// touched most recently are kept.
    @Test func everyBoardAtOnceStaysUnder64KB() throws {
        var save = GallerySave(collected: GalleryCatalog.paintings.map(\.id), boards: [:])
        var clock = Date(timeIntervalSince1970: 0)
        for tier in GalleryRules.tiers {
            for painting in GalleryCatalog.paintings {
                var session = GalleryRules.Session(painting: painting, tier: tier)
                for piece in session.dealOrder.dropLast() {
                    session.place(piece)
                }
                clock += 1
                save.store(session, at: clock)
            }
        }
        #expect(save.boards.count == GallerySave.maxBoards)
        let store = store(#function)
        store.save(save, for: .gallery)
        let size = try #require(UserDefaults(suiteName: #function)?.data(forKey: SaveStore.key(for: .gallery))).count
        #expect(size < 64 * 1024, "\(size) bytes")
    }

    // MARK: - The paintings

    @Test func paintingsShowingNuditySmokingOrDrinkingStayOffTheWall() {
        let takenDown: Set = ["ia_orana_maria", "watson_shark", "childs_bath", "card_players", "moulin_rouge"]
        #expect(GalleryCatalog.ids.isDisjoint(with: takenDown))
    }

    @Test func ninetySixPaintingsEachWithItsImagesInTheBundle() {
        let paintings = GalleryCatalog.paintings
        #expect(paintings.count == 96)
        #expect(Set(paintings.map(\.id)).count == paintings.count)
        for painting in paintings {
            #expect(Bundle.main.url(forResource: painting.imageName, withExtension: nil) != nil, "\(painting.id)")
            #expect(Bundle.main.url(forResource: painting.thumbName, withExtension: nil) != nil, "\(painting.id)")
            #expect(max(painting.width, painting.height) <= 2048 && min(painting.width, painting.height) >= 900)
        }
    }

    /// Only CC0 or public-domain images from the four museums, only painters
    /// dead more than 70 years, and every text in both languages.
    @Test func everyPaintingIsPublicDomainWithItsSourceOnRecord() throws {
        let museums = ["www.metmuseum.org", "www.artic.edu", "www.rijksmuseum.nl", "www.nga.gov"]
        let licenses = ["CC0": "https://creativecommons.org/publicdomain/zero/1.0/",
                        "PDM": "https://creativecommons.org/publicdomain/mark/1.0/"]
        for painting in GalleryCatalog.paintings {
            #expect(licenses[painting.license] == painting.licenseURL, "\(painting.id): \(painting.license)")
            let source = try #require(URL(string: painting.source))
            #expect(museums.contains(source.host() ?? ""), "\(painting.id): \(painting.source)")
            let image = try #require(URL(string: painting.imageURL))
            #expect(image.scheme == "https" && !(image.host() ?? "").contains("wiki"), "\(painting.id)")
            #expect(painting.artistDied <= 2026 - 71, "\(painting.id): \(painting.artistDied)")
            for text in [painting.title, painting.artist, painting.year, painting.museum, painting.about] {
                #expect(!text.zh.isEmpty && !text.en.isEmpty, "\(painting.id)")
            }
        }
    }
}

/// What `SaveFixtures/gallery/schema-1.json` holds, written down when it was saved.
enum GalleryFixture {
    static let collected = ["irises", "milkmaid"]
    static let painting = "great_wave"
    static let tier = 56
    static let pieces = 54
    static let placed = 30
}
