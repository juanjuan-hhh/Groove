import SwiftUI

/// "歌曲" 标签页：全部歌曲，按当前排序方式排列
struct SongsTab: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let list = library.sorted(library.tracks, by: library.sort, ascending: library.ascending)
        SongListView(tracks: list, sections: library.sections(for: list, sort: library.sort), showSortMenu: true)
    }
}

/// 窗口够宽时歌曲列表分栏显示：歌名 | 歌手 | 专辑 | 格式 | 时长（和 Apple Music 的「歌曲」页一样）
private struct SongListWideKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var songListWide: Bool {
        get { self[SongListWideKey.self] }
        set { self[SongListWideKey.self] = newValue }
    }
}

/// 分栏时各栏的宽度（表头和每一行共用，保证对齐）
enum SongColumns {
    static let minWidth: CGFloat = 860   // 窗口内容宽过这个才分栏
    static let format: CGFloat = 150
    static let time: CGFloat = 48
    static let menu: CGFloat = 24
    static let leading: CGFloat = 24
    /// 列表滚动条的宽度（系统的值）：最右边这一条留给滚动条，字母条和每行的内容都在它左边
    static let scroller: CGFloat = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
    /// 右边：滚动条 + 字母条（18 + 两边各 6）+ 6
    static let trailing: CGFloat = scroller + 30
}

/// 歌曲列表（带顶部的 播放全部 / 随机 / 循环 / 排序，和右侧 A–Z 索引）
struct SongListView: View {
    let tracks: [Track]
    var sections: [TrackSection]? = nil
    var showSortMenu = false
    var playlistID: UUID? = nil

    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(\.miniBarHeight) private var miniBarHeight

