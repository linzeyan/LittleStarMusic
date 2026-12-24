import SwiftUI
import UIKit

struct Guitar: UIViewRepresentable {
    @ObservedObject var play: PlayModel

    func makeUIView(context: Context) -> GuitarView { GuitarView(chords: play.chords) }

    func updateUIView(_ view: GuitarView, context: Context) {
        view.onChord = { [weak play] in play?.choose($0) }
        view.onPluck = { [weak play] in play?.pluck(string: $0, velocity: $1, counts: $2) ?? false }
        view.show(
            selected: play.selectedChord, next: play.nextChord, lit: play.litStroke, hinting: play.isHinting)
        view.showAutoStrum(play.autoStrums)
    }
}

final class GuitarView: UIView {
    static let stringCount = 6
    private static let padWidth: CGFloat = 190
    private static let gap: CGFloat = 12
    private static let sameHand: TimeInterval = 0.1

    var onChord: (Chord) -> Void = { _ in }
    var onPluck: (_ string: Int, _ velocity: Float, _ counts: Bool) -> Bool = { _, _, _ in false }

    private struct Finger {
        var last: CGPoint
        var time: TimeInterval
        var tracker = StrumTracker()
    }

    private let pads: [ChordPad]
    private let body = CAShapeLayer()
    private let hole = CAShapeLayer()
    private let rosette = CAShapeLayer()
    private let bridge = CALayer()
    private let edge = CAShapeLayer()
    private(set) var strings: [CAShapeLayer] = []
    private var lit: Stroke?
    private var countedAt = -Double.infinity
    private var energy = [CGFloat](repeating: 0, count: stringCount)
    private var phase: CGFloat = 0
    private var ticker: CADisplayLink?
    private var fingers: [ObjectIdentifier: Finger] = [:]
    private var autoStrums = 0
    private var stringArea = CGRect.zero

    init(chords: [Chord]) {
        pads = chords.map(ChordPad.init)
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        body.fillColor = Palette.wood.cgColor
        hole.fillColor = Palette.rosewood.cgColor
        rosette.fillColor = nil
        rosette.strokeColor = Palette.rosewood.withAlphaComponent(0.55).cgColor
        rosette.lineWidth = 9
        rosette.lineDashPattern = [5, 5]
        bridge.backgroundColor = Palette.rosewood.cgColor
        bridge.cornerRadius = 12
        edge.fillColor = nil
        edge.strokeColor = Palette.ink.cgColor
        edge.lineWidth = 28
        edge.isHidden = true
        for item in [body, rosette, hole, bridge, edge] { layer.addSublayer(item) }
        for index in 0..<Self.stringCount {
            let string = CAShapeLayer()
            string.fillColor = nil
            string.strokeColor = Palette.ivory.cgColor
            string.lineWidth = Self.width(ofString: index)
            string.shadowColor = UIColor.black.cgColor
            string.shadowOpacity = 0.3
            string.shadowRadius = 1
            string.shadowOffset = CGSize(width: 0, height: 3)
            layer.addSublayer(string)
            strings.append(string)
        }
        for pad in pads {
            addSubview(pad)
            pad.onTouch = { [weak self] in self?.onChord($0) }
        }
        isAccessibilityElement = false
        accessibilityElements = pads + [strumElement]
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private lazy var strumElement: UIAccessibilityElement = {
        let element = StrumElement(accessibilityContainer: self)
        element.accessibilityLabel = tr("六條弦")
        element.accessibilityIdentifier = "strings"
        element.accessibilityTraits = [.playsSound, .button]
        element.activate = { [weak self] in
            guard let self else { return }
            var counted = false
            for index in 0..<Self.stringCount { counted = pluck(index, velocity: 0.8, counts: !counted) || counted }
        }
        return element
    }()

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            ticker?.invalidate()
            ticker = nil
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap = Self.gap
        let height = (bounds.height - gap * CGFloat(pads.count - 1)) / CGFloat(pads.count)
        for (index, pad) in pads.enumerated() {
            pad.frame = CGRect(x: 0, y: CGFloat(index) * (height + gap), width: Self.padWidth, height: height)
        }
        let left = Self.padWidth + 20
        stringArea = CGRect(x: left, y: 0, width: bounds.width - left, height: bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body.path = UIBezierPath(roundedRect: stringArea, cornerRadius: 28).cgPath
        let radius = stringArea.height * 0.36
        let centre = CGPoint(x: stringArea.minX + stringArea.width * 0.4, y: stringArea.midY)
        hole.path =
            UIBezierPath(
                ovalIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)
            ).cgPath
        let ring = radius + 17
        rosette.path =
            UIBezierPath(ovalIn: CGRect(x: centre.x - ring, y: centre.y - ring, width: 2 * ring, height: 2 * ring))
            .cgPath
        bridge.frame = CGRect(
            x: stringArea.maxX - 74, y: stringArea.minY + stringArea.height * 0.05, width: 44,
            height: stringArea.height * 0.9)
        drawStrings()
        CATransaction.commit()
        strumElement.accessibilityFrameInContainerSpace = stringArea
    }

