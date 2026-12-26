import SwiftUI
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
        XCTAssertNil(guide.pluck(string: 4, chord: .g))
        XCTAssertNil(guide.pluck(string: 2, chord: .c))
        XCTAssertEqual(guide.pluck(string: 4, chord: .c)?.notes, [0])
        XCTAssertEqual(guide.nextStroke?.chord, .g)
        XCTAssertEqual(guide.noteIndex, 1)
        XCTAssertNotNil(guide.pluck(string: 5, chord: .g))
        XCTAssertTrue(guide.isFinished)
    }

    @MainActor
    func testTheLitStringSingsTheMelodyNoteWheneverTheChordHasIt() throws {
        XCTAssertEqual(try song("[C] 1 5 - 3 [F] 6 [G] 2").strokes.map(\.string), [4, 3, 3, 5, 3, 4])
        XCTAssertEqual(try song("[C] 2 [G] 1").strokes.map(\.string), [4, 4], "otherwise the nearest string")
        XCTAssertEqual(try song("[C] 0 [F] 0 [C] 1").strokes.map(\.string), [1, 0, 4], "nothing sung yet: the root")
        for entry in SongLibrary().builtIn {
            for stroke in entry.song.strokes {
                let tones = Set(stroke.chord.strings.map(Pitch.pitchClass))
                guard let midi = stroke.notes.first.flatMap({ entry.song.notes[$0].midi }),
                    tones.contains(Pitch.pitchClass(midi))
                else { continue }
                XCTAssertEqual(
                    Pitch.pitchClass(stroke.chord.strings[stroke.string]), Pitch.pitchClass(midi), entry.song.title)
            }
        }
    }

    @MainActor
    private func guitar(_ body: String) throws -> (play: PlayModel, view: GuitarView, sound: SoundEngine) {
        let sound = SoundEngine()
        let play = PlayModel(song: try song(body), instrument: .guitar, voice: .classicalGuitar, sound: sound)
        let view = GuitarView(chords: play.chords)
        view.frame = CGRect(x: 0, y: 0, width: 984, height: 600)
        view.layoutIfNeeded()
        view.onChord = { play.choose($0) }
        view.onPluck = { play.pluck(string: $0, velocity: $1, counts: $2) }
        view.show(selected: play.selectedChord, next: play.nextChord, lit: play.litStroke, hinting: false)
        return (play, view, sound)
    }

    private func y(_ string: Double) -> CGPoint { CGPoint(x: 600, y: (string + 0.5) * 100) }

    @MainActor
    func testChoosingAChordMakesNoSoundAndDoesNotMoveTheSong() throws {
        let (play, view, sound) = try guitar("[C] 1 [G] 5")
        for pad in view.subviews { XCTAssertTrue(pad.accessibilityActivate()) }
        XCTAssertEqual(play.selectedChord, .g)
        XCTAssertEqual(sound.lastID, 0, "the left hand must stay silent")
        XCTAssertEqual(play.autoStrums, 0)
        XCTAssertEqual(play.guide?.position, 0)
        view.land(ObjectIdentifier(view), at: y(4), time: 1)
        XCTAssertEqual(sound.lastID, 1, "the wrong chord still sounds")
        XCTAssertEqual(play.guide?.position, 0)
    }

    @MainActor
    func testTouchingTheLitStringMovesOnAndOtherStringsOnlySound() throws {
        let (play, view, sound) = try guitar("[C] 1 1 5")
        let finger = ObjectIdentifier(view)
        view.land(finger, at: y(1), time: 1)
        XCTAssertEqual(play.guide?.position, 0)
        XCTAssertEqual(sound.lastID, 1)
        view.land(finger, at: y(4.45), time: 2)
        XCTAssertEqual(play.guide?.position, 1, "anywhere in the lit string's lane counts")
        view.drag(finger, to: y(3.95), at: 2.2)
        view.drag(finger, to: y(4.1), at: 2.4)
        XCTAssertEqual(play.guide?.position, 1, "a finger rolling on the string is still one touch")
    }

    @MainActor
    func testOneSwipeMovesTheSongOnceAndTurningBackCountsAgain() throws {
        let (play, view, _) = try guitar("[C] 5 1 5 1")
        let finger = ObjectIdentifier(view)
        view.land(finger, at: y(-0.4), time: 1)
        for step in 0...5 { view.drag(finger, to: y(Double(step) + 0.4), at: 1.2 + Double(step) / 5) }
        XCTAssertEqual(play.guide?.position, 1, "a slow swipe over several lit strings is still one")
        for step in 0...5 { view.drag(finger, to: y(4.6 - Double(step)), at: 2.4 + Double(step) / 5) }
        XCTAssertEqual(play.guide?.position, 2)
    }

    @MainActor
    func testAFlatHandMovesTheSongOnce() throws {
        let (play, view, _) = try guitar("[C] 1 5 3 1")
        let hand = [NSObject(), NSObject(), NSObject()]
        for (index, string) in [4.0, 3, 5].enumerated() {
            view.land(ObjectIdentifier(hand[index]), at: y(string), time: 1 + Double(index) / 100)
        }
        XCTAssertEqual(play.guide?.position, 1)
    }

    @MainActor
    func testTheLitStringHasTheColourOfTheNumberAndIsThickerThanTheRest() throws {
        for entry in SongLibrary().builtIn where entry.song.hasGuitar {
            let song = entry.song
            let view = GuitarView(chords: song.chordSet)
            var guide = Guide(song: song, instrument: .guitar)
            while let stroke = guide.nextStroke {
                let strip = ScoreStrip(
                    song: song, current: guide.noteIndex, naming: .numbers, showsChords: true, tintsByChord: true)
                view.show(selected: stroke.chord, next: stroke.chord, lit: stroke, hinting: false)
                let lines = view.strings.map(\.lineWidth)
                XCTAssertEqual(lines.firstIndex(of: lines.max()!), stroke.string)
                for (index, string) in view.strings.enumerated() {
                    let colour = index == stroke.string ? strip.color(ofNote: guide.noteIndex) : Palette.ivory
                    XCTAssertEqual(string.strokeColor, colour.cgColor, "\(song.title) beat \(stroke.start)")
                }
                guide.advance()
            }
            view.show(selected: song.chordSet[0], next: nil, lit: nil, hinting: false)
            XCTAssertTrue(view.strings.allSatisfy { $0.strokeColor == Palette.ivory.cgColor })
        }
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
        for width in [1024.0, 1133, 1194, 1376] {
            let wide = KeyLayout(width: width, song: try song("3 1' 6'"))
            XCTAssertEqual(wide.whites, [64, 65, 67, 69, 71, 72, 74, 76, 77, 79, 81], "\(width)")
        }
        let narrow = KeyLayout(width: 1024, song: try song("5 1' 4'"))
        XCTAssertEqual(narrow.whites.count, 7, "keys get narrower only for a tune that needs all eleven")
    }

    @MainActor
    func testFB20261226f_BackFromASongReturnsToTheSamePlaceOnTheShelf() throws {
        func scrollView(in view: UIView) -> UIScrollView? {
            (view as? UIScrollView) ?? view.subviews.lazy.compactMap(scrollView).first
        }
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.6)) }
        let app = AppModel()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: RootView(app: app, library: app.library))
        window.isHidden = false
        app.openShelf(.keyboard)
        settle()
        try XCTUnwrap(scrollView(in: window)).contentOffset.y = 400
        settle()
        app.open(app.library.builtIn.last?.song)
        settle()
        app.back()
        settle()
        XCTAssertEqual(try XCTUnwrap(scrollView(in: window)).contentOffset.y, 400, accuracy: 1)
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
                pads.show(selected: song.chordSet[0], next: stroke.chord, lit: stroke, hinting: false)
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
    func testAScoreDrawsEveryNoteOnTheScreenAndNotTheWholeSong() throws {
        let bars = "[C] 1 1_ 5. 0 | [G] 2' - - - 3_ 3_ 4 | "
        let song = try SongParser.parse("strum: 2\n" + String(repeating: bars, count: 150))
        XCTAssertGreaterThan(song.notes.count, 1_000)
        for width in [744.0, 1133, 1376] {
            for current in song.notes.indices {
                let strip = ScoreStrip(song: song, current: current, naming: .numbers, showsChords: true, bead: 88)
                let places = strip.places
                let shown = strip.shown(places, in: width)
                XCTAssertTrue(shown.contains(current))
                XCTAssertLessThan(shown.count, 60)
                let left = places[current].x - width * 0.34
                for index in song.notes.indices where !shown.contains(index) {
                    let isOff = places[index].x + places[index].width < left || places[index].x > left + width
                    XCTAssertTrue(isOff, "note \(index) is missing at \(current)")
                }
            }
        }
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
