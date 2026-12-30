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
    var queued: String { pick("Sent. It is read after the current reply.", "已送出，等它回完這一段就會看到。") }
    var notSent: String { pick("Not sent", "沒有送出") }
    var unsure: String { pick("Not sure it arrived", "不確定有沒有送到") }
    var tryAgain: String { pick("Try again", "再試一次") }
    var remove: String { pick("Remove", "移除") }
    var answerFirst: String { pick("Not sent. Answer the open question in Orca first.", "沒有送出。先到 Orca 回答它的問題。") }
    var refused: String { pick("Text that starts with / or has hidden characters can't be sent.", "開頭是 / 或有看不見字元的文字不能送。") }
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

    func answer(on host: String) -> String { pick("Answer it in Orca, in this bot's chat on \(host).", "到 Orca 裡這個 bot 的聊天回答，它在\(spaced(host))。") }
    func away(_ host: String) -> String { pick("Can't reach \(host)", "連不到\(spaced(host))") }
    func awayStale(_ host: String) -> String { pick("Can't reach \(host). This is the last version.", "連不到\(spaced(host))，這是上次讀到的內容。") }

    func message(_ name: String) -> String { pick("Message \(name)", "傳訊息給 \(name)") }
    func more(_ count: Int) -> String { pick(count == 1 ? "1 more question" : "\(count) more questions", "還有 \(count) 題") }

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