    private static func width(ofString index: Int) -> CGFloat { 9 - CGFloat(index) }

    private func y(ofString index: Int) -> CGFloat {
        stringArea.minY + stringArea.height * (CGFloat(index) + 0.5) / CGFloat(Self.stringCount)
    }

    private func drawStrings() {
        let end = stringArea.maxX - 52
        for (index, string) in strings.enumerated() {
            let y = y(ofString: index)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: stringArea.minX, y: y))
            let swing = energy[index] * 13 * sin(phase * (1 + CGFloat(index) * 0.13))
            path.addQuadCurve(
                to: CGPoint(x: end, y: y), control: CGPoint(x: (stringArea.minX + end) / 2, y: y + swing * 2))
            string.path = path
            if index == lit?.string { edge.path = path }
        }
    }

    private func shake(_ index: Int, _ amount: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        energy[index] = max(energy[index], amount)
        guard ticker == nil else { return }
        let ticker = CADisplayLink(target: Weak(self), selector: #selector(Weak.tick))
        ticker.add(to: .main, forMode: .common)
        self.ticker = ticker
    }

    private final class Weak: NSObject {
        weak var view: GuitarView?
        init(_ view: GuitarView) { self.view = view }
        @MainActor @objc func tick() { view?.tick() }
    }

    fileprivate func tick() {
        phase += 1.9
        for index in energy.indices { energy[index] = energy[index] < 0.03 ? 0 : energy[index] * 0.93 }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        drawStrings()
        CATransaction.commit()
        if energy.allSatisfy({ $0 == 0 }) {
            ticker?.invalidate()
            ticker = nil
        }
    }

    func show(selected: Chord, next: Chord?, lit: Stroke?, hinting: Bool) {
        for pad in pads {
            let isNext = pad.chord == next
            pad.show(selected: pad.chord == selected, next: isNext, hinting: hinting && isNext && next != selected)
        }
        light(lit)
        pulse(hinting && next == selected)
    }

    private func light(_ stroke: Stroke?) {
        guard stroke != lit else { return }
        pulse(false)
        lit = stroke
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, string) in strings.enumerated() {
            let isLit = index == stroke?.string
            string.strokeColor =
                (isLit ? stroke.map { Palette.note($0.chord.root) } ?? Palette.ivory : Palette.ivory).cgColor
            string.lineWidth = isLit ? 18 : Self.width(ofString: index)
        }
        edge.isHidden = stroke == nil
        drawStrings()
        CATransaction.commit()
    }

    private func pulse(_ on: Bool) {
        guard let lit else { return }
        let bouncing = edge.animation(forKey: "hint") != nil
        for item in [edge, strings[lit.string]] {
            if on, !bouncing, !UIAccessibility.isReduceMotionEnabled {
                let width = item.lineWidth
                let pulse = CAKeyframeAnimation(keyPath: "lineWidth")
                pulse.values = [width, width + 14, width, width]
                pulse.keyTimes = [0, 0.2, 0.4, 1]
                pulse.duration = 1.5
                pulse.repeatCount = .infinity
                item.add(pulse, forKey: "hint")
            } else if !on, bouncing {
                item.removeAnimation(forKey: "hint")
            }
        }
    }

    func showAutoStrum(_ count: Int) {
        guard count != autoStrums else { return }
        autoStrums = count
        for index in 0..<Self.stringCount { shake(index, 0.8) }
    }

    private func pluck(_ index: Int, velocity: Float, counts: Bool) -> Bool {
        shake(index, CGFloat(velocity))
        return onPluck(index, velocity, counts)
    }

    private func pluck(_ index: Int, velocity: Float, by finger: inout Finger, at time: TimeInterval) {
        let counts = finger.tracker.isFresh && time - countedAt >= Self.sameHand
        guard pluck(index, velocity: velocity, counts: counts) else { return }
        finger.tracker.count()
        countedAt = time
    }

    private func position(of y: CGFloat) -> Double {
        Double((y - stringArea.minY) / stringArea.height) * Double(Self.stringCount) - 0.5
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        #if PROBE
            Probe.touched(touches.first)
        #endif
        for touch in touches { land(ObjectIdentifier(touch), at: touch.location(in: self), time: touch.timestamp) }
    }

    func land(_ id: ObjectIdentifier, at point: CGPoint, time: TimeInterval) {
        guard stringArea.contains(point) else { return }
        var finger = Finger(last: point, time: time)
        let position = position(of: point.y)
        let index = min(Self.stringCount - 1, max(0, Int(position.rounded())))
        if abs(position - Double(index)) < (index == lit?.string ? 0.5 : 0.32) {
            finger.tracker.land(on: index)
            pluck(index, velocity: 0.7, by: &finger, at: time)
        }
        fingers[id] = finger
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            for sample in event?.coalescedTouches(for: touch) ?? [touch] {
                drag(ObjectIdentifier(touch), to: sample.location(in: self), at: sample.timestamp)
            }
        }
    }

    func drag(_ id: ObjectIdentifier, to point: CGPoint, at time: TimeInterval) {
        guard var finger = fingers[id] else { return }
        let from = finger.last.y
        let down = point.y > from
        let speed = abs(point.y - from) / CGFloat(max(0.004, time - finger.time))
        let velocity = Float(min(1, max(0.45, 0.45 + speed / 3200)))
        let order = down ? Array(0..<Self.stringCount) : (0..<Self.stringCount).reversed()
        for index in order {
            let line = y(ofString: index)
            guard down ? (from < line && line <= point.y) : (point.y <= line && line < from) else { continue }
            finger.tracker.cross(string: index, direction: down ? 1 : -1)
            pluck(index, velocity: velocity, by: &finger, at: time)
        }
        finger.tracker.move(to: position(of: point.y))
        finger.last = point
        finger.time = time
        fingers[id] = finger
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { fingers[ObjectIdentifier(touch)] = nil }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}

