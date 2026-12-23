import SwiftUI

struct PlayScreen: View {
    @ObservedObject var app: AppModel
    @ObservedObject var play: PlayModel
    @State private var picksVoice = false

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                topBar.padding(.horizontal, 20).padding(.top, 14)
                if let song = play.song, let guide = play.guide {
                    ScoreStrip(
                        song: song, current: guide.noteIndex, naming: app.naming,
                        showsChords: play.instrument == .guitar, tintsByChord: play.instrument == .guitar,
                        bead: min(88, max(64, proxy.size.height * 0.085))
                    )
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                } else {
                    Spacer().frame(height: 20)
                }
                if play.instrument == .keyboard {
                    Keyboard(play: play, naming: app.naming).padding(.horizontal, 6)
                } else {
                    Guitar(play: play).padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
            .overlay { if picksVoice { voicePicker } }
            .overlay { if play.isCelebrating { Celebration() } }
        }
        .ignoresSafeArea(edges: .bottom)
        .id(ObjectIdentifier(play))
    }

    private var topBar: some View {
        HStack(spacing: 16) {
            RoundButton(symbol: "chevron.left", label: tr("返回"), nudge: -2) { app.back() }
                .accessibilityIdentifier("back")
            Text(play.song?.displayTitle ?? "")
                .font(.round(22, .semibold))
                .foregroundColor(.ivory.opacity(0.8))
                .lineLimit(1)
            Spacer()
            if play.song != nil {
                RoundButton(
                    symbol: play.isDemo ? "stop.fill" : "play.fill", label: play.isDemo ? tr("停止") : tr("聽一次"),
                    fill: play.isDemo ? .star : .ivory, nudge: play.isDemo ? 0 : 3
                ) { play.toggleDemo() }
                .accessibilityIdentifier("demo")
            }
            Button {
                withAnimation(.easeOut(duration: 0.15)) { picksVoice.toggle() }
            } label: {
                VoiceIcon(voice: play.voice).frame(width: 40, height: 40)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(picksVoice ? Color.star : .ivory))
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Text(tr("音色")))
            .accessibilityValue(Text(play.voice.name))
            .accessibilityIdentifier("voice")
            if play.song?.hasGuitar ?? true {
                Button {
                    app.switchInstrument()
                } label: {
                    InstrumentIcon(instrument: play.instrument.other).frame(width: 42, height: 42)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.ivory))
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(Text(tr("換成\(play.instrument.other.name)")))
                .accessibilityIdentifier("switch")
            }
        }
    }

    private var voicePicker: some View {
        let columns = play.instrument == .keyboard ? 4 : 2
        return ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture { picksVoice = false }
                .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(124), spacing: 12), count: columns), spacing: 12) {
                ForEach(play.instrument.voices) { voice in
                    Button {
                        app.choose(voice)
                        picksVoice = false
                    } label: {
                        VStack(spacing: 8) {
                            VoiceIcon(voice: voice).frame(width: 60, height: 60)
                            Text(voice.name).font(.round(17, .semibold)).foregroundColor(.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, 6)
                        }
                        .frame(width: 124, height: 124)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(voice == play.voice ? Color.star : Color.white))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(voice == play.voice ? .isSelected : [])
                    .accessibilityIdentifier("voice-\(voice.rawValue)")
                }
            }
            .fixedSize()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 36, style: .continuous).fill(Color.ivory))
            .padding(.top, 90)
            .padding(.trailing, 20)
        }
        .transition(.opacity)
        .accessibilityAddTraits(.isModal)
    }
}

struct Celebration: View {
    @State private var isOut = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let spread = isOut || reduceMotion
        ZStack {
            ForEach(0..<14, id: \.self) { index in
                let angle = Double(index) / 14 * 2 * .pi - .pi / 2
                let reach: Double = index.isMultiple(of: 2) ? 330 : 230
                Star().fill(Color.note(index % 7 + 1))
                    .frame(width: 74, height: 74)
                    .offset(x: spread ? cos(angle) * reach : 0, y: spread ? sin(angle) * reach : 0)
                    .opacity(isOut ? 1 : 0)
            }
            Star().fill(Color.star)
                .overlay(Star().stroke(Color.ink, lineWidth: 6))
                .frame(width: 300, height: 300)
                .scaleEffect(spread ? 1 : 0.4)
                .opacity(isOut ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(tr("彈完了")))
        .accessibilityIdentifier("celebration")
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.55, dampingFraction: 0.6)) {
                isOut = true
            }
            UIAccessibility.post(notification: .announcement, argument: tr("彈完了"))
        }
    }
}
