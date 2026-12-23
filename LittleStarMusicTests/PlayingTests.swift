import UIKit
import XCTest

@testable import LittleStarMusic

final class PlayingTests: XCTestCase {
    private func song(_ body: String) throws -> Song { try SongParser.parse(body) }

    func testOnlyTheRightKeyMovesTheSongOnAndRestsAreSkipped() throws {
        var guide = Guide(song: try song("0 1 0 5"), instrument: .keyboard)
        XCTAssertEqual(guide.nextMidi, 60)
        XCTAssertFalse(guide.press(62))
        XCTAssertEqual(guide.nextMidi, 60)
        XCTAssertTrue(guide.press(60))
        XCTAssertEqual(guide.nextMidi, 67)
        XCTAssertTrue(guide.press(67))
        XCTAssertTrue(guide.isFinished)
        XCTAssertFalse(guide.press(67))
    }

    func testTheSameColourInAnotherOctaveCounts() throws {
        var guide = Guide(song: try song("1"), instrument: .keyboard)
        XCTAssertTrue(guide.press(72))
    }

    func testAStrumOnTheWrongChordIsJustMusic() throws {
        var guide = Guide(song: try song("[C] 1 [G] 5"), instrument: .guitar)
        XCTAssertNil(guide.strum(.g))
        XCTAssertEqual(guide.strum(.c)?.notes, [0])
        XCTAssertEqual(guide.nextStroke?.chord, .g)
        XCTAssertEqual(guide.noteIndex, 1)
        XCTAssertNotNil(guide.strum(.g))
        XCTAssertTrue(guide.isFinished)
    }

    func testOneSwipeIsOneStrumAndTurningBackStartsAnother() {
        var tracker = StrumTracker()
        XCTAssertEqual((0..<6).filter { tracker.cross(string: $0, direction: 1) }, [2])
        XCTAssertEqual((0..<6).reversed().filter { tracker.cross(string: $0, direction: -1) }, [3])
    }

    func testBrushingTwoStringsIsNotAStrum() {
        var tracker = StrumTracker()
        XCTAssertFalse(tracker.cross(string: 0, direction: 0))
        XCTAssertFalse(tracker.cross(string: 1, direction: 1))
        XCTAssertFalse(tracker.cross(string: 0, direction: -1))
        XCTAssertFalse(tracker.cross(string: 1, direction: 1))
    }

    func testKeysFillEveryIPadAndAlwaysCoverTheSong() throws {
        XCTAssertEqual(KeyLayout(width: 1024, song: nil).whites, [60, 62, 64, 65, 67, 69, 71, 72])
        XCTAssertEqual(KeyLayout(width: 1194, song: nil).whites.count, 10)
        XCTAssertEqual(KeyLayout(width: 1376, song: nil).whites.count, 12)
        let low = KeyLayout(width: 1024, song: try song("5, 5, 6, 5, 1 7, 4"))
        XCTAssertEqual(low.whites, [55, 57, 59, 60, 62, 64, 65, 67])
        let high = KeyLayout(width: 1024, song: try song("4 1' 6'"))
        XCTAssertTrue(high.whites.contains(65) && high.whites.contains(81))
        XCTAssertLessThanOrEqual(high.whites.count, 10)
    }

    func testAPointFindsTheKeyDrawnThere() {
        let layout = KeyLayout(width: 1024, song: nil)
        let size = CGSize(width: 1024, height: 500)
        for midi in layout.whites + layout.blacks {
            let frame = layout.frame(of: midi, in: size)
            XCTAssertEqual(layout.key(at: CGPoint(x: frame.midX, y: frame.maxY - 2), in: size), midi)
        }
        XCTAssertNil(layout.key(at: CGPoint(x: 10, y: -1), in: size))
        XCTAssertEqual(layout.blacks, [61, 63, 66, 68, 70])
    }

    func testChordsUseOnlyTheirOwnNotesOnStringsThatExist() {
        let tones: [Chord: Set<Int>] = [
            .c: [0, 4, 7], .dm: [2, 5, 9], .em: [4, 7, 11], .f: [5, 9, 0], .g: [7, 11, 2], .am: [9, 0, 4],
        ]
        let open = [40, 45, 50, 55, 59, 64]
        for chord in Chord.allCases {
            XCTAssertEqual(Set(chord.strings.map(Pitch.pitchClass)), tones[chord], chord.rawValue)
            for (string, midi) in chord.strings.enumerated() {
                XCTAssertTrue((open[string]...open[string] + 4).contains(midi), "\(chord.rawValue) string \(string)")
            }
        }
    }

    @MainActor
    func testOnTheGuitarTheStarredNumberHasTheColourOfTheChordToPress() throws {
        for entry in SongLibrary().builtIn where entry.song.hasGuitar {
            let song = entry.song
            var guide = Guide(song: song, instrument: .guitar)
            while let stroke = guide.nextStroke {
                let strip = ScoreStrip(
                    song: song, current: guide.noteIndex, naming: .numbers, showsChords: true, tintsByChord: true)
                let pads = GuitarView(chords: song.chordSet)
                pads.show(selected: song.chordSet[0], next: stroke.chord, hinting: false)
                let pad = pads.subviews.first { $0.accessibilityIdentifier == "chord-\(stroke.chord.rawValue)" }
                XCTAssertEqual(
                    strip.color(ofNote: guide.noteIndex), pad?.backgroundColor, "\(song.title) beat \(stroke.start)")
                guide.advance()
            }
        }
    }

    @MainActor
    func testOnTheKeyboardANumberKeepsTheColourOfItsKey() throws {
        let strip = ScoreStrip(
            song: try song("[F] 6 [G] 5"), current: 0, naming: .numbers, showsChords: false)
        XCTAssertEqual(strip.color(ofNote: 0), Palette.note(6))
        XCTAssertEqual(strip.color(ofNote: 1), Palette.note(5))
    }

    @MainActor
    func testChoosingALanguageChangesWordsAndSongTitlesAtOnce() throws {
        let before = Language.current
        let saved = UserDefaults.standard.object(forKey: "AppleLanguages")
        defer {
            Language.current = before
            UserDefaults.standard.set(saved, forKey: "AppleLanguages")
        }
        let song = try SongParser.parse("title: 小星星\nen: Twinkle\n1")
        Language.english.choose()
        XCTAssertEqual(Voice.classicalGuitar.name, "Classical guitar")
        XCTAssertEqual(tr("換成\(Instrument.guitar.name)"), "Switch to Guitar")
        XCTAssertEqual(song.displayTitle, "Twinkle")
        Language.chinese.choose()
        XCTAssertEqual(Voice.classicalGuitar.name, "古典吉他")
        XCTAssertEqual(tr("換成\(Instrument.guitar.name)"), "換成吉他")
        XCTAssertEqual(song.displayTitle, "小星星")
    }

    func testNumbersStayReadableOnEveryNoteColour() {
        func light(_ color: UIColor) -> Double {
            var c = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            color.getRed(&c.0, green: &c.1, blue: &c.2, alpha: &c.3)
            func linear(_ v: CGFloat) -> Double {
                v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(c.0) + 0.7152 * linear(c.1) + 0.0722 * linear(c.2)
        }
        for degree in 1...7 {
            let contrast = (light(Palette.note(degree)) + 0.05) / (light(Palette.ink) + 0.05)
            XCTAssertGreaterThan(contrast, 4.5, "degree \(degree)")
        }
    }
}
