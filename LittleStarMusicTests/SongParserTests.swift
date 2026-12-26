import XCTest

@testable import LittleStarMusic

final class SongParserTests: XCTestCase {
    private func parse(_ body: String, strum: Int = 1) throws -> Song {
        try SongParser.parse("title: t\nstrum: \(strum)\n\(body)")
    }

    private func reason(_ body: String, strum: Int = 1) -> SongError.Reason? {
        do {
            _ = try parse(body, strum: strum)
            return nil
        } catch { return (error as? SongError)?.reason }
    }

    func testReadsPitchLengthAndBars() throws {
        let song = try parse("[C] 1 6, | 1' #4_ b7_ 2. 3_ - | 0 5")
        XCTAssertEqual(song.notes.map(\.midi), [60, 57, 72, 66, 70, 62, 64, nil, 67])
        XCTAssertEqual(song.notes.map(\.beats), [1, 1, 1, 0.5, 0.5, 1.5, 1.5, 1, 1])
        XCTAssertEqual(song.notes.map(\.bar), [0, 0, 1, 1, 1, 1, 1, 2, 2])
        XCTAssertEqual(song.notes.last?.start, 8)
    }

    func testHeaderAndSpacingAreForgiving() throws {
        let song = try SongParser.parse("title: 我的歌: 二\nbpm: 120\nart: 1f431\n[am]1 1|[c]5-\n5 -")
        XCTAssertEqual(song.title, "我的歌: 二")
        XCTAssertEqual(song.bpm, 120)
        XCTAssertEqual(song.chords, [ChordChange(chord: .am, start: 0), ChordChange(chord: .c, start: 2)])
        XCTAssertEqual(song.notes.map(\.beats), [1, 1, 2, 2])
    }

    func testWhatAChineseKeyboardTypesStillReads() throws {
        XCTAssertEqual(try parse("【C】1 ［G］5").chords, try parse("[C]1 [G]5").chords)
        XCTAssertEqual(try parse("1’ — 2 – ｜ 6， －").notes, try parse("1' -- 2 - | 6, -").notes)
    }

    func testDigitsTypedWithoutSpacesAreSeparateNotes() throws {
        XCTAssertEqual(try parse("1155").notes.count, 4)
    }

    func testWhatAGrownUpTypesWrongIsNamed() {
        XCTAssertEqual(reason("1 8 5"), .unknownSymbol("8"))
        XCTAssertEqual(reason("[X] 1"), .unknownChord("X"))
        XCTAssertEqual(reason("- 1"), .nothingToHold)
        XCTAssertEqual(reason("1 [C] 1"), .chordTooLate)
        XCTAssertEqual(reason("[C] 1 | [Dm] 1 | [F] 1 | [G] 1 | [Am] 1"), .tooManyChords)
        XCTAssertEqual(reason("4,"), .outOfRange("4,"))
        XCTAssertEqual(reason("5, 1 5'"), .tooWide)
        XCTAssertEqual(reason("3 1' 7'"), .tooWide)
        XCTAssertNil(reason("3 1' 6'"), "Four Seasons Red and Moonlight Sorrow need eleven white keys")
        XCTAssertEqual(reason("  "), .empty)
        XCTAssertEqual(reason("0 0"), .empty)
    }

    func testAChordMayOnlyChangeWhenTheHandStrums() {
        XCTAssertEqual(reason("[C] 1 1 [G] 5", strum: 3), .chordOffStrum("[G]"))
        XCTAssertNil(reason("[C] 1 1 1 [G] 5", strum: 3))
    }

    func testEveryStrokeCarriesTheNotesThatStartInIt() throws {
        let song = try parse("[C] 1 1_ 2_ [G] 5 - ")
        XCTAssertEqual(song.strokes.map(\.chord), [.c, .c, .g, .g])
        XCTAssertEqual(song.strokes.map(\.notes), [[0], [1, 2], [3], []])
    }

    @MainActor
    func testEveryBuiltInSongIsPlayable() throws {
        let folder = try XCTUnwrap(Bundle.main.url(forResource: "Songs", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertGreaterThanOrEqual(files.count, 15)
        var pictures: Set<String> = []
        for file in files {
            let song = try SongParser.parse(String(contentsOf: file, encoding: .utf8))
            let name = file.lastPathComponent
            XCTAssertTrue(song.hasGuitar, name)
            XCTAssertFalse(song.title.isEmpty, name)
            XCTAssertNotNil(song.englishTitle, name)
            XCTAssertTrue(ArtPicture.exists(song.art), "\(name) has no picture")
            XCTAssertTrue(pictures.insert(song.art).inserted, "\(name) shares its picture")
        }
        XCTAssertEqual(SongLibrary().builtIn.count, files.count)
        XCTAssertEqual(SongLibrary().builtIn.first?.song.title, "小星星")
    }

    @MainActor
    func testMySongsSurviveARestartAndCanBeEdited() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        var draft = Draft()
        draft.title = "家裡的歌"
        draft.body = "[C] 1 2 3\n"
        try SongLibrary(folder: folder).save(draft.text, id: nil)

        let library = SongLibrary(folder: folder)
        let saved = try XCTUnwrap(library.mine.first)
        XCTAssertEqual(saved.song.title, "家裡的歌")
        var again = Draft(saved, text: library.text(of: saved.id))
        XCTAssertEqual(again.body, draft.body)
        again.body = "[C] 5"
        try library.save(again.text, id: saved.id)
        XCTAssertEqual(library.mine.map(\.song.notes.count), [1])
        try library.delete(saved.id)
        XCTAssertTrue(SongLibrary(folder: folder).mine.isEmpty)
    }

    @MainActor
    func testFB20261226e_LittleBeeRestsOnMiTheFirstTimeAndOnDoAtTheEnd() throws {
        let song = try XCTUnwrap(SongLibrary().builtIn.first { $0.id == "05-little-bee" }?.song)
        XCTAssertEqual(song.notes.filter { $0.bar == 6 || $0.bar == 7 }.map(\.midi), [60, 64, 67, 67, 64])
        XCTAssertEqual(song.notes.suffix(5).map(\.midi), [60, 64, 67, 67, 60])
    }

    func testFB20261226d_ANoteWithARowOfDotsIsNamedInsteadOfLastingForever() throws {
        for text in ["[C] 1" + String(repeating: ".", count: 40), "[C] 1 5" + String(repeating: "_", count: 40)] {
            XCTAssertThrowsError(try SongParser.parse(text)) { error in
                guard case .unknownSymbol = (error as? SongError)?.reason else { return XCTFail("\(error)") }
            }
        }
        XCTAssertEqual(try SongParser.parse("1. 5_ 5__ 6_. 1..").notes.map(\.beats), [1.5, 0.5, 0.25, 0.75, 2.25])
    }
}
