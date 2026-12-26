import SwiftUI

struct ScoreStrip: View {
    let song: Song
    let current: Int
    let naming: NoteNaming
    let showsChords: Bool
    var tintsByChord = false
    var bead: CGFloat = 64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Place {
        var x: CGFloat
        var width: CGFloat
    }

    var places: [Place] {
        var x: CGFloat = 0
        return song.notes.indices.map { index in
            if index > 0, song.notes[index].bar != song.notes[index - 1].bar { x += bead * 0.5 }
            let width = max(bead * 0.86, bead * CGFloat(song.notes[index].beats) * 1.12)
            defer { x += width }
            return Place(x: x, width: width)
        }
    }

    private func shift(_ places: [Place], in width: CGFloat) -> CGFloat { min(28, width * 0.34 - places[current].x) }

    func shown(_ places: [Place], in width: CGFloat) -> Range<Int> {
        let left = -shift(places, in: width)
        let spare = bead * 4
        let first = places.firstIndex { $0.x + $0.width > left - spare } ?? 0
        let last = places.lastIndex { $0.x < left + width + spare } ?? first
        return first..<last + 1
    }

    var body: some View {
        let places = places
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(shown(places, in: proxy.size.width), id: \.self) { index in
                    note(index, width: places[index].width).offset(x: places[index].x)
                    if index > 0, song.notes[index].bar != song.notes[index - 1].bar {
                        Capsule().fill(Color.ivory.opacity(0.35))
                            .frame(width: 4, height: bead)
                            .offset(x: places[index].x - bead * 0.32, y: chordHeight)
                    }
                }
            }
            .offset(x: shift(places, in: proxy.size.width))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: current)
        }
        .frame(height: chordHeight + bead * 1.32)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(song.displayTitle))
        .accessibilityValue(Text(song.notes[current].midi.map(naming.name(of:)) ?? ""))
        .accessibilityIdentifier("score")
    }

    func color(ofNote index: Int) -> UIColor {
        let note = song.notes[index]
        let degree = tintsByChord ? song.chordToStrum(at: note.start)?.root : note.midi.map(Pitch.degreeBelow)
        return degree.map(Palette.note) ?? Palette.ivory
    }

    private var chordHeight: CGFloat { showsChords ? bead * 0.62 : 0 }

    private func note(_ index: Int, width: CGFloat) -> some View {
        let note = song.notes[index]
        return VStack(alignment: .leading, spacing: 0) {
            if showsChords {
                Text(song.chords.first { abs($0.start - note.start) < 0.001 }?.chord.rawValue ?? " ")
                    .font(.round(bead * 0.38))
                    .foregroundColor(.ivory)
                    .frame(width: bead * 0.86, height: chordHeight)
            }
            ZStack(alignment: .leading) {
                if let midi = note.midi {
                    if note.beats > 1 {
                        Capsule().fill(Color(color(ofNote: index)).opacity(0.5))
                            .frame(width: width - 10, height: bead * 0.24)
                            .offset(x: 4)
                    }
                    beadView(midi, beats: note.beats, color: Color(color(ofNote: index)), isCurrent: index == current)
                } else {
                    Circle().fill(Color(color(ofNote: index)).opacity(tintsByChord ? 1 : 0.3)).frame(
                        width: bead * 0.24, height: bead * 0.24
                    )
                    .frame(width: bead * 0.86)
                }
            }
            .frame(height: bead * 1.3)
        }
        .frame(width: width, alignment: .leading)
        .compositingGroup()
        .opacity(index < current ? 0.38 : 1)
    }

    private func beadView(_ midi: Midi, beats: Double, color: Color, isCurrent: Bool) -> some View {
        let size = bead * (beats < 1 ? 0.66 : 0.8)
        let octave = Pitch.octave(of: midi)
        return ZStack {
            if isCurrent { Star().fill(Color.star).frame(width: bead * 1.3, height: bead * 1.3) }
            Circle().fill(color).frame(width: size, height: size)
            Text(naming.name(of: midi))
                .font(.round(size * (naming == .solfege ? 0.38 : 0.56)))
                .foregroundColor(.ink)
            if octave != 0, naming == .numbers {
                Circle().fill(Color.ink).frame(width: size * 0.12, height: size * 0.12)
                    .offset(y: size * (octave > 0 ? -0.37 : 0.37))
            }
        }
        .frame(width: bead * 0.86, height: bead * 1.3)
    }
}
