import SwiftUI

struct VoiceIcon: View {
    let voice: Voice

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            switch voice {
            case .piano: Self.grand(&context)
            case .electricPiano: Self.stage(&context, accent: .note(5), knobs: 2)
            case .fmPiano: Self.stage(&context, accent: .note(7), knobs: 4)
            case .pipeOrgan: Self.pipes(&context, heights: [48, 66, 84, 66, 48], colour: .note(3))
            case .smallOrgan: Self.pipes(&context, heights: [44, 56, 68], colour: .note(2))
            case .glockenspiel: Self.bars(&context, colours: [5, 5, 5, 5, 5], beaters: false)
            case .xylophone: Self.bars(&context, colours: [1, 2, 3, 4, 5], beaters: true)
            case .marimba: Self.bars(&context, colours: [2, 2, 2, 2, 2], beaters: true)
            case .classicalGuitar: Self.guitar(&context, body: Color(Palette.wood), plate: false)
            case .steelGuitar: Self.guitar(&context, body: .note(3), plate: true)
            }
        }
        .accessibilityHidden(true)
    }

    private static func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 4) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .continuous)
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    private static func grand(_ context: inout GraphicsContext) {
        var lid = Path()
        lid.move(to: CGPoint(x: 10, y: 60))
        lid.addLine(to: CGPoint(x: 10, y: 18))
        lid.addCurve(to: CGPoint(x: 60, y: 34), control1: CGPoint(x: 34, y: 4), control2: CGPoint(x: 42, y: 34))
        lid.addCurve(to: CGPoint(x: 90, y: 60), control1: CGPoint(x: 80, y: 34), control2: CGPoint(x: 90, y: 42))
        lid.closeSubpath()
        context.fill(lid, with: .color(.ink))
        context.fill(box(8, 58, 84, 22, 6), with: .color(.ink))
        context.fill(box(14, 63, 72, 12, 3), with: .color(.white))
        for x in [24, 36, 58, 70] as [CGFloat] { context.fill(box(x, 63, 5, 7, 1), with: .color(.ink)) }
        for x in [16, 78] as [CGFloat] { context.fill(box(x, 78, 7, 18, 3), with: .color(.ink)) }
    }

    private static func stage(_ context: inout GraphicsContext, accent: Color, knobs: Int) {
        context.fill(box(4, 26, 92, 38, 8), with: .color(.ink))
        context.fill(box(10, 43, 80, 16, 3), with: .color(.white))
        for x in [20, 32, 52, 64, 76] as [CGFloat] { context.fill(box(x, 43, 5, 9, 1), with: .color(.ink)) }
        for index in 0..<knobs { context.fill(circle(16 + CGFloat(index) * 13, 34.5, 4.5), with: .color(accent)) }
        var legs = Path()
        legs.move(to: CGPoint(x: 22, y: 64))
        legs.addLine(to: CGPoint(x: 74, y: 92))
        legs.move(to: CGPoint(x: 78, y: 64))
        legs.addLine(to: CGPoint(x: 26, y: 92))
        context.stroke(legs, with: .color(.ink), style: StrokeStyle(lineWidth: 6, lineCap: .round))
    }

    private static func pipes(_ context: inout GraphicsContext, heights: [CGFloat], colour: Color) {
        let total = CGFloat(heights.count) * 17 - 4
        for (index, height) in heights.enumerated() {
            let x = 50 - total / 2 + CGFloat(index) * 17
            let pipe = box(x, 88 - height, 13, height, 6)
            context.fill(pipe, with: .color(colour))
            context.stroke(pipe, with: .color(.ink), lineWidth: 4)
            context.fill(box(x + 3.5, 68, 6, 5, 2), with: .color(.ink))
        }
        context.fill(box(50 - total / 2 - 8, 84, total + 16, 12, 5), with: .color(.ink))
    }

    private static func bars(_ context: inout GraphicsContext, colours: [Int], beaters: Bool) {
        for y in [38, 66] as [CGFloat] { context.fill(box(4, y, 92, 6, 3), with: .color(.ink)) }
        for (index, degree) in colours.enumerated() {
            let inset = CGFloat(index) * 5
            let bar = box(8 + CGFloat(index) * 17.5, 14 + inset, 14, 82 - inset * 2, 5)
            context.fill(bar, with: .color(.note(degree)))
            context.stroke(bar, with: .color(.ink), lineWidth: 4)
        }
        guard beaters else { return }
        var stick = Path()
        stick.move(to: CGPoint(x: 94, y: 94))
        stick.addLine(to: CGPoint(x: 62, y: 62))
        context.stroke(stick, with: .color(.white), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        context.stroke(stick, with: .color(.ink), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        context.fill(circle(60, 60, 11), with: .color(.white))
        context.fill(circle(60, 60, 8), with: .color(.ink))
    }

    private static func guitar(_ context: inout GraphicsContext, body: Color, plate: Bool) {
        context.translateBy(x: 46, y: 54)
        context.rotate(by: .degrees(40))
        context.scaleBy(x: 0.86, y: 0.86)
        context.translateBy(x: -50, y: -54)
        context.fill(box(45, -8, 10, 54, 2), with: .color(.ink))
        context.fill(box(41, -16, 18, 15, 4), with: .color(.ink))
        var shape = Path()
        shape.move(to: CGPoint(x: 50, y: 36))
        shape.addCurve(to: CGPoint(x: 67, y: 62), control1: CGPoint(x: 78, y: 32), control2: CGPoint(x: 72, y: 54))
        shape.addCurve(to: CGPoint(x: 50, y: 108), control1: CGPoint(x: 90, y: 78), control2: CGPoint(x: 80, y: 108))
        shape.addCurve(to: CGPoint(x: 33, y: 62), control1: CGPoint(x: 20, y: 108), control2: CGPoint(x: 10, y: 78))
        shape.addCurve(to: CGPoint(x: 50, y: 36), control1: CGPoint(x: 28, y: 54), control2: CGPoint(x: 22, y: 32))
        context.fill(shape, with: .color(body))
        context.stroke(shape, with: .color(.ink), lineWidth: 5)
        if plate { context.fill(box(56, 64, 13, 22, 6), with: .color(.note(1))) }
        context.fill(circle(50, 66, 9), with: .color(.ink))
        context.fill(box(39, 88, 22, 7, 3), with: .color(.ink))
    }
}

struct InstrumentIcon: View {
    let instrument: Instrument

    var body: some View {
        if instrument == .guitar {
            VoiceIcon(voice: .classicalGuitar)
        } else {
            Canvas { context, size in
                context.scaleBy(x: size.width / 100, y: size.height / 100)
                let frame = Path(roundedRect: CGRect(x: 6, y: 18, width: 88, height: 64), cornerRadius: 10)
                context.fill(frame, with: .color(.white))
                for (index, degree) in [1, 3, 5].enumerated() {
                    let disc = CGRect(x: 13 + CGFloat(index) * 29.3, y: 60, width: 16, height: 16)
                    context.fill(Path(ellipseIn: disc), with: .color(.note(degree)))
                }
                for x in [35.3, 64.6] as [CGFloat] {
                    context.fill(Path(CGRect(x: x - 2, y: 18, width: 4, height: 64)), with: .color(.ink))
                    let black = CGRect(x: x - 9, y: 18, width: 18, height: 34)
                    context.fill(Path(roundedRect: black, cornerRadius: 4), with: .color(.ink))
                }
                context.stroke(frame, with: .color(.ink), lineWidth: 6)
            }
            .accessibilityHidden(true)
        }
    }
}
