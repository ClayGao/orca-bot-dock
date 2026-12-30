import SwiftUI

struct AskCard: View {
    let dock: Dock
    let store: Store
    let bot: Bot
    let ask: Ask
    @State private var backgroundHeight = 0.0
    @State private var answerHeight = 0.0

    private var words: Words { store.words }
    private var folded: Bool { store.folded.contains(bot.id) }
    private var inquiry: Inquiry? { ask.key.flatMap { store.inquiries[$0] } }
    private var reply: Reply? { ask.key.flatMap { store.replies[$0] } }
    private var room: Double { max(180, dock.stage.layout.tallest - 60 - 64 - 28 - 30 - 34) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            head
            if !folded { content }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.raised))
    }

    private var head: some View {
        let asks = store.asks(for: bot)
        let at = store.place(for: bot)
        return HStack(spacing: 6) {
            Circle().fill(tone).frame(width: 7, height: 7)
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(tone).fixedSize()
            if let number = ask.number {
                Text(verbatim: "#\(number) \(ask.title)").font(.system(size: 11.5)).foregroundStyle(Look.faint).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 4)
            if asks.count > 1 {
                icon("chevron.left", words.previousQuestion, on: at > 0) { store.turn(-1, for: bot.id) }
                Text(verbatim: "\(at + 1)/\(asks.count)").font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(Look.soft).fixedSize()
                icon("chevron.right", words.nextQuestion, on: at < asks.count - 1) { store.turn(1, for: bot.id) }
            }
            icon(folded ? "chevron.up" : "chevron.down", folded ? words.unfold : words.fold, on: true) { store.fold(bot.id) }
        }
        .frame(height: 20)
    }

    private func icon(_ name: String, _ label: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: name).font(.system(size: 9.5, weight: .bold)).foregroundStyle(on ? Look.soft : Look.faint.opacity(0.5)).frame(width: 22, height: 22)
        }
        .buttonStyle(QuietButton(padding: EdgeInsets(), radius: 11, filled: false))
        .disabled(!on)
        .accessibilityLabel(label)
        .help(label)
    }

    private var tone: Color {
        switch reply?.state {
        case .holding, .sending: Look.sending
        case .sent: Look.soft
        default: Look.waiting
        }
    }

    private var title: String {
        switch reply?.state {
        case .holding(let left): words.holding(left)
        case .sending: words.sending
        case .sent: words.answered
        case .unsure: words.unsure
        case .late: words.notSent
        default: words.needsYou
        }
    }

    @ViewBuilder
    private var content: some View {
        if ask.kind != .item {
            stop(ask.text, ask.kind == .approval ? words.approvalHere : words.midTurn)
        } else if let reply, !isFailed(reply) {
            result(reply)
        } else if let question = inquiry?.question {
            if let obstacle = store.obstacle(question) {
                blocked(question, obstacle)
            } else {
                open(question)
            }
        } else {
            preview
        }
    }

    private func isFailed(_ reply: Reply) -> Bool { if case .failed = reply.state { true } else { false } }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Markdown.inline(ask.text)).font(Look.bodyFont).lineSpacing(4).foregroundStyle(Look.text).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            if bot.away {
                Text(words.away(bot.host?.name ?? "")).font(.system(size: 12)).foregroundStyle(Look.soft)
            } else if inquiry?.failed == true {
                Text(words.questionUnread).font(.system(size: 12)).foregroundStyle(Look.soft)
                HStack(spacing: 8) {
                    small(words.retryNow) { store.look(at: bot.id, again: true) }
                    orca
                }
            } else {
                Text(words.readingQuestion).font(.system(size: 12)).foregroundStyle(Look.faint)
            }
        }
    }

    private func stop(_ text: String, _ why: String) -> some View {
        parts(background: "") {
            Text(Markdown.inline(text)).font(Look.bodyFont).lineSpacing(4).foregroundStyle(Look.text).fixedSize(horizontal: false, vertical: true)
            Text(why).font(.system(size: 12)).lineSpacing(3).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            orca
        }
    }

    private func blocked(_ question: Question, _ obstacle: Obstacle) -> some View {
        parts(background: question.background) {
            ForEach(Array(question.decisions.enumerated()), id: \.offset) { _, decision in
                VStack(alignment: .leading, spacing: 4) {
                    Text(decision.prompt).font(.system(size: 13, weight: .semibold))
                    ForEach(Array(decision.options.enumerated()), id: \.offset) { at, option in
                        Text(verbatim: "\(at + 1). \(option.label)").font(Look.bodyFont).foregroundStyle(Look.soft)
                    }
                }
                .foregroundStyle(Look.text)
                .fixedSize(horizontal: false, vertical: true)
            }
            Text(words.why(obstacle)).font(.system(size: 12)).lineSpacing(3).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if obstacle == .prose, let chat = question.chat, chat != bot.chat, bot.chats.contains(where: { $0.id == chat }) {
                    small(words.goToChat) { store.choose(chat: chat, for: bot.id) }
                }
                orca
            }
        }
    }

    private func open(_ question: Question) -> some View {
        let step = store.step(for: question)
        let decision = question.decisions[step]
        let picks = store.picks(for: question)
        return parts(background: question.background, foot: store.isLone(question) ? 0 : 40) {
            if inquiry?.fresh == true { note(words.questionChanged) }
            if let reply, case .failed(let code) = reply.state { note(words.answerFailed(code)) }
            if bot.away { note(words.away(bot.host?.name ?? "")) }
            Text(decision.prompt).font(.system(size: 13.5, weight: .semibold)).lineSpacing(4).foregroundStyle(Look.text).fixedSize(horizontal: false, vertical: true)
            if decision.multi { Text(words.pickSeveral).font(.system(size: 11.5)).foregroundStyle(Look.faint) }
            VStack(spacing: 5) {
                ForEach(Array(decision.options.enumerated()), id: \.offset) { at, option in
                    Button { store.choose(at, at: step, in: question) } label: {
                        OptionRow(words: words, number: at + 1, option: option, star: decision.recommended == at, chosen: picks[step].options.contains(at), multi: decision.multi)
                    }
                    .buttonStyle(QuietButton(padding: EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10), radius: 12))
                }
                OtherRow(dock: dock, store: store, question: question, step: step, pick: picks[step], decision: decision)
            }
            .disabled(!store.canAnswer(question))
        } below: {
            if !store.isLone(question) { steps(question, step, picks) }
        }
    }

    private func steps(_ question: Question, _ step: Int, _ picks: [Pick]) -> some View {
        let count = question.decisions.count
        let ready = store.isReady(question)
        return HStack(spacing: 8) {
            if count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<count, id: \.self) { at in
                        let done = AnswerText.fits(question.decisions[at], picks[at])
                        Button { store.go(to: at, in: question) } label: {
                            Text(verbatim: "\(at + 1)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(at == step ? Color.black.opacity(0.85) : done ? Look.text : Look.faint)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(at == step ? Color.white.opacity(0.88) : Color.white.opacity(done ? 0.20 : 0.06)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(words.decision(at + 1, of: count))
                    }
                }
            }
            Spacer(minLength: 4)
            if step < count - 1 {
                Button(words.nextDecision) { store.go(to: step + 1, in: question) }.buttonStyle(QuietButton()).foregroundStyle(Look.text)
            }
            if step == count - 1 || ready {
                Button(count > 1 ? words.sendAll(count) : words.send) { store.submit(question) }
                    .buttonStyle(FilledButton(on: ready))
                    .disabled(!ready)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .frame(height: 28)
    }

    private func result(_ reply: Reply) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(words.explain(reply.state)).font(.system(size: 12)).lineSpacing(3).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                switch reply.state {
                case .holding: Button(words.cancel) { store.cancelAnswer(reply.question.key) }.buttonStyle(QuietButton()).font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.text)
                case .unsure(canRetry: true): small(words.tryAgain) { store.retryAnswer(reply.question.key) }
                case .late: small(words.gotIt) { store.dismissAnswer(reply.question.key) }
                case .sent: if store.hasOther(bot) { small(words.nextQuestion) { store.skip(bot.id) } }
                default: EmptyView()
                }
            }
            if reply.state != .late {
                parts(background: "") {
                    ForEach(Array(reply.said.enumerated()), id: \.offset) { at, said in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(reply.question.decisions[at].prompt).font(.system(size: 11.5)).foregroundStyle(Look.faint).lineLimit(2)
                            Text(said).font(.system(size: 13, weight: .medium)).lineSpacing(4).foregroundStyle(Look.text)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if case .unsure = reply.state { orca }
                }
            }
        }
    }

    private func parts(background: String, foot: Double = 0, @ViewBuilder _ answer: () -> some View, @ViewBuilder below: () -> some View = { EmptyView() }) -> some View {
        let room = room - foot
        let answers = min(answerHeight, background.isEmpty ? room : room - 10 - min(backgroundHeight, 84))
        let above = min(backgroundHeight, room - answers - 10)
        let inner = answer()
        return VStack(alignment: .leading, spacing: 10) {
            if !background.isEmpty {
                Window(height: above, natural: $backgroundHeight) { Prose(source: background).equatable() }
            }
            Window(height: answers, natural: $answerHeight) { VStack(alignment: .leading, spacing: 9) { inner } }
            below()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).lineSpacing(3).foregroundStyle(Look.waiting).fixedSize(horizontal: false, vertical: true)
    }

    private func small(_ title: String, _ act: @escaping () -> Void) -> some View {
        Button(title, action: act).buttonStyle(QuietButton()).font(.system(size: 12, weight: .medium)).foregroundStyle(Look.text)
    }

    private var orca: some View { small(words.openInOrca) { store.openInOrca(bot.id) }.disabled(bot.away) }
}

