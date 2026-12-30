import SwiftUI

struct DialogView: View {
    let dock: Dock
    let store: Store
    let id: String?

    private var words: Words { store.words }

    var body: some View {
        if store.phase == .closed {
            Notice(title: words.closedTitle, text: words.closedBody, action: words.openOrca, close: dock) { dock.onOpenOrca() }
        } else if let id, let bot = store.bot(id) {
            chat(bot)
        } else if store.phase == .failed {
            Notice(title: words.failedTitle, text: words.failedBody, action: words.retryNow, close: dock) { store.refreshAll() }
        } else if store.phase == .loading {
            Notice(title: words.finding, text: "", action: nil, close: dock) {}
        } else {
            Notice(title: words.noBotsTitle, text: words.noBotsBody, action: words.openOrca, close: dock) { dock.onOpenOrca() }
        }
    }

    private func chat(_ bot: Bot) -> some View {
        VStack(spacing: 0) {
            DialogHeader(dock: dock, store: store, bot: bot).measured { dock.measured(.header, $0, for: bot.id) }
            Transcript(store: store, bot: bot) { dock.measured(.talk, $0, for: bot.id, chat: bot.chat) }
            VStack(spacing: 0) {
                if let ask = store.ask(for: bot) {
                    AskCard(words: words, ask: ask, host: bot.host?.name) { store.openInOrca(bot.id) }.padding(.horizontal, 14).padding(.top, 8)
                }
            }
            .measured { dock.measured(.ask, $0, for: bot.id) }
            ComposerRow(dock: dock, store: store, bot: bot).measured { dock.measured(.composer, $0, for: bot.id) }
        }
        .overlay(alignment: .top) { SheetHost(dock: dock, store: store, bot: bot).padding(.top, 58) }
    }
}

extension View {
    func measured(_ found: @escaping (Double) -> Void) -> some View {
        onGeometryChange(for: Double.self) { $0.size.height } action: { found($0) }
    }
}

struct Notice: View {
    let title: String
    let text: String
    let action: String?
    let close: Dock
    let act: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.text)
            if !text.isEmpty { Text(text).font(Look.bodyFont).lineSpacing(4).foregroundStyle(Look.soft).multilineTextAlignment(.center) }
            if let action { Button(action, action: act).buttonStyle(QuietButton()).font(.system(size: 13, weight: .medium)).foregroundStyle(Look.text).padding(.top, 9) }
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { HeaderButtons(dock: close, options: true).padding(12) }
        .overlay(alignment: .top) { SheetHost(dock: close, store: close.store, bot: nil).padding(.top, 50) }
    }
}

struct HeaderButtons: View {
    let dock: Dock
    var options: Bool

    var body: some View {
        HStack(spacing: 2) {
            if options { icon("ellipsis", dock.words.options) { dock.show(.options) } }
            icon("xmark", dock.words.close) { dock.close() }
        }
    }

    private func icon(_ name: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: name).font(.system(size: 12, weight: name == "xmark" ? .semibold : .regular)).foregroundStyle(Look.soft).frame(width: 28, height: 28)
        }
        .buttonStyle(QuietButton(padding: EdgeInsets(), radius: 14, filled: false))
        .accessibilityLabel(label)
        .help(label)
    }
}

struct DialogHeader: View {
    let dock: Dock
    let store: Store
    let bot: Bot

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(bot.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.text).layoutPriority(1)
                    if let host = bot.host { Text(host.name).font(.system(size: 12)).foregroundStyle(Look.faint) }
                }
                .lineLimit(1)
                .truncationMode(.tail)
                Button { dock.show(.chats) } label: {
                    HStack(spacing: 4) {
                        Text(bot.record.map(store.words.title) ?? store.words.home).lineLimit(1).truncationMode(.tail)
                        Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).rotationEffect(.degrees(dock.sheet == .chats ? 180 : 0))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Look.soft)
                }
                .buttonStyle(QuietButton(padding: EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6), radius: 7, filled: false))
                .padding(.leading, -6)
                .disabled(bot.chats.count < 2)
                .accessibilityLabel(store.words.chats)
            }
            Spacer(minLength: 8)
            HeaderButtons(dock: dock, options: true).padding(.top, 1)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }
}

struct Transcript: View {
    let store: Store
    let bot: Bot
    let found: (Double) -> Void

    private var words: Words { store.words }
    private var away: String? { bot.away ? bot.host?.name : nil }

    var body: some View {
        let reading = bot.chat.flatMap { store.readings[$0] }
        let letters = store.letters.filter { $0.chat == bot.chat }
        Group {
            if let talk = reading?.talk {
                if talk.lines.isEmpty, letters.isEmpty, !talk.working {
                    blank(words.emptyTitle, words.emptyBody)
                } else {
                    scroll(talk, letters, stale: away.map(words.awayStale) ?? (reading?.failure != nil ? words.stale : nil))
                }
            } else if let away {
                blank(words.away(away), words.failedBody, retry: true)
            } else if reading?.failure != nil {
                blank(words.failedTitle, words.failedBody, retry: true)
            } else {
                blank(words.loading, "", known: false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func blank(_ title: String, _ text: String, retry: Bool = false, known: Bool = true) -> some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Look.soft)
            if !text.isEmpty { Text(text).font(.system(size: 12)).foregroundStyle(Look.faint) }
            if retry { Button(words.retryNow) { store.retry(bot.id) }.buttonStyle(QuietButton()).font(.system(size: 12, weight: .medium)).foregroundStyle(Look.text).padding(.top, 8) }
        }
        .padding(.vertical, 28)
        .measured { if known { found($0) } }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scroll(_ talk: Talk, _ letters: [Outgoing], stale: String?) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(talk.lines.enumerated()), id: \.offset) { at, line in
                    LineView(line: line).equatable().padding(.top, at == 0 ? 0 : space(talk.lines[at - 1], line))
                }
                if talk.working, !talk.speaking {
                    Text(words.replying).font(.system(size: 12)).foregroundStyle(Look.faint).padding(.top, 16)
                }
                ForEach(letters) { LetterView(store: store, letter: $0).padding(.top, 16) }
                if talk.speaking {
                    Text(words.replying).font(.system(size: 11)).foregroundStyle(Look.faint).padding(.top, 8)
                }
                if let stale { Text(stale).font(.system(size: 11)).foregroundStyle(Look.faint).padding(.top, 14) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .measured(found)
        }
        .scrollIndicators(.never)
        .defaultScrollAnchor(.bottom)
        .id(bot.chat)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 12)
            }
        }
    }

    private func space(_ above: Line, _ below: Line) -> Double {
        switch (above, below) {
        case (.bot, .bot): 12
        case (.mail, .mail), (.mine, .mine): 6
        default: 18
        }
    }
}

