import Foundation

struct Words: Equatable {
    var chinese: Bool

    static func system(_ languages: [String] = Locale.preferredLanguages) -> Words {
        Words(chinese: languages.first?.hasPrefix("zh") == true)
    }

    private func pick(_ english: String, _ chinese: String) -> String { self.chinese ? chinese : english }

    var badge: String { pick("Reply", "等你") }
    var needsYou: String { pick("Waiting for you", "等你回答") }
    var openInOrca: String { pick("Open in Orca", "在 Orca 打開") }
    var working: String { pick("Working", "正在跑") }
    var quiet: String { pick("Idle", "沒事") }
    var replying: String { pick("Replying…", "正在回覆…") }
    var home: String { pick("Home chat", "主聊天") }
    var untitled: String { pick("Untitled chat", "沒有標題的聊天") }
    var mail: String { pick("Message from another agent", "另一個 agent 的訊息") }
    var emptyTitle: String { pick("No messages yet", "還沒有對話") }
    var emptyBody: String { pick("Write below to start.", "在下面打字就可以開始。") }
    var loading: String { pick("Reading the chat…", "正在讀取對話…") }
    var finding: String { pick("Looking for your bots…", "正在找你的 bot…") }
    var closedTitle: String { pick("Orca is not running", "Orca 沒有開") }
    var closedBody: String { pick("Your bots come back when you open it.", "打開 Orca，bot 就會回來。") }
    var openOrca: String { pick("Open Orca", "打開 Orca") }
    var failedTitle: String { pick("Could not read this chat", "讀不到這段對話") }
    var failedBody: String { pick("Trying again on its own.", "會自動再試。") }
    var retryNow: String { pick("Try now", "現在再試") }
    var stale: String { pick("Could not refresh. This is the last version.", "沒辦法更新，這是上次讀到的內容。") }
    var noBotsTitle: String { pick("No bots yet", "還沒有 bot") }
    var noBotsBody: String { pick("Create one in Orca and it shows up here.", "在 Orca 建一個，就會出現在這裡。") }
    var sending: String { pick("Sending…", "傳送中…") }
    var sent: String { pick("Sent", "已送出") }
    var queued: String { pick("Queued. It is read after the current reply.", "排隊中，等它回完這一段就會看到。") }
    var notSent: String { pick("Not sent", "沒有送出") }
    var unsure: String { pick("Not sure it arrived", "不確定有沒有送到") }
    var tryAgain: String { pick("Try again", "再試一次") }
    var remove: String { pick("Remove", "移除") }
    var answerFirst: String { pick("Not sent. Answer the open question in Orca first.", "沒有送出。先到 Orca 回答它的問題。") }
    var refused: String { pick("Text with hidden characters can't be sent.", "有看不見字元的文字不能送。") }
    var slashAnswer: String { pick("An answer can't start with /.", "回答的開頭不能是 /。") }
    var onlyCompact: String { pick("Only /compact works here. Use other / commands in Orca.", "這裡只能用 /compact，其他 / 指令請到 Orca 用。") }
    var compactInOrca: String { pick("Use /compact in Orca for this bot.", "這個 bot 的 /compact 請到 Orca 用。") }
    var clearInOrca: String { pick("Clear the chat in Orca. It can't be done from here.", "清空對話要到 Orca 做，這裡沒辦法。") }
    var willQueue: String { pick("It is busy. This waits in line.", "它還在忙，這則會先排隊。") }
    var steer: String { pick("Say it now", "現在就插話") }
    var steered: String { pick("Sent into the current work.", "已插話，它做到一半就會看到。") }
    var dropHere: String { pick("Drop to attach", "放開就會附上") }
    var pastedPicture: String { pick("Pasted picture", "貼上的圖片") }
    var savingPicture: String { pick("Saving the picture…", "正在存圖片…") }
    var notSaved: String { pick("Could not save this picture.", "這張圖片存不起來。") }
    var oddFile: String { pick("The path of one file can't be sent.", "有一個檔案的路徑不能送。") }
    func tooManyFiles(_ most: Int) -> String { pick("At most \(most) files at a time.", "一次最多 \(most) 個檔案。") }
    func farFiles(_ host: String) -> String { pick("This bot is on \(host) and can't read files on this Mac.", "這個 bot 在\(spaced(host))\(host.last?.isASCII == true ? " " : "")上，讀不到這台 Mac 的檔案。") }
    var tooLong: String { pick("This message is too long.", "這段文字太長了。") }
    var close: String { pick("Close", "收起") }
    var send: String { pick("Send", "送出") }
    var options: String { pick("Options", "選項") }
    var position: String { pick("Position", "位置") }
    var display: String { pick("Display", "螢幕") }
    var mainDisplay: String { pick("Main display", "主螢幕") }
    var hide: String { pick("Hide Bot Dock", "隱藏 Bot Dock") }
    var hideHint: String { pick("Show it again from Orca's status bar.", "要再叫出來，按 Orca 狀態列的 Bot Dock。") }
    var chats: String { pick("Chats", "聊天") }

