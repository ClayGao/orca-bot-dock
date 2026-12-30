import SwiftUI

struct SheetHost: View {
    let dock: Dock
    let store: Store
    let bot: Bot?

    var body: some View {
        let shown = dock.stage.sheet.value
        if shown > 0.01 {
            ZStack(alignment: .top) {
                Color.black.opacity(0.45 * shown).padding(.top, -58).padding(.bottom, -900).contentShape(Rectangle()).onTapGesture { dock.show(nil) }
                content
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.sheet).shadow(color: .black.opacity(0.35), radius: 18, y: 8 * Look.shadowSign))
                    .padding(.horizontal, 12)
                    .measured { dock.measured(.sheet, $0 + (bot == nil ? 50 : 58) + 16, for: bot?.id) }
                    .opacity(shown)
                    .offset(y: -8 * (1 - shown))
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if dock.lastSheet == .chats, let bot { ChatList(dock: dock, store: store, bot: bot) } else if dock.lastSheet == .item, let peek = store.peek { ItemCard(dock: dock, words: store.words, peek: peek) } else { OptionList(dock: dock) }
    }
}

struct ChatList: View {
    let dock: Dock
    let store: Store
    let bot: Bot

    var body: some View {
        let rows = VStack(spacing: 2) {
            ForEach(bot.chats) { chat in
                Button {
                    store.choose(chat: chat.id, for: bot.id)
                    dock.show(nil)
                } label: {
                    HStack(spacing: 8) {
                        Text(store.words.title(chat)).font(Look.bodyFont).foregroundStyle(Look.text).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 8)
                        if chat.id == bot.chat { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.soft) }
                    }
                }
                .buttonStyle(QuietButton(padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12), radius: 12, filled: false))
            }
        }
        .padding(6)
        if bot.chats.count > 8 {
            ScrollView { rows }.frame(height: 300).scrollIndicators(.never)
        } else {
            rows
        }
    }
}

struct ItemCard: View {
    let dock: Dock
    let words: Words
    let peek: Peek
    @State private var height = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "#\(peek.number)" + (peek.info.map { " · " + words.status($0.status) } ?? "")).font(.system(size: 11.5)).foregroundStyle(Look.faint)
                    if let info = peek.info { Text(info.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Look.text).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 4)
                Button { dock.show(nil) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.soft).frame(width: 24, height: 24) }
                    .buttonStyle(QuietButton(padding: EdgeInsets(), radius: 12, filled: false))
                    .accessibilityLabel(words.close)
            }
            if let info = peek.info {
                Window(height: min(height, max(120, dock.stage.layout.tallest - 190)), natural: $height) {
                    VStack(alignment: .leading, spacing: 12) {
                        if !info.note.isEmpty { Prose(source: info.note).equatable() }
                        if !info.description.isEmpty { Prose(source: info.description).equatable() }
                        if info.note.isEmpty, info.description.isEmpty { Text(words.noDescription).font(Look.bodyFont).foregroundStyle(Look.soft) }
                        if !info.doneMeans.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(words.doneMeans).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Look.faint)
                                Prose(source: info.doneMeans).equatable()
                            }
                        }
                    }
                }
            } else {
                Text(peek.failed ? words.itemUnread : words.readingItem).font(Look.bodyFont).foregroundStyle(Look.soft)
            }
        }
        .padding(16)
    }
}

struct OptionList: View {
    let dock: Dock
    private var words: Words { dock.words }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(words.position).font(.system(size: 12, weight: .medium)).foregroundStyle(Look.soft).padding(.leading, 4)
            HStack(spacing: 8) {
                ForEach([Placement.left, .top, .right], id: \.self) { place in
                    Button { dock.place(place) } label: {
                        VStack(spacing: 7) {
                            Miniature(placement: place, chosen: place == dock.placement)
                            Text(words.place(place)).font(.system(size: 12, weight: place == dock.placement ? .semibold : .regular)).foregroundStyle(place == dock.placement ? Look.text : Look.soft)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QuietButton(padding: EdgeInsets(top: 10, leading: 6, bottom: 9, trailing: 6), radius: 13, filled: place == dock.placement))
                    .accessibilityAddTraits(place == dock.placement ? .isSelected : [])
                }
            }
            if dock.surroundings.displays.count > 1 { displays }
            VStack(alignment: .leading, spacing: 3) {
                Button { dock.onHide() } label: {
                    Text(words.hide).font(Look.bodyFont).foregroundStyle(Look.text).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(QuietButton(padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12), radius: 12))
                Text(words.hideHint).font(.system(size: 11)).foregroundStyle(Look.faint).padding(.leading, 4).padding(.top, 2)
            }
        }
        .padding(14)
    }

    private var displays: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(words.display).font(.system(size: 12, weight: .medium)).foregroundStyle(Look.soft).padding(.leading, 4)
            row(words.mainDisplay, nil)
            ForEach(Array(dock.surroundings.displays.enumerated()), id: \.offset) { at, name in row(name, at) }
        }
    }

    private func row(_ name: String, _ at: Int?) -> some View {
        Button { dock.onDisplay(at) } label: {
            HStack {
                Text(name).font(Look.bodyFont).foregroundStyle(Look.text).lineLimit(1)
                Spacer()
                if dock.surroundings.display == at { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.soft) }
            }
        }
        .buttonStyle(QuietButton(padding: EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12), radius: 11, filled: false))
    }
}

struct Miniature: View {
    let placement: Placement
    let chosen: Bool

    var body: some View {
        let ink = Color.white.opacity(chosen ? 0.92 : 0.5)
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.12)).frame(width: 52, height: 33)
            .overlay(alignment: placement == .left ? .leading : placement == .right ? .trailing : .top) {
                switch placement {
                case .left: UnevenRoundedRectangle(bottomTrailingRadius: 3, topTrailingRadius: 3, style: .continuous).fill(ink).frame(width: 6, height: 17)
                case .right: UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, style: .continuous).fill(ink).frame(width: 6, height: 17)
                case .top: UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3, style: .continuous).fill(ink).frame(width: 21, height: 6)
                }
            }
    }
}