struct LineView: View, Equatable {
    let line: Line

    var body: some View {
        switch line {
        case .mine(let text): Bubble(text: text)
        case .bot(let text): Prose(source: text).equatable().padding(.trailing, 12)
        case .mail(let subject):
            HStack(spacing: 6) {
                Image(systemName: "envelope").font(.system(size: 10))
                Text(subject).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11.5)).foregroundStyle(Look.faint)
        case .problem(let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.circle").font(.system(size: 11))
                Text(text).lineSpacing(3).lineLimit(4)
            }
            .font(.system(size: 12)).foregroundStyle(Look.soft)
        }
    }
}

struct Bubble: View {
    let text: String

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 56)
            Text(text)
                .font(Look.bodyFont)
                .lineSpacing(Look.lineSpacing)
                .foregroundStyle(Look.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Look.bubble))
        }
    }
}

struct LetterView: View {
    let store: Store
    let letter: Outgoing

    private var words: Words { store.words }

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Bubble(text: letter.text).opacity(letter.delivery == .sending ? 0.6 : 1)
            HStack(spacing: 8) {
                Text(note).foregroundStyle(Look.faint)
                if canRetry { act(words.tryAgain) { store.outbox.retry(letter.id) } }
                if canDrop { act(words.remove) { store.outbox.drop(letter.id) } }
            }
            .font(.system(size: 11))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func act(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(title, action: run).buttonStyle(QuietButton(padding: EdgeInsets(top: 2, leading: 7, bottom: 2, trailing: 7), radius: 7)).foregroundStyle(Look.text)
    }

    private var canRetry: Bool {
        switch letter.delivery {
        case .failed, .unsure(canRetry: true): true
        default: false
        }
    }

    private var canDrop: Bool {
        switch letter.delivery {
        case .failed, .unsure: true
        default: false
        }
    }

    private var note: String {
        switch letter.delivery {
        case .sending: words.sending
        case .sent(let queued): queued ? words.queued : words.sent
        case .failed(let code): code == "asking" ? words.answerFirst : words.notSent
        case .unsure: words.unsure
        }
    }
}

struct AskCard: View {
    let words: Words
    let ask: Ask
    let host: String?
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                StateDot(state: .waiting, size: 7)
                Text(words.needsYou).font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.waiting)
                if ask.more > 0 { Text(words.more(ask.more)).font(.system(size: 11)).foregroundStyle(Look.faint) }
            }
            Text(Markdown.inline(ask.text)).font(Look.bodyFont).lineSpacing(4).foregroundStyle(Look.text).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            if let host {
                Text(words.answer(on: host)).font(.system(size: 12)).foregroundStyle(Look.soft)
            } else {
                Button(words.openInOrca, action: open).buttonStyle(QuietButton()).font(.system(size: 12, weight: .medium)).foregroundStyle(Look.text).padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.raised))
    }
}

struct ComposerRow: View {
    let dock: Dock
    let store: Store
    let bot: Bot
    @State private var height = 20.0

    private var draft: Binding<String> {
        Binding(get: { store.drafts[bot.id] ?? "" }, set: { store.drafts[bot.id] = $0 })
    }

    private var ready: Bool {
        bot.chat != nil && !bot.away && Commands.isSendable(Commands.tidy(draft.wrappedValue)) && !(bot.chat.map(isSending) ?? false)
    }

    private func isSending(_ chat: ChatRef) -> Bool { store.letters.contains { $0.chat == chat && $0.delivery == .sending } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = store.problem(with: draft.wrappedValue) {
                Text(problem).font(.system(size: 11)).foregroundStyle(Look.soft).padding(.horizontal, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Composer(text: draft, height: $height, label: store.words.message(bot.name), onSend: send, onEscape: { dock.close() }, onFocus: { dock.compose($0) })
                    .frame(height: height)
                    .overlay(alignment: .topLeading) {
                        if draft.wrappedValue.isEmpty {
                            Text(store.words.message(bot.name)).font(Look.bodyFont).foregroundStyle(Look.faint).lineLimit(1).truncationMode(.tail).padding(.top, 2).allowsHitTesting(false)
                        }
                    }
                    .padding(.vertical, 4)
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(ready ? Color.white : Look.faint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(ready ? Look.send : Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .disabled(!ready)
                .accessibilityLabel(store.words.send)
            }
            .padding(.leading, 15)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.raised))
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    private func send() {
        if ready { store.send(from: bot.id) }
    }
}
