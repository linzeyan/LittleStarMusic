import SwiftUI

struct GrownUpsView: View {
    @ObservedObject var app: AppModel
    @ObservedObject var library: SongLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Draft?
    @State private var deleting: LibrarySong?
    @State private var problem: String?

    var body: some View {
        NavigationView {
            Form {
                mySongs
                Section(tr("琴鍵上的標示")) {
                    Picker(tr("琴鍵上的標示"), selection: $app.naming) {
                        Text(verbatim: "1 2 3").tag(NoteNaming.numbers)
                        Text(verbatim: "Do Re Mi").tag(NoteNaming.solfege)
                        Text(verbatim: "C D E").tag(NoteNaming.letters)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }
                Section {
                    Picker(tr("語言"), selection: $app.language) {
                        Text(verbatim: "正體中文").tag(Language.chinese)
                        Text(verbatim: "English").tag(Language.english)
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("language")
                } header: {
                    Text(verbatim: "語言 Language")
                }
                Section(tr("陪孩子彈之前")) {
                    if app.sound.isOnBluetooth {
                        Label(tr("聲音正從藍牙播放，會比手指慢一點。改用 iPad 的喇叭或有線耳機，聲音才跟得上。"), systemImage: "wave.3.right")
                            .padding(.vertical, 4)
                    }
                    Label(
                        tr("好幾根手指一起滑，iPad 可能會切換到別的 App。到「設定 › 輔助使用 › 引導使用模式」打開它，回到這裡連按三下主畫面按鈕或頂端按鈕，就會留在這個 App。"),
                        systemImage: "hand.raised"
                    )
                    .padding(.vertical, 4)
                }
                Section(tr("來源")) {
                    NavigationLink(tr("聲音與圖片的來源")) { CreditsView() }.frame(minHeight: 44)
                }
            }
            .navigationTitle(tr("大人專區"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成")) { dismiss() }.accessibilityIdentifier("done")
                }
            }
        }
        .navigationViewStyle(.stack)
        .fullScreenCover(item: $editing) {
            SongEditor(draft: $0, library: library, sound: app.sound, naming: app.naming)
        }
        .alert(
            tr("要刪除「\(deleting?.song.displayTitle ?? "")」嗎？"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting
        ) { item in
            Button(tr("刪除"), role: .destructive) {
                do { try library.delete(item.id) } catch { problem = error.localizedDescription }
            }
            Button(tr("取消"), role: .cancel) {}
        } message: { _ in
            Text(tr("刪除後無法復原。"))
        }
        .alert(tr("沒有刪除"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
        } message: {
            Text(problem ?? "")
        }
    }

    private var mySongs: some View {
        Section {
            ForEach(library.mine) { item in
                HStack(spacing: 12) {
                    ArtPicture(name: item.song.art).frame(width: 36, height: 36)
                    Text(item.song.displayTitle)
                    Spacer()
                    Button(tr("編輯")) { editing = Draft(item, text: library.text(of: item.id)) }
                        .buttonStyle(.borderless)
                    Button(tr("刪除"), role: .destructive) { deleting = item }
                        .buttonStyle(.borderless)
                        .padding(.leading, 12)
                }
                .frame(minHeight: 44)
            }
            Button {
                editing = Draft()
            } label: {
                Label(tr("新增曲子"), systemImage: "plus")
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("add-song")
        } header: {
            Text(tr("我的曲子"))
        } footer: {
            Text(tr("寫下簡譜，就能讓孩子跟著彈。曲子只存在這台 iPad。"))
        }
    }
}

struct Draft: Identifiable {
    let id = UUID()
    var songID: String?
    var title = ""
    var bpm = 90
    var strum = 1
    var art = "2b50"
    var body = ""

    init() {}

    init(_ item: LibrarySong, text: String?) {
        songID = item.id
        title = item.song.title
        bpm = Int(item.song.bpm)
        strum = item.song.beatsPerStrum
        art = item.song.art
        body = SongParser.body(of: text ?? "")
    }

    var text: String { SongParser.text(title: title, bpm: bpm, strum: strum, art: art, body: body) }
}

struct SongEditor: View {
    @State var draft: Draft
    let library: SongLibrary
    let sound: SoundEngine
    let naming: NoteNaming
    @Environment(\.dismiss) private var dismiss
    @State private var preview: PlayModel?
    @State private var problem: String?

    private var result: Result<Song, SongError> {
        do { return .success(try SongParser.parse(draft.text)) } catch {
            return .failure(error as? SongError ?? SongError(reason: .empty, range: nil))
        }
    }

    private var hasTitle: Bool { !draft.title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let result = result
        let isValid = (try? result.get()) != nil
        NavigationView {
            Form {
                Section {
                    TextField(tr("曲名"), text: $draft.title).accessibilityIdentifier("title")
                    Stepper(tr("速度 \(draft.bpm)"), value: $draft.bpm, in: 40...200, step: 5)
                    Stepper(tr("每刷一下 \(draft.strum) 拍"), value: $draft.strum, in: 1...4)
                    pictures
                }
                Section {
                    TextEditor(text: $draft.body)
                        .font(.system(size: 22, weight: .medium, design: .monospaced))
                        .disableAutocorrection(true)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.numbersAndPunctuation)
                        .frame(minHeight: 120)
                        .accessibilityLabel(Text(tr("簡譜")))
                        .accessibilityIdentifier("notes")
                } header: {
                    Text(tr("簡譜"))
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("範例：[C] 1 1 5 5 | [F] 6 6 [C] 5 -"))
                        Text(tr("1' 高八度，5, 低八度，#4 升，b7 降，0 休息，5_ 半拍，5. 一拍半，- 多一拍。"))
                        Text(tr("[C] 是從這裡開始的和弦，可以用 C、Dm、Em、F、G、Am。"))
                    }
                    .padding(.top, 4)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                verdict(result)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)
            }
            .navigationTitle(draft.songID == nil ? tr("新增曲子") : tr("編輯曲子"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    HStack(spacing: 20) {
                        Button(tr("聽聽看")) { listen(result) }.disabled(!isValid)
                        Button(tr("儲存"), action: save).disabled(!isValid || !hasTitle).accessibilityIdentifier("save")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onDisappear { preview?.stop() }
        .alert(tr("沒有存起來"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
        } message: {
            Text(problem ?? "")
        }
    }

    private var pictures: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ArtPicture.names, id: \.self) { name in
                    Button {
                        draft.art = name
                    } label: {
                        ArtPicture(name: name).frame(width: 40, height: 40).padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.ink, lineWidth: draft.art == name ? 3 : 0))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(tr("圖片")))
                    .accessibilityAddTraits(draft.art == name ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private func verdict(_ result: Result<Song, SongError>) -> some View {
        switch result {
        case .success(let song):
            ScoreStrip(song: song, current: 0, naming: naming, showsChords: song.hasGuitar, bead: 40)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.dusk))
            if !song.hasGuitar {
                Label(tr("還沒有和弦，這首只會出現在電子琴。"), systemImage: "info.circle").foregroundColor(.secondary)
            }
        case .failure(let error):
            Label(error.reason.message, systemImage: "exclamationmark.triangle.fill")
                .foregroundColor(Color(UIColor(hex: 0xA3341F)))
                .accessibilityIdentifier("problem")
        }
    }

    private func listen(_ result: Result<Song, SongError>) {
        preview?.stop()
        guard case .success(let song) = result else { return }
        let play = PlayModel(song: song, instrument: .keyboard, voice: .piano, sound: sound)
        play.toggleDemo()
        preview = play
    }

    private func save() {
        do {
            try library.save(draft.text, id: draft.songID)
            dismiss()
        } catch {
            problem = error.localizedDescription
        }
    }
}

struct CreditsView: View {
    var body: some View {
        Form {
            Section(tr("聲音")) {
                row(
                    tr("鋼琴、電鋼琴、風琴、鐵琴、木琴、馬林巴"),
                    "Versilian Community Sample Library, Versilian Studios LLC. CC0 1.0")
                row(tr("古典吉他"), "FreePats Spanish Classical Guitar. CC0 1.0")
                row(tr("木吉他"), "Shinyguitar, Karoryfer Samples. CC0 1.0")
            }
            Section(tr("圖片")) {
                row(tr("曲子的圖"), "Fluent Emoji, Microsoft Corporation. MIT License")
                if let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil, subdirectory: "Art"),
                    let license = try? String(contentsOf: url, encoding: .utf8)
                {
                    Text(license).font(.footnote).foregroundColor(.secondary)
                }
            }
            Section(tr("曲子")) {
                Text(tr("內建曲子的旋律都已經是公有領域。"))
            }
        }
        .navigationTitle(tr("聲音與圖片的來源"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ what: String, _ source: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(what)
            Text(verbatim: source).font(.footnote).foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}