    func place(_ placement: Placement) -> String {
        switch placement {
        case .left: pick("Left", "左邊")
        case .right: pick("Right", "右邊")
        case .top: pick("Top", "頂端")
        }
    }

    private func spaced(_ name: String) -> String { (name.first?.isASCII == true ? " " : "") + name }

    var copy: String { pick("Copy", "複製") }
    var copied: String { pick("Copied", "已複製") }
    var visual: String { pick("Chart or page", "圖表") }
    var visualHint: String { pick("Shown in Orca", "在 Orca 裡看") }
    var picture: String { pick("Picture", "圖片") }
    var inOrcaOnly: String { pick("in Orca", "在 Orca 裡看") }
    var earlier: String { pick("Show earlier messages", "看更早的") }
    var earlierInOrca: String { pick("Anything earlier is in Orca.", "更早的在 Orca。") }
    var larger: String { pick("Larger", "放大") }
    var smaller: String { pick("Back to normal size", "縮回原本大小") }
    var readingItem: String { pick("Reading it…", "正在讀取…") }
    var itemUnread: String { pick("Could not read this one.", "讀不到這一項。") }
    var doneMeans: String { pick("Done when", "做到這樣算完成") }
    var noDescription: String { pick("No description.", "沒有說明。") }

    func using(_ use: ToolUse) -> String { pick("Using \(use.name)", "正在用 \(use.name)") + (use.count > 1 ? pick(", \(use.count) times", "，第 \(use.count) 次") : "") }
    func used(_ uses: [ToolUse]) -> String {
        let named = uses.sorted { $0.count > $1.count }.prefix(4).map { $0.count > 1 ? "\($0.name) ×\($0.count)" : $0.name }
        return pick("Used ", "用了 ") + named.joined(separator: pick(", ", "、")) + (uses.count > 4 ? "…" : "")
    }

    func status(_ status: String) -> String {
        switch status {
        case "planned": pick("Planned", "排著")
        case "in_progress": pick("In progress", "進行中")
        case "waiting": pick("Waiting", "等別的事")
        case "needs_you": needsYou
        case "done": pick("Done", "完成")
        case "canceled", "cancelled": pick("Dropped", "取消了")
        default: status
        }
    }

    var sendingBadge: String { pick("Sending", "送出中") }
    var sendingAnswer: String { pick("Sending your answer", "正在送出你的回答") }
    var answered: String { pick("Answered", "已回答") }
    var cancel: String { pick("Cancel", "取消") }
    var gotIt: String { pick("OK", "知道了") }
    var other: String { pick("Other…", "其他…") }
    var yourAnswer: String { pick("Write your answer", "寫下你的回答") }
    var recommended: String { pick("Recommended", "建議") }
    var pickSeveral: String { pick("Pick one or more", "可以選好幾個") }
    var fold: String { pick("Fold the question", "收合題目") }
    var unfold: String { pick("Show the question", "展開題目") }
    var previousQuestion: String { pick("Previous question", "上一題") }
    var nextQuestion: String { pick("Next question", "下一題") }
    var nextDecision: String { pick("Next", "下一個") }
    var readingQuestion: String { pick("Reading the question…", "正在讀取題目…") }
    var questionUnread: String { pick("Could not read the whole question.", "讀不到完整的題目。") }
    var questionChanged: String { pick("Not sent. The question changed, this is the new one.", "沒有送出。題目變了，這是新的內容。") }
    var goToChat: String { pick("Go to its chat", "切到那個聊天") }
    var midTurn: String { pick("It asked this in the middle of its work. Only Orca can answer that.", "這是它做到一半提的問題，只能在 Orca 裡回答。") }
    var approvalHere: String { pick("It asks for permission. That is only given in Orca.", "它在要權限。這只能在 Orca 裡決定。") }