    /// 字母表弹窗：打开时是当前点的那个字母，关着是 nil
    @State private var pickerLetter: String?
    /// 在字母表里选了哪个字母，列表跳过去
    @State private var jumpTarget: String?
    /// 弹窗打开时拿到键盘焦点，才收得到 Esc
    @FocusState private var pickerFocused: Bool

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= SongColumns.minWidth
            content(wide: wide).environment(\.songListWide, wide)
                .overlay {
                    if let current = pickerLetter, let sections {
                        letterPickerOverlay(current: current, available: Set(sections.map(\.id)),
                                            listFrame: geo.frame(in: .global))
                    }
                }
        }
        .animation(.easeOut(duration: 0.15), value: pickerLetter)
    }

    /// 字母表浮在窗口正中间：歌曲列表在顶栏下面、一直到窗口底，所以往上挪半个顶栏的高度；
    /// 遮罩也往上盖住顶栏。点遮罩或按 Esc 关闭
    private func letterPickerOverlay(current: String, available: Set<String>, listFrame: CGRect) -> some View {
        let top = max(listFrame.minY, 0)
        return ZStack {
            Color.black.opacity(0.35)
                .padding(.top, -top)
                .contentShape(Rectangle())
                .onTapGesture { pickerLetter = nil }
            LetterPicker(current: current, available: available) { picked in
                pickerLetter = nil
                jumpTarget = picked
            }
            .fixedSize()
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 6))
            .offset(y: -top / 2)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($pickerFocused)
        .onAppear { pickerFocused = true }
        .onKeyPress(.escape) {
            pickerLetter = nil
            return .handled
        }
        .transition(.opacity)
    }

    private func content(wide: Bool) -> some View {
        VStack(spacing: 0) {
            header
            if wide && !tracks.isEmpty { columnHeader }
            if tracks.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note").font(.system(size: 36)).foregroundStyle(Theme.faint)
                    Text(library.isScanning ? "正在扫描…" : "没有歌曲").font(.ui(14)).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Button {
                if player.shuffle { player.playShuffled(tracks) } else { player.play(tracks) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .offset(x: 1)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.accent))
                    Text("\(tracks.count) 首歌曲").font(.ui(15, .bold)).foregroundStyle(Theme.text)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(tracks.isEmpty)

            if library.isScanning && library.showsScanProgress {
                ProgressView().controlSize(.small)
                Text("正在扫描 \(library.scanned)/\(library.scanTotal)")
                    .font(.ui(12))
                    .foregroundStyle(Theme.secondary)
            }

            Spacer()

            IconButton(systemName: "shuffle", active: player.shuffle, help: player.shuffle ? "随机播放：开" : "随机播放：关") {
                player.toggleShuffle()
            }
            .foregroundStyle(player.shuffle ? Theme.accent : Theme.secondary)
            IconButton(systemName: player.repeatMode.symbol, help: player.repeatMode.label) {
                player.cycleRepeat()
            }
            .foregroundStyle(player.repeatMode == .off ? Theme.secondary : Theme.accent)
            if showSortMenu { sortMenu }
        }
        .padding(.leading, 24)
        .padding(.trailing, 20)
        .padding(.vertical, 8)
    }

    /// 分栏时的表头
    private var columnHeader: some View {
        HStack(spacing: 12) {
            Text("歌名").padding(.leading, 58).frame(maxWidth: .infinity, alignment: .leading)
            Text("歌手").frame(maxWidth: .infinity, alignment: .leading)
            Text("专辑").frame(maxWidth: .infinity, alignment: .leading)
            Text("格式").frame(width: SongColumns.format, alignment: .leading)
            Text("时长").frame(width: SongColumns.time, alignment: .trailing)
            Color.clear.frame(width: SongColumns.menu, height: 1)
        }
        .font(.ui(11, .bold))
        .foregroundStyle(Theme.faint)
        .padding(.leading, SongColumns.leading)
        .padding(.trailing, SongColumns.trailing)
        .padding(.vertical, 6)
    }

    private var sortMenu: some View {
        Menu {
            ForEach(SongSort.allCases) { option in
                Button {
                    library.setSort(option)
                } label: {
                    if library.sort == option {
                        Label("按\(option.rawValue)", systemImage: "checkmark")
                    } else {
                        Text("按\(option.rawValue)")
                    }
                }
            }
            Divider()
            Button(library.ascending ? "改为倒序" : "改为正序") { library.toggleAscending() }
        } label: {
            Image(systemName: "arrow.up.arrow.down").font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .iconBacking(29)
        .help("排序")
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let sections {
                        ForEach(sections) { section in
                            Button { pickerLetter = section.id } label: {
                                ChipText(text: section.id, color: Theme.chip, foreground: Theme.text, font: .ui(12, .heavy), hPad: 9, vPad: 2)
                            }
                                .buttonStyle(.plain)
                                .help("跳到其他字母")
                                .padding(.horizontal, 24)
                                .padding(.top, 14)
                                .padding(.bottom, 4)
                                .id("section-\(section.id)")
                            ForEach(section.tracks) { row($0) }
                        }
                    } else {
                        ForEach(tracks) { row($0) }
                    }
                }
                .padding(.bottom, 12)
            }
            // 上面没有分隔线了：列表滚上去时在顶边轻轻淡出，不是一刀切
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    Color.black
                }
            }
            .onChange(of: jumpTarget) { _, letter in
                guard let letter else { return }
                proxy.scrollTo("section-\(letter)", anchor: .top)
                jumpTarget = nil
            }
            .overlay(alignment: .trailing) {
                if let sections, sections.count > 1 {
                    AlphabetIndex(letters: sections.map(\.id)) { letter in
                        proxy.scrollTo("section-\(letter)", anchor: .top)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let current = player.current, tracks.contains(where: { $0.id == current.id }) {
                    Button {
                        withAnimation { proxy.scrollTo(current.id, anchor: .center) }
                    } label: {
                        Image(systemName: "scope")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Theme.accent))
                            .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 40)
                    .padding(.bottom, 16 + miniBarHeight)
                    .help("定位到正在播放的歌曲")
                }
            }
        }
    }

    private func row(_ track: Track) -> some View {
        TrackRow(track: track, playlistID: playlistID) {
            player.play(tracks, startAt: tracks.firstIndex { $0.id == track.id } ?? 0)
        }
        .id(track.id)
    }
}

struct TrackRow: View {
    let track: Track
    var playlistID: UUID?
    let onPlay: () -> Void

    @Environment(PlayerController.self) private var player
    @Environment(\.songListWide) private var wide
    @State private var hovering = false

