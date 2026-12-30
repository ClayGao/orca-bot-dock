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
                    AskCard(dock: dock, store: store, bot: bot, ask: ask).padding(.horizontal, 14).padding(.top, 8)
                }
            }
            .measured { dock.measured(.ask, $0, for: bot.id) }
            ComposerRow(dock: dock, store: store, bot: bot).measured { dock.measured(.composer, $0, for: bot.id) }
        }
        .overlay(alignment: .top) { SheetHost(dock: dock, store: store, bot: bot).padding(.top, 58) }
        .environment(\.onThisMac, bot.host == nil)
        .environment(\.dockWords, words)
        .environment(\.openURL, OpenURLAction { url in
            if dock.follow(url, from: bot) { return .handled }
            return Markdown.isWeb(url) ? .systemAction : .discarded
        })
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
    var sizes = false

    var body: some View {
        HStack(spacing: 2) {
            if sizes { icon(dock.isLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", dock.isLarge ? dock.words.smaller : dock.words.larger) { dock.toggleSize() } }
            if options { icon("ellipsis", dock.words.options) { dock.show(.options) } }
            icon("xmark", dock.words.close) { dock.close() }
        }
    }

    private func icon(_ name: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: name).font(.system(size: name.hasPrefix("arrow") ? 10.5 : 12, weight: name == "xmark" ? .semibold : .regular)).foregroundStyle(Look.soft).frame(width: 28, height: 28)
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
            HeaderButtons(dock: dock, options: true, sizes: true).padding(.top, 1)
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
                let from = store.start(of: talk, in: bot.chat)
                if from > 0 {
                    earlier(Button(words.earlier) { store.showEarlier(in: bot.chat) }.buttonStyle(QuietButton()).foregroundStyle(Look.soft))
                } else if talk.cut {
                    earlier(Text(words.earlierInOrca).foregroundStyle(Look.faint))
                }
                ForEach(Array(talk.lines.enumerated().dropFirst(from)), id: \.offset) { at, line in
                    if at < talk.lines.count - 1 || talk.doing == nil {
                        LineView(line: line, words: words).equatable().padding(.top, at == from ? 0 : space(talk.lines[at - 1], line))
                    }
                }
                if let use = talk.doing {
                    HStack(spacing: 6) {
                        Image(systemName: "wrench.and.screwdriver").font(.system(size: 10))
                        Text(words.using(use)).lineLimit(1).truncationMode(.middle)
                    }
                    .font(.system(size: 12)).foregroundStyle(Look.soft).padding(.top, 14)
                } else if talk.working, !talk.speaking {
                    Text(words.replying).font(.system(size: 12)).foregroundStyle(Look.faint).padding(.top, 16)
                }
                if talk.speaking {
                    Text(words.replying).font(.system(size: 11)).foregroundStyle(Look.faint).padding(.top, 8)
                }
                ForEach(letters) { LetterView(store: store, letter: $0).padding(.top, 16) }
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

    private func earlier(_ what: some View) -> some View {
        what.font(.system(size: 11.5)).frame(maxWidth: .infinity).padding(.bottom, 16)
    }

    private func space(_ above: Line, _ below: Line) -> Double {
        switch (above, below) {
        case (.bot, .bot): 12
        case (.tools, .bot), (.bot, .tools): 9
        case (.tools, _), (_, .tools): 12
        case (.mail, .mail), (.mine, .mine): 6
        default: 18
        }
    }
}

struct LineView: View, Equatable {
    let line: Line
    let words: Words

    var body: some View {
        switch line {
        case .mine(let text): Bubble(text: text, words: words)
        case .bot(let text): Prose(source: text).equatable().padding(.trailing, 12)
        case .mail(let subject):
            HStack(spacing: 6) {
                Image(systemName: "envelope").font(.system(size: 10))
                Text(subject).lineLimit(1).truncationMode(.tail)
            }
            .font(.system(size: 11.5)).foregroundStyle(Look.faint)
        case .tools(let uses):
            HStack(spacing: 6) {
                Image(systemName: "wrench.and.screwdriver").font(.system(size: 9.5))
                Text(words.used(uses)).lineLimit(1).truncationMode(.tail)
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
    let words: Words

    var body: some View {
        let parts = Attach.split(text)
        HStack(spacing: 0) {
            Spacer(minLength: 56)
            VStack(alignment: .trailing, spacing: 5) {
                if !parts.text.isEmpty {
                    Text(parts.text)
                        .font(Look.bodyFont)
                        .lineSpacing(Look.lineSpacing)
                        .foregroundStyle(Look.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Look.bubble))
                }
                ForEach(Array(parts.paths.enumerated()), id: \.offset) { _, path in
                    HStack(spacing: 6) {
                        Image(systemName: Attach.isPasted(path) ? "photo" : "doc").font(.system(size: 10.5))
                        Text(Attach.isPasted(path) ? words.pastedPicture : Attach.name(path)).lineLimit(1).truncationMode(.middle)
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Look.soft)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Look.raised))
                    .help(path)
                }
            }
        }
    }
}

struct LetterView: View {
    let store: Store
    let letter: Outgoing

    private var words: Words { store.words }

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            Bubble(text: letter.text, words: words).opacity(letter.delivery == .sending ? 0.6 : 1)
            HStack(spacing: 8) {
                if letter.delivery == .sent(queued: true), !letter.now { Image(systemName: "clock").font(.system(size: 10)).foregroundStyle(Look.faint) }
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
        case .sent where letter.now: words.steered
        case .sent(let queued): queued ? words.queued : words.sent
        case .failed(let code): code == "asking" ? words.answerFirst : code == "refused" && Commands.isCompact(letter.text) ? words.compactInOrca : words.notSent
        case .unsure: words.unsure
        }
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

    private var ready: Bool { store.canSend(from: bot.id) }
    private var words: Words { store.words }
    private var files: [Enclosure] { store.files[bot.id] ?? [] }
    private var steers: Bool { store.isBusy(bot.id) && store.canSend(from: bot.id, now: true) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = dock.offered && bot.host != nil ? words.farFiles(bot.host!.name) : store.problem(for: bot.id) ?? store.snags[bot.id] {
                Text(problem).font(.system(size: 11)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            } else if steers {
                HStack(spacing: 6) {
                    Text(words.willQueue).foregroundStyle(Look.faint)
                    Spacer(minLength: 0)
                    Button(action: steer) {
                        HStack(spacing: 5) {
                            Text(words.steer)
                            Text("⌘↩").foregroundStyle(Look.faint)
                        }
                    }
                    .buttonStyle(QuietButton(padding: EdgeInsets(top: 3, leading: 9, bottom: 3, trailing: 9), radius: 9))
                    .foregroundStyle(Look.text)
                }
                .font(.system(size: 11))
                .padding(.leading, 6)
            }
            VStack(alignment: .leading, spacing: 4) {
                if !files.isEmpty || store.saving[bot.id, default: 0] > 0 { enclosures }
                HStack(alignment: .bottom, spacing: 8) {
                    Composer(text: draft, height: $height, label: words.message(bot.name), onSend: send, onEscape: { dock.close() }, onFocus: { dock.compose($0) }, onSteer: steer, onPaste: paste)
                        .frame(height: height)
                        .overlay(alignment: .topLeading) {
                            if draft.wrappedValue.isEmpty {
                                Text(words.message(bot.name)).font(Look.bodyFont).foregroundStyle(Look.faint).lineLimit(1).truncationMode(.tail).padding(.top, 2).allowsHitTesting(false)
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
                    .accessibilityLabel(words.send)
                }
            }
            .padding(.leading, 15)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.raised))
            .overlay {
                if dock.offered, bot.host == nil {
                    RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.raised)
                        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Look.send, lineWidth: 1.5).padding(1) }
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black))
                        .overlay { Label(words.dropHere, systemImage: "paperclip").font(.system(size: 12, weight: .medium)).foregroundStyle(Look.text) }
                        .allowsHitTesting(false)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    private var enclosures: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(files) { file in
                    HStack(spacing: 6) {
                        if let image = file.image {
                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        } else {
                            Image(systemName: file.folder ? "folder" : "doc").font(.system(size: 11)).foregroundStyle(Look.soft)
                        }
                        Text(file.pasted ? words.pastedPicture : Attach.name(file.path)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 150)
                        Button { store.detach(file, from: bot.id) } label: {
                            Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Look.soft).frame(width: 18, height: 18).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(words.remove)
                    }
                    .fixedSize()
                    .padding(.leading, 7)
                    .padding(.trailing, 3)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.09)))
                    .help(file.pasted ? words.pastedPicture : file.path)
                }
                if store.saving[bot.id, default: 0] > 0 { Text(words.savingPicture).foregroundStyle(Look.faint) }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Look.text)
        }
        .scrollIndicators(.never)
        .frame(height: 28)
        .padding(.leading, -7)
        .padding(.top, 3)
    }

    private func send() { store.send(from: bot.id) }

    private func steer() { store.send(from: bot.id, now: steers) }

    private func paste(_ load: Pasted) -> Bool {
        switch load {
        case .files(let urls): store.attach(urls, to: bot.id)
        case .image(let data): store.paste(data, to: bot.id)
        case .other: return false
        }
        return true
    }
}
