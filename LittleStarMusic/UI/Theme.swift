import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    func mixed(with other: UIColor, _ amount: CGFloat) -> UIColor {
        var a = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(
            red: a.0 + (b.0 - a.0) * amount, green: a.1 + (b.1 - a.1) * amount, blue: a.2 + (b.2 - a.2) * amount,
            alpha: a.3)
    }
}

enum Palette {
    static let sky = UIColor(hex: 0x2E3F86)
    static let dusk = UIColor(hex: 0x1D2A63)
    static let ivory = UIColor(hex: 0xFFF8EA)
    static let ink = UIColor(hex: 0x18214D)
    static let star = UIColor(hex: 0xFFD84A)
    static let wood = UIColor(hex: 0xD9974F)
    static let rosewood = UIColor(hex: 0x4A2B2A)

    private static let notes: [UInt32] = [
        0xFF7A74, 0xFF9F45, 0xF7D038, 0x5CCB74, 0x4FC0EC, 0xA99AFB, 0xF78BC4,
    ]

    static func note(_ degree: Int) -> UIColor { UIColor(hex: notes[degree - 1]) }
}

extension Color {
    static let sky = Color(Palette.sky)
    static let dusk = Color(Palette.dusk)
    static let ivory = Color(Palette.ivory)
    static let ink = Color(Palette.ink)
    static let star = Color(Palette.star)
    static func note(_ degree: Int) -> Color { Color(Palette.note(degree)) }
}

extension Font {
    static func round(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

struct Sky: View {
    var body: some View {
        LinearGradient(colors: [.dusk, .sky], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

enum StarShape {
    static func path(in rect: CGRect) -> CGPath {
        let center = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) / 2
        let points = (0..<10).map { index -> CGPoint in
            let radius = index.isMultiple(of: 2) ? outer : outer * 0.56
            let angle = Double(index) * .pi / 5 - .pi / 2
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: (points[9].x + points[0].x) / 2, y: (points[9].y + points[0].y) / 2))
        for index in 0..<10 {
            path.addArc(tangent1End: points[index], tangent2End: points[(index + 1) % 10], radius: outer * 0.13)
        }
        path.closeSubpath()
        return path
    }
}

struct Star: Shape {
    func path(in rect: CGRect) -> Path { Path(StarShape.path(in: rect)) }
}

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct RoundButton: View {
    let symbol: String
    let label: LocalizedStringKey
    var fill = Color.ivory
    var nudge: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 27, weight: .bold))
                .foregroundColor(.ink)
                .offset(x: nudge)
                .frame(width: 64, height: 64)
                .background(Circle().fill(fill))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(label))
    }
}