    var body: some View {
        Group {
            if wide { wideRow } else { narrowRow }
        }
        .padding(.leading, SongColumns.leading)
        .padding(.trailing, SongColumns.trailing)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: Theme.rowRadius, style: .continuous)
                .fill(hovering ? Theme.rowHover : (isCurrent ? Theme.rowCurrent : .clear))
                .padding(.horizontal, 10)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: onPlay)
        .contextMenu { TrackMenuItems(track: track, playlistID: playlistID, onPlay: onPlay) }
        .help("双击播放")
    }

    private var isCurrent: Bool { player.current?.id == track.id }

    /// 宽窗口：分栏
    private var wideRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                ArtworkView(track: track, size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title)
                        .font(.ui(14, isCurrent ? .bold : .medium))
                        .foregroundStyle(isCurrent ? Theme.accent : Theme.text)
                        .lineLimit(1)
                    QualityBadge(track: track)
                }
                Spacer(minLength: 4)
                if isCurrent { PlayingBars(isPlaying: player.isPlaying) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(track.artist).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(track.album).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(track.formatDescription).lineLimit(1).frame(width: SongColumns.format, alignment: .leading)
            Text(formatTime(track.duration)).monospacedDigit().frame(width: SongColumns.time, alignment: .trailing)
            menu.frame(width: SongColumns.menu)
        }
        .font(.ui(13))
        .foregroundStyle(Theme.secondary)
    }

    private var menu: some View {
        Menu {
            TrackMenuItems(track: track, playlistID: playlistID, onPlay: onPlay)
        } label: {
            Image(systemName: "ellipsis").foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(hovering ? 1 : 0.45)
    }

    /// 窄窗口：两行
    private var narrowRow: some View {
        HStack(spacing: 12) {
            ArtworkView(track: track, size: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.ui(14, isCurrent ? .bold : .medium))
                    .foregroundStyle(isCurrent ? Theme.accent : Theme.text)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    QualityBadge(track: track)
                    Text("\(track.artist) | \(formatTime(track.duration))")
                        .font(.ui(12))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if isCurrent {
                PlayingBars(isPlaying: player.isPlaying)
            }
            menu
        }
    }
}

/// 字母表：A–Z 和 #，7 个一行；没有歌的字母是灰的，点不了
private struct LetterPicker: View {
    let current: String
    let available: Set<String>
    let onSelect: (String) -> Void

    private static let letters = (UnicodeScalar("A").value...UnicodeScalar("Z").value)
        .compactMap { UnicodeScalar($0).map { String(Character($0)) } } + ["#"]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 6), count: 7), spacing: 6) {
            ForEach(Self.letters, id: \.self) { letter in
                let enabled = available.contains(letter)
                Button { onSelect(letter) } label: {
                    Text(letter)
                        .font(.ui(13, .heavy))
                        .foregroundStyle(letter == current ? Theme.ink : (enabled ? Theme.text : Theme.faint))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(letter == current ? Theme.accent : (enabled ? Theme.chip : Color.clear)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
            }
        }
        .padding(16)
    }
}

/// 右侧的 A–Z 快速索引：点一下或者按住上下拖动都能跳，旁边显示一个大字母（和 iPhone 版一样）；
/// 支持力度感应的触控板每换一个字母轻轻震一下
struct AlphabetIndex: View {
    let letters: [String]
    let onSelect: (String) -> Void

    /// 鼠标正停在哪个字母上（松开后为 nil）
    @State private var active: String?

    private let rowHeight: CGFloat = 15
    private let vPad: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Text(letter)
                    .font(.ui(10, .bold))
                    .foregroundStyle(active == letter ? Theme.accent : Theme.secondary)
                    .frame(width: 18, height: rowHeight)
            }
        }
        .padding(.vertical, vPad)
        .background(Capsule().fill(Theme.panel))
        // 右边让出滚动条的位置，滚动条不被字母条盖住
        .padding(.leading, 6)
        .padding(.trailing, SongColumns.scroller)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let i = Int(((value.location.y - vPad) / rowHeight).rounded(.down))
                    let letter = letters[min(max(i, 0), letters.count - 1)]
                    guard letter != active else { return }
                    active = letter
                    onSelect(letter)
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
                .onEnded { _ in
                    withAnimation(.easeOut(duration: 0.2)) { active = nil }
                }
        )
        // 左边显示一个大字母，知道现在到了哪
        .overlay(alignment: .leading) {
            if let active {
                Text(active)
                    .font(.ui(26, .heavy))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(Theme.accent))
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                    .offset(x: -64)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .padding(.trailing, 0)
    }
}
