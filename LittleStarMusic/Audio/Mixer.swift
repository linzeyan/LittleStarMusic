import AVFoundation
import os

final class Sample: @unchecked Sendable {
    let frames: UnsafeMutableBufferPointer<Int16>
    let rate: Double
    let pitch: Double
    let loop: Range<Int>?

    init(frames source: [Int16], rate: Double, pitch: Double, loop: Range<Int>?) {
        frames = .allocate(capacity: source.count)
        _ = frames.initialize(from: source)
        self.rate = rate
        self.pitch = pitch
        self.loop = loop
    }

    deinit { frames.deallocate() }
}

final class Mixer: @unchecked Sendable {
    struct Start {
        var id: UInt64
        var sample: Sample
        var pitch: Double
        var gain: Float
        var delay: Double
        var group: Int
    }

    private enum Command {
        case start(
            id: UInt64, frames: UnsafePointer<Int16>, count: Int, loop: Range<Int>?, step: Double,
            gain: Float, delay: Int, group: Int)
        case release(id: UInt64, seconds: Double)
        case releaseAll(seconds: Double)
    }

    private struct Slot {
        var active = false
        var id: UInt64 = 0
        var frames: UnsafePointer<Int16>?
        var count = 0
        var loopStart = 0
        var loopEnd = 0
        var position = 0.0
        var step = 0.0
        var gain: Float = 0
        var envelope: Float = 1
        var fade: Float = 1
        var delay = 0
        var group = 0
    }

    static let slotCount = 48
    static let choke = 0.008

    private let slots: UnsafeMutableBufferPointer<Slot>
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var pending: [Command] = []
    private var retained: [ObjectIdentifier: Sample] = [:]
    private(set) var rate = 48_000.0

    init() {
        slots = .allocate(capacity: Self.slotCount)
        slots.initialize(repeating: Slot())
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        pending.reserveCapacity(512)
    }

    deinit {
        slots.deallocate()
        lock.deallocate()
    }

    func makeNode(rate: Double) -> AVAudioSourceNode {
        self.rate = rate
        locked {
            pending.removeAll(keepingCapacity: true)
            for index in slots.indices { slots[index].active = false }
        }
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        return AVAudioSourceNode(format: format) { [unowned self] _, _, count, buffers in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            render(into: list[0].mData!.assumingMemoryBound(to: Float.self), count: Int(count))
            return noErr
        }
    }

    func start(_ note: Start) {
        let step = note.sample.rate / rate * pow(2, (note.pitch - note.sample.pitch) / 12)
        locked {
            retained[ObjectIdentifier(note.sample)] = note.sample
            pending.append(
                .start(
                    id: note.id, frames: UnsafePointer(note.sample.frames.baseAddress!),
                    count: note.sample.frames.count, loop: note.sample.loop, step: step, gain: note.gain,
                    delay: Int(note.delay * rate), group: note.group))
        }
    }

    func release(_ id: UInt64, seconds: Double) {
        locked { pending.append(.release(id: id, seconds: seconds)) }
    }

    func releaseAll(seconds: Double) {
        locked { pending.append(.releaseAll(seconds: seconds)) }
    }

    private func locked(_ body: () -> Void) {
        os_unfair_lock_lock(lock)
        body()
        os_unfair_lock_unlock(lock)
    }

    func render(into out: UnsafeMutablePointer<Float>, count: Int) {
        if os_unfair_lock_trylock(lock) {
            for command in pending { apply(command) }
            pending.removeAll(keepingCapacity: true)
            os_unfair_lock_unlock(lock)
        }
        out.update(repeating: 0, count: count)
        for index in slots.indices where slots[index].active { mix(&slots[index], into: out, count: count) }
        for index in 0..<count { out[index] = Self.limited(out[index]) }
    }

    static func limited(_ x: Float) -> Float {
        let knee: Float = 0.7
        let size = abs(x)
        guard size > knee else { return x }
        let over = (size - knee) / (1 - knee)
        return (x < 0 ? -1 : 1) * (knee + (1 - knee) * over / (1 + over))
    }

    private func fade(over seconds: Double) -> Float {
        Float(pow(0.001, 1 / max(1, seconds * rate)))
    }

    private func apply(_ command: Command) {
        switch command {
        case .start(let id, let frames, let count, let loop, let step, let gain, let delay, let group):
            if group != 0 {
                for index in slots.indices where slots[index].active && slots[index].group == group {
                    if slots[index].delay > 0 { slots[index].active = false }
                    slots[index].fade = fade(over: Self.choke)
                }
            }
            var target = slots.startIndex
            for index in slots.indices {
                if !slots[index].active {
                    target = index
                    break
                }
                if slots[index].id < slots[target].id { target = index }
            }
            slots[target] = Slot(
                active: true, id: id, frames: frames, count: count, loopStart: loop?.lowerBound ?? 0,
                loopEnd: loop?.upperBound ?? 0, position: 0, step: step, gain: gain, envelope: 1, fade: 1,
                delay: delay, group: group)
        case .release(let id, let seconds):
            for index in slots.indices where slots[index].active && slots[index].id == id {
                slots[index].fade = fade(over: seconds)
            }
        case .releaseAll(let seconds):
            for index in slots.indices where slots[index].active {
                if slots[index].delay > 0 { slots[index].active = false }
                slots[index].fade = fade(over: seconds)
            }
        }
    }

    private func mix(_ slot: inout Slot, into out: UnsafeMutablePointer<Float>, count: Int) {
        guard let frames = slot.frames else { return }
        var frame = 0
        if slot.delay > 0 {
            frame = min(slot.delay, count)
            slot.delay -= frame
        }
        let scale = slot.gain / 32768
        let last = slot.count - 1
        while frame < count {
            var whole = Int(slot.position)
            if slot.loopEnd > 0, whole >= slot.loopEnd {
                slot.position -= Double(slot.loopEnd - slot.loopStart)
                whole = Int(slot.position)
            }
            guard whole < last else {
                slot.active = false
                return
            }
            let t = Float(slot.position - Double(whole))
            let a = Float(frames[max(0, whole - 1)])
            let b = Float(frames[whole])
            let c = Float(frames[whole + 1])
            let d = Float(frames[min(last, whole + 2)])
            let curve = b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
            out[frame] += curve * scale * slot.envelope
            slot.envelope *= slot.fade
            if slot.envelope < 0.001 {
                slot.active = false
                return
            }
            slot.position += slot.step
            frame += 1
        }
    }
}
