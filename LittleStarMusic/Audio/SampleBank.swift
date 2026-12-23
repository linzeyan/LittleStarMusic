import AVFoundation

struct SampleBank: Sendable {
    let samples: [Sample]
    let gain: Float

    func nearest(to midi: Midi) -> Sample {
        samples.min { abs($0.pitch - Double(midi)) < abs($1.pitch - Double(midi)) }!
    }

    private struct Entry: Decodable {
        struct Row: Decodable {
            let file: String
            let pitch: Double
            let loopStart: Int?
            let loopEnd: Int?
        }
        let gain: Float
        let samples: [Row]
    }

    static func load(_ voice: Voice) throws -> SampleBank {
        guard let folder = Bundle.main.url(forResource: "Samples", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let manifest = try JSONDecoder().decode(
            [String: Entry].self, from: Data(contentsOf: folder.appendingPathComponent("manifest.json")))
        guard let entry = manifest[voice.rawValue], !entry.samples.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return SampleBank(
            samples: try entry.samples.map { row in
                let (frames, rate) = try decode(folder.appendingPathComponent(row.file))
                var loop: Range<Int>?
                if let start = row.loopStart, let end = row.loopEnd, start < end, end < frames.count + 1 {
                    loop = start..<(end - 1)
                }
                return Sample(frames: frames, rate: rate, pitch: row.pitch, loop: loop)
            }, gain: entry.gain)
    }

    private static func decode(_ url: URL) throws -> ([Int16], Double) {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: false)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw CocoaError(.fileReadCorruptFile) }
        try file.read(into: buffer)
        let channel = buffer.int16ChannelData![0]
        return (
            Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))), file.processingFormat.sampleRate
        )
    }
}
