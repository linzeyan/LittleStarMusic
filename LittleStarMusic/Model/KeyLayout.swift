import CoreGraphics

struct KeyLayout: Equatable {
    let whites: [Midi]

    init(width: CGFloat, song: Song?) {
        let usual = width >= 1300 ? 12 : width >= 1150 ? 10 : 8
        let range = song?.pitches ?? Pitch.middleC...Pitch.middleC
        let low = min(Pitch.middleC, KeyLayout.whites(covering: range).first!)
        var keys = KeyLayout.whites(covering: low...max(low, range.upperBound))
        while keys.count < usual { keys.append(KeyLayout.white(after: keys.last!)) }
        if keys.count > Song.maxWhiteKeys, keys.count > usual {
            keys = KeyLayout.whites(covering: range)
        }
        whites = keys
    }

    static func whites(covering range: ClosedRange<Midi>) -> [Midi] {
        let low = Pitch.isWhite(range.lowerBound) ? range.lowerBound : range.lowerBound - 1
        let high = Pitch.isWhite(range.upperBound) ? range.upperBound : range.upperBound + 1
        return (low...high).filter(Pitch.isWhite)
    }

    private static func white(after midi: Midi) -> Midi {
        Pitch.isWhite(midi + 1) ? midi + 1 : midi + 2
    }

    var blacks: [Midi] { whites.dropLast().map { $0 + 1 }.filter { !Pitch.isWhite($0) } }

    func frame(of midi: Midi, in size: CGSize) -> CGRect {
        let width = size.width / CGFloat(whites.count)
        if let index = whites.firstIndex(of: midi) {
            return CGRect(x: CGFloat(index) * width, y: 0, width: width, height: size.height)
        }
        guard let index = whites.firstIndex(of: midi - 1) else { return .null }
        let black = width * 0.56
        return CGRect(
            x: CGFloat(index + 1) * width - black / 2, y: 0, width: black, height: size.height * 0.52)
    }

    func key(at point: CGPoint, in size: CGSize) -> Midi? {
        guard CGRect(origin: .zero, size: size).contains(point) else { return nil }
        if let black = blacks.first(where: { frame(of: $0, in: size).contains(point) }) { return black }
        return whites[min(whites.count - 1, Int(point.x / size.width * CGFloat(whites.count)))]
    }
}