    func holding(_ left: Int) -> String { pick("Sending in \(left) s", "\(left) 秒後送出") }
    func decision(_ at: Int, of count: Int) -> String { pick("Decision \(at) of \(count)", "第 \(at) 個，共 \(count) 個") }
    func sendAll(_ count: Int) -> String { pick("Send \(count) answers", "送出 \(count) 個回答") }

    func explain(_ state: ReplyState) -> String {
        switch state {
        case .holding: pick("Your answer. Nothing has been sent yet.", "你的回答，還沒送出。")
        case .sending: pick("Checking the question once more, then sending.", "再確認一次題目，然後送出。")
        case .sent(let queued): queued ? queuedAnswer : pick("Your answer is in its chat.", "你的回答已經送到它的聊天。")
        case .unsure(let canRetry): canRetry ? pick("Trying again won't send it twice.", "再試一次也不會送成兩份。") : pick("Look at its chat before you answer again.", "先看它的聊天有沒有收到，再決定要不要重答。")
        case .late: pick("This question was already answered. Your answer was not sent.", "這題已經有答案了，你的回答沒有送出。")
        case .failed(let code): answerFailed(code)
        }
    }

    private var queuedAnswer: String { pick("Sent. It is read after the current work.", "已送出，等它做完手上的事就會看到。") }

    func answerFailed(_ code: String) -> String {
        switch code {
        case "asking": pick("Not sent. Its chat waits for something else in Orca first.", "沒有送出。它的聊天在等別的回答，先到 Orca 處理。")
        case "closed": pick("Not sent. The chat that asked is closed.", "沒有送出。提問的聊天已經關了。")
        case "only_reads": pick("Not sent. This is a test run.", "沒有送出。現在是測試模式。")
        default: pick("Not sent. Pick again to try once more.", "沒有送出，再選一次就會重試。")
        }
    }

    func why(_ obstacle: Obstacle) -> String {
        switch obstacle {
        case .prose: pick("This one has no options. Answer it in its chat, in the field below.", "這題沒有選項。在它的聊天裡，用下面的輸入框回答。")
        case .unusual: pick("Its text can't be shown exactly here, so answer it in Orca.", "這題的文字在這裡沒辦法完全照原樣顯示，請到 Orca 回答。")
        case .noChat: pick("Orca does not say which chat asked.", "Orca 沒有說是哪個聊天問的。")
        case .moved: pick("This item moved to another chat, so answer it in Orca.", "這件事已經換到別的聊天，請到 Orca 回答。")
        case .closed: pick("The chat that asked is closed.", "提問的聊天已經關了。")
        }
    }

    func away(_ host: String) -> String { pick("Can't reach \(host)", "連不到\(spaced(host))") }
    func awayStale(_ host: String) -> String { pick("Can't reach \(host). This is the last version.", "連不到\(spaced(host))，這是上次讀到的內容。") }

    func message(_ name: String) -> String { pick("Message \(name)", "傳訊息給 \(name)") }

    func summary(waiting: Int, working: Int) -> String {
        if waiting > 0 { return pick(waiting == 1 ? "1 waiting" : "\(waiting) waiting", "\(waiting) 題等你") }
        if working > 0 { return pick("\(working) working", "\(working) 個在跑") }
        return ""
    }

    func state(_ state: BotState) -> String {
        switch state {
        case .waiting: needsYou
        case .working: working
        case .quiet: quiet
        }
    }

    func title(_ chat: ChatRecord) -> String {
        chat.home ? home : chat.title.isEmpty ? untitled : chat.title
    }
}