struct Window<Content: View>: View {
    let height: Double
    @Binding var natural: Double
    @ViewBuilder let content: () -> Content

    var body: some View {
        let cut = natural > height + 0.5
        ScrollView(.vertical) {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .measured { natural = $0 }
                .padding(.bottom, cut ? 16 : 0)
        }
        .scrollDisabled(!cut)
        .scrollIndicators(cut ? .visible : .never)
        .frame(height: max(0, height))
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, cut ? .clear : .black], startPoint: .top, endPoint: .bottom).frame(height: 16)
            }
        }
    }
}

struct OptionRow: View {
    let words: Words
    let number: Int
    let option: Choice
    let star: Bool
    let chosen: Bool
    let multi: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Group {
                if chosen {
                    Image(systemName: multi ? "checkmark.square.fill" : "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Look.sending)
                } else if multi {
                    Image(systemName: "square").font(.system(size: 13)).foregroundStyle(Look.faint)
                } else {
                    Text(verbatim: "\(number)").font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Look.faint)
                }
            }
            .frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(option.label).font(.system(size: 13, weight: .medium)).lineSpacing(3).foregroundStyle(Look.text)
                if !option.detail.isEmpty { Text(option.detail).font(.system(size: 11.5)).lineSpacing(3).foregroundStyle(Look.soft) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if star { Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Look.waiting).accessibilityLabel(words.recommended).help(words.recommended) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct OtherRow: View {
    let dock: Dock
    let store: Store
    let question: Question
    let step: Int
    let pick: Pick
    let decision: Decision
    @State private var height = 20.0

    private var words: Words { store.words }

    var body: some View {
        if pick.typing || decision.options.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .bottom, spacing: 8) {
                    Composer(text: Binding(get: { pick.other }, set: { store.write($0, at: step, in: question) }), height: $height, label: words.yourAnswer, onSend: enter, onEscape: { dock.close() }, onFocus: { dock.compose($0) })
                        .frame(height: height)
                        .overlay(alignment: .topLeading) {
                            if pick.other.isEmpty { Text(words.yourAnswer).font(Look.bodyFont).foregroundStyle(Look.faint).padding(.top, 2).allowsHitTesting(false) }
                        }
                        .padding(.vertical, 4)
                    if store.isLone(question) {
                        let ready = store.isReady(question)
                        Button { store.submit(question) } label: {
                            Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(ready ? Color.white : Look.faint).frame(width: 26, height: 26)
                                .background(Circle().fill(ready ? Look.send : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                        .disabled(!ready)
                        .accessibilityLabel(words.send)
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 5)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.22)))
                if let problem = store.problem(with: pick.other) { Text(problem).font(.system(size: 11)).foregroundStyle(Look.soft).padding(.leading, 4) }
            }
        } else {
            Button { store.typeOther(true, at: step, in: question) } label: {
                HStack(spacing: 9) {
                    Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.faint).frame(width: 16)
                    Text(words.other).font(.system(size: 13, weight: .medium)).foregroundStyle(Look.soft)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(QuietButton(padding: EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10), radius: 12))
        }
    }

    private func enter() {
        if store.isReady(question) { store.submit(question) } else if AnswerText.fits(decision, pick) { store.go(to: step + 1, in: question) }
    }
}

struct FilledButton: ButtonStyle {
    let on: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(on ? Color.white : Look.faint)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Look.send.opacity(configuration.isPressed ? 0.75 : 1) : Color.white.opacity(0.08)))
    }
}
