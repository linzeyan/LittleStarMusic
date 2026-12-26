import SwiftUI

struct RootView: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: SongLibrary

    var body: some View {
        ZStack {
            Sky()
            if app.screen == .home {
                HomeView(app: app, library: library).transition(.opacity)
            } else {
                ShelfView(app: app, library: library)
                    .opacity(app.screen == .shelf ? 1 : 0)
                    .allowsHitTesting(app.screen == .shelf)
                    .accessibilityHidden(app.screen != .shelf)
                    .transition(.opacity)
            }
            if app.screen == .play, let play = app.play {
                PlayScreen(app: app, play: play).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: app.screen)
    }
}

struct HomeView: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: SongLibrary
    @State private var showsGrownUps = false

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 28) {
                door(.keyboard) { KeysPicture() }
                door(.guitar) { GuitarPicture() }
            }
            .frame(height: min(proxy.size.height * 0.68, 620))
            .padding(.horizontal, 44)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .topTrailing) {
            HoldButton { showsGrownUps = true }.padding(20)
        }
        .fullScreenCover(isPresented: $showsGrownUps) { GrownUpsView(app: app, library: library) }
    }

    private func door<Picture: View>(_ instrument: Instrument, @ViewBuilder picture: () -> Picture) -> some View {
        Button {
            app.openShelf(instrument)
        } label: {
            picture()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(instrument.name))
        .accessibilityIdentifier("open-\(instrument.rawValue)")
    }
}

struct HoldButton: View {
    let action: () -> Void
    @State private var isHolding = false

    var body: some View {
        Image(systemName: "gearshape.fill")
            .font(.system(size: 26, weight: .bold))
            .foregroundColor(.ivory.opacity(0.85))
            .frame(width: 64, height: 64)
            .background(
                Circle().trim(from: 0, to: isHolding ? 1 : 0)
                    .stroke(Color.star, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: isHolding ? 1 : 0.15), value: isHolding)
            )
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 1, maximumDistance: 40, perform: action) { isHolding = $0 }
            .accessibilityElement()
            .accessibilityLabel(Text(tr("大人專區")))
            .accessibilityHint(Text(tr("長按一秒打開")))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .accessibilityIdentifier("grown-ups")
    }
}

private struct KeysPicture: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / 5
            let height = proxy.size.height
            ZStack(alignment: .topLeading) {
                Color.ink
                ForEach(0..<5, id: \.self) { index in
                    ZStack(alignment: .bottom) {
                        RoundedBottom(radius: 22).fill(Color.ivory)
                        Circle().fill(Color.note(index + 1))
                            .frame(width: width * 0.66, height: width * 0.66)
                            .padding(.bottom, 26)
                    }
                    .frame(width: width - 6, height: height - 18)
                    .offset(x: CGFloat(index) * width + 3)
                }
                ForEach([1, 2, 4], id: \.self) { edge in
                    RoundedBottom(radius: 14).fill(Color.ink)
                        .frame(width: width * 0.56, height: height * 0.52)
                        .offset(x: CGFloat(edge) * width - width * 0.28)
                }
                Star().fill(Color.star)
                    .overlay(Star().stroke(Color.ink, lineWidth: 4))
                    .frame(width: width * 0.7, height: width * 0.7)
                    .position(x: width * 2.5, y: height - width * 0.66 - 82)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct RoundedBottom: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let radii = CGSize(width: radius, height: radius)
        return Path(
            UIBezierPath(roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: radii).cgPath)
    }
}

private struct GuitarPicture: View {
    var body: some View {
        GeometryReader { proxy in
            let hole = min(proxy.size.width, proxy.size.height) * 0.62
            ZStack {
                Color(Palette.wood)
                Circle()
                    .strokeBorder(
                        Color(Palette.rosewood).opacity(0.55), style: StrokeStyle(lineWidth: 12, dash: [7, 7])
                    )
                    .frame(width: hole + 56, height: hole + 56)
                Circle().fill(Color(Palette.rosewood)).frame(width: hole, height: hole)
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { index in
                        Rectangle().fill(Color.ivory)
                            .frame(height: 11 - CGFloat(index) * 1.4)
                            .shadow(color: .black.opacity(0.3), radius: 1, y: 4)
                            .frame(maxHeight: .infinity)
                    }
                }
                .padding(.vertical, proxy.size.height * 0.06)
            }
        }
        .accessibilityHidden(true)
    }
}

struct ShelfView: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: SongLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                RoundButton(symbol: "chevron.left", label: tr("返回"), nudge: -2) { app.back() }
                    .accessibilityIdentifier("back")
                InstrumentIcon(instrument: app.instrument).frame(width: 60, height: 60)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 172, maximum: 230), spacing: 18)], spacing: 18) {
                    card(title: tr("自由彈"), id: "free") {
                        app.open(nil)
                    } picture: {
                        FreePlayPicture()
                    }
                    ForEach(library.songs(for: app.instrument)) { item in
                        card(title: item.song.displayTitle, id: item.id) {
                            app.open(item.song)
                        } picture: {
                            ArtPicture(name: item.song.art)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
    }

    private func card<Picture: View>(
        title: String, id: String, action: @escaping () -> Void, @ViewBuilder picture: () -> Picture
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                picture().frame(width: 104, height: 104)
                Text(title).font(.round(18, .semibold)).foregroundColor(.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(height: 44)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 196)
            .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color.ivory))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier("song-\(id)")
    }
}

struct ArtPicture: View {
    let name: String

    private static let folder = Bundle.main.url(forResource: "Art", withExtension: nil)

    static let names: [String] = {
        let files = folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        return files.filter { $0.hasSuffix(".png") }.map { String($0.dropLast(4)) }.sorted()
    }()

    static func exists(_ name: String) -> Bool { names.contains(name) }

    private static var loaded: [String: UIImage] = [:]

    private static func picture(_ name: String) -> UIImage? {
        if let picture = loaded[name] { return picture }
        let path = folder?.appendingPathComponent(name + ".png").path
        loaded[name] = path.flatMap(UIImage.init(contentsOfFile:))
        return loaded[name]
    }

    var body: some View {
        if let image = Self.picture(name) {
            Image(uiImage: image).resizable().scaledToFit().accessibilityHidden(true)
        } else {
            Star().fill(Color.star).overlay(Star().stroke(Color.ink, lineWidth: 3)).padding(8)
                .accessibilityHidden(true)
        }
    }
}

private struct FreePlayPicture: View {
    var body: some View {
        ZStack {
            ForEach(0..<7, id: \.self) { index in
                let angle = Double(index) / 7 * 2 * .pi - .pi / 2
                Circle().fill(Color.note(index + 1)).frame(width: 28, height: 28)
                    .offset(x: cos(angle) * 37, y: sin(angle) * 37)
            }
        }
        .accessibilityHidden(true)
    }
}
