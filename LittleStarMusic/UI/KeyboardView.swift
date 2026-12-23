import SwiftUI
import UIKit

struct Keyboard: UIViewRepresentable {
    @ObservedObject var play: PlayModel
    let naming: NoteNaming

    func makeUIView(context: Context) -> KeyboardView { KeyboardView() }

    func updateUIView(_ view: KeyboardView, context: Context) {
        view.onPress = { [weak play] in play?.press($0) }
        view.onLift = { [weak play] in play?.lift($0) }
        view.song = play.song
        view.naming = naming
        view.show(next: play.nextMidi, hinting: play.isHinting, demo: play.demoKeys)
    }
}

final class KeyboardView: UIView {
    var onPress: (Midi) -> Void = { _ in }
    var onLift: (Midi) -> Void = { _ in }
    var song: Song? { didSet { if song != oldValue { rebuild() } } }
    var naming = NoteNaming.numbers { didSet { if naming != oldValue { rebuild() } } }

    private var keys: KeyLayout?
    private var builtSize = CGSize.zero
    private var layers: [Midi: KeyLayer] = [:]
    private var touching: [ObjectIdentifier: Midi] = [:]
    private var demo: Set<Midi> = []
    private var target: Midi?
    private let star = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        star.fillColor = Palette.star.cgColor
        star.strokeColor = Palette.ink.cgColor
        star.lineWidth = 3
        star.isHidden = true
        star.zPosition = 10
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtSize { rebuild() }
    }

    private func rebuild() {
        guard bounds.width > 0 else { return }
        builtSize = bounds.size
        let keys = KeyLayout(width: bounds.width, song: song)
        self.keys = keys
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for old in layer.sublayers ?? [] { old.removeFromSuperlayer() }
        layers = [:]
        for midi in keys.whites + keys.blacks {
            let key = KeyLayer(midi: midi, frame: keys.frame(of: midi, in: bounds.size), naming: naming)
            layer.addSublayer(key)
            layers[midi] = key
        }
        let size = min(76, keys.frame(of: keys.whites[0], in: bounds.size).width * 0.62)
        star.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        star.path = StarShape.path(in: star.bounds)
        layer.addSublayer(star)
        placeStar()
        CATransaction.commit()
        accessibilityElements = (keys.whites + keys.blacks).sorted().map { midi in
            let element = KeyElement(accessibilityContainer: self)
            element.accessibilityFrameInContainerSpace = keys.frame(of: midi, in: bounds.size)
            element.accessibilityLabel = naming.name(of: midi)
            element.accessibilityIdentifier = "key-\(midi)"
            element.accessibilityTraits = [.keyboardKey, .playsSound]
            element.activate = { [weak self] in
                self?.onPress(midi)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.onLift(midi) }
            }
            return element
        }
        updateValues()
    }

    func show(next: Midi?, hinting: Bool, demo: Set<Midi>) {
        if demo != self.demo {
            let changed = demo.symmetricDifference(self.demo)
            self.demo = demo
            for midi in changed { refresh(midi) }
        }
        if next != target {
            target = next
            placeStar()
            updateValues()
        }
        let bouncing = star.animation(forKey: "hint") != nil
        if hinting, !bouncing, !UIAccessibility.isReduceMotionEnabled {
            let bounce = CAKeyframeAnimation(keyPath: "transform.translation.y")
            bounce.values = [0, -22, 0, -10, 0, 0]
            bounce.keyTimes = [0, 0.18, 0.36, 0.46, 0.56, 1]
            bounce.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn, .linear].map(CAMediaTimingFunction.init)
            bounce.duration = 1.5
            bounce.repeatCount = .infinity
            star.add(bounce, forKey: "hint")
        } else if !hinting, bouncing {
            star.removeAnimation(forKey: "hint")
        }
    }

    private func placeStar() {
        for (midi, key) in layers { key.isNext = midi == target }
        guard let target, let keys else {
            star.isHidden = true
            return
        }
        let frame = keys.frame(of: target, in: bounds.size)
        let y = Pitch.isWhite(target) ? frame.maxY - frame.width * 0.62 - 92 : frame.maxY - frame.width * 1.5
        CATransaction.begin()
        CATransaction.setDisableActions(star.isHidden || UIAccessibility.isReduceMotionEnabled)
        CATransaction.setAnimationDuration(0.18)
        star.isHidden = false
        star.position = CGPoint(x: frame.midX, y: y)
        CATransaction.commit()
    }

    private func updateValues() {
        for case let element as KeyElement in accessibilityElements ?? [] {
            element.accessibilityValue =
                element.accessibilityIdentifier == target.map { "key-\($0)" } ? String(localized: "下一個") : nil
        }
    }

    private func refresh(_ midi: Midi) {
        layers[midi]?.isDown = demo.contains(midi) || touching.values.contains(midi)
    }

    private func move(_ touch: UITouch, to midi: Midi?) {
        let id = ObjectIdentifier(touch)
        let old = touching[id]
        guard old != midi else { return }
        touching[id] = midi
        if let old {
            if !touching.values.contains(old) { onLift(old) }
            refresh(old)
        }
        if let midi {
            onPress(midi)
            refresh(midi)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        #if PROBE
            Probe.touched(touches.first)
        #endif
        for touch in touches { move(touch, to: keys?.key(at: touch.location(in: self), in: bounds.size)) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { move(touch, to: keys?.key(at: touch.location(in: self), in: bounds.size)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { move(touch, to: nil) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { move(touch, to: nil) }
    }
}

private final class KeyElement: UIAccessibilityElement {
    var activate: () -> Void = {}
    override func accessibilityActivate() -> Bool {
        activate()
        return true
    }
}

private final class KeyLayer: CALayer {
    private let face = CAShapeLayer()
    private let disc = CAShapeLayer()
    private let label = CATextLayer()
    private let isWhite: Bool
    private let color: UIColor
    private let resting: UIColor

    var isDown = false { didSet { if isDown != oldValue { restyle() } } }
    var isNext = false { didSet { if isNext != oldValue { restyle() } } }

    init(midi: Midi, frame: CGRect, naming: NoteNaming) {
        isWhite = Pitch.isWhite(midi)
        color = Palette.note(Pitch.degreeBelow(midi))
        resting = isWhite ? Palette.ivory : Palette.ink
        super.init()
        self.frame = frame
        zPosition = isWhite ? 0 : 1
        let gap: CGFloat = isWhite ? 3 : 0
        let rect = CGRect(origin: .zero, size: frame.size).insetBy(dx: gap, dy: 0)
        let radius: CGFloat = isWhite ? 18 : 12
        face.path =
            UIBezierPath(
                roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight],
                cornerRadii: CGSize(width: radius, height: radius)
            ).cgPath
        face.fillColor = resting.cgColor
        addSublayer(face)
        guard isWhite else { return }

        let size = frame.width * 0.62
        disc.path = UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: size, height: size)).cgPath
        disc.fillColor = color.cgColor
        disc.frame = CGRect(x: (frame.width - size) / 2, y: frame.height - size - 24, width: size, height: size)
        addSublayer(disc)

        let text = naming.name(of: midi)
        let font = UIFont.rounded(size * (text.count > 1 ? 0.4 : 0.56))
        label.string = text
        label.font = font
        label.fontSize = font.pointSize
        label.foregroundColor = Palette.ink.cgColor
        label.alignmentMode = .center
        label.contentsScale = UITraitCollection.current.displayScale
        label.frame = CGRect(x: 0, y: (size - font.lineHeight) / 2, width: size, height: font.lineHeight)
        disc.addSublayer(label)

        let octave = Pitch.octave(of: midi)
        if octave != 0, naming == .numbers {
            let dot = CAShapeLayer()
            let r = size * 0.055
            let y = octave > 0 ? size * 0.13 : size * 0.87
            dot.path = UIBezierPath(ovalIn: CGRect(x: size / 2 - r, y: y - r, width: 2 * r, height: 2 * r)).cgPath
            dot.fillColor = Palette.ink.cgColor
            disc.addSublayer(dot)
        }
    }

    override init(layer: Any) {
        isWhite = true
        color = .clear
        resting = .clear
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func restyle() {
        CATransaction.begin()
        CATransaction.setDisableActions(isDown)
        CATransaction.setAnimationDuration(0.15)
        let next = isWhite ? resting.mixed(with: color, 0.42) : resting.mixed(with: color, 0.6)
        face.fillColor = (isDown ? color : isNext ? next : resting).cgColor
        disc.fillColor = (isDown ? Palette.ivory : color).cgColor
        CATransaction.commit()
    }
}

extension UIFont {
    static func rounded(_ size: CGFloat, _ weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
    }
}