private final class StrumElement: UIAccessibilityElement {
    var activate: () -> Void = {}
    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }
}

private final class ChordPad: UIView {
    let chord: Chord
    var onTouch: (Chord) -> Void = { _ in }
    private let label = UILabel()
    private let star = CAShapeLayer()

    init(chord: Chord) {
        self.chord = chord
        super.init(frame: .zero)
        layer.cornerRadius = 28
        layer.cornerCurve = .continuous
        layer.borderColor = Palette.ivory.cgColor
        backgroundColor = Palette.note(chord.root)
        label.text = chord.rawValue
        label.font = .rounded(54)
        label.textColor = Palette.ink
        label.textAlignment = .center
        addSubview(label)
        star.fillColor = Palette.star.cgColor
        star.strokeColor = Palette.ink.cgColor
        star.lineWidth = 3
        star.isHidden = true
        layer.addSublayer(star)
        isAccessibilityElement = true
        accessibilityIdentifier = "chord-\(chord.rawValue)"
        accessibilityLabel = chord.rawValue
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
        star.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        star.path = StarShape.path(in: star.bounds)
        star.position = CGPoint(x: bounds.maxX - 38, y: 38)
    }

    func show(selected: Bool, next: Bool, hinting: Bool) {
        layer.borderWidth = selected ? 7 : 0
        star.isHidden = !next
        accessibilityTraits = selected ? [.button, .selected] : .button
        accessibilityValue = next ? tr("下一個") : nil
        let bouncing = star.animation(forKey: "hint") != nil
        if hinting, !bouncing, !UIAccessibility.isReduceMotionEnabled {
            let pulse = CAKeyframeAnimation(keyPath: "transform.scale")
            pulse.values = [1, 1.35, 1, 1]
            pulse.keyTimes = [0, 0.2, 0.4, 1]
            pulse.duration = 1.5
            pulse.repeatCount = .infinity
            star.add(pulse, forKey: "hint")
        } else if !hinting, bouncing {
            star.removeAnimation(forKey: "hint")
        }
    }

    private func press(_ isDown: Bool) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            self.transform = isDown ? CGAffineTransform(scaleX: 0.96, y: 0.96) : .identity
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        press(true)
        onTouch(chord)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { press(false) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { press(false) }

    override func accessibilityActivate() -> Bool {
        onTouch(chord)
        return true
    }
}
