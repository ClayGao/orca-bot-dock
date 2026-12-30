import AppKit

struct NoRunner: OrcaRunning {
    func run(_ command: OrcaCommand) async -> CallResult { .failure(CallFailure(code: "refused")) }
}

@MainActor
enum Fixtures {
    static let english = ["Juniper", "Pico", "Harbor", "Marlow", "Tundra", "Quill", "Ember", "Sable"]
    static let chinese = ["小幫手", "食譜本", "旅行筆記", "讀書會", "相簿整理", "寫信幫手", "記帳本", "找歌的"]

    nonisolated static func id(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }

    static func store(_ words: Words, bots count: Int, scene: String = "") -> Store {
        let store = Store(runner: NoRunner(), words: words)
        store.phase = .ready
        for n in 0..<count {
            var bot = Bot(id: id(n * 7 + 3), name: words.chinese ? chinese[n % 8] : english[n % 8], tint: n)
            bot.chats = [
                ChatRecord(id: ChatRef(id(100 + n * 10)), title: "", home: true, at: 3),
                ChatRecord(id: ChatRef(id(101 + n * 10)), title: words.chinese ? "週末市集採買" : "Weekend market list", home: false, at: 2),
                ChatRecord(id: ChatRef(id(102 + n * 10)), title: words.chinese ? "陽台要種什麼" : "What to grow on the balcony", home: false, at: 1)
            ]
            bot.chat = bot.chats[0].id
            bot.working = n % 3 == 0
            store.bots.append(bot)
            store.readings[bot.chat!] = Reading(talk: talk(words, n))
        }
        return store
    }

    static func talk(_ words: Words, _ n: Int) -> Talk {
        let zh = words.chinese
        let sets: [[Line]] = [
            [
                .mine(zh ? "這週陽台可以種什麼？" : "What can I plant on the balcony this week?"),
                .bot(zh ? """
                現在這個天氣，**三樣**最穩：

                1. **櫻桃蘿蔔**，三到四週就能收
                2. **芝麻葉**，怕熱，現在剛好
                3. **香菜**，直接撒種，不要移植

                盆子深 15 公分就夠。澆水的節奏可以看[這份筆記](https://example.com/water)。
                """ : """
                Three things do well in this weather:

                1. **Radishes**, ready in three to four weeks
                2. **Rocket**, which bolts in heat, so now is a good time
                3. **Coriander**, sown in place, not moved later

                A pot 15 cm deep is enough. There is a watering rhythm in [these notes](https://example.com/water).
                """),
                .mine(zh ? "那就蘿蔔，幫我排一下。" : "Radishes then. Plan it for me."),
                .bot(zh ? "排好了，週六早上播種，之後每兩天看一次土。我會在該澆水的那天提醒你。" : "Done. Sow on Saturday morning, then check the soil every two days. I will remind you on watering days.")
            ],
            [
                .mine(zh ? "晚餐想吃熱的，家裡有番茄跟蛋。" : "Something warm for dinner. I have tomatoes and eggs."),
                .bot(zh ? "番茄滑蛋，十五分鐘。\n\n- 番茄先煎出汁\n- 蛋**半熟就關火**\n- 起鍋前加一小撮糖" : "Tomato and eggs, fifteen minutes.\n\n- Cook the tomatoes until they give up their juice\n- Take the eggs off **half set**\n- Finish with a pinch of sugar"),
                .mine(zh ? "可以，再配一個湯。" : "Good. Add a soup.")
            ],
            [
                .mine(zh ? "週末兩天，想去海邊。" : "Two days by the sea this weekend."),
                .bot(zh ? "第一天走北邊的步道，下午在港口吃魚。第二天早上看日出，中午前回來，避開車潮。" : "Walk the north path on day one and eat fish at the harbour in the afternoon. Watch the sunrise on day two and head back before noon to miss the traffic.")
            ]
        ]
        var talk = Talk(lines: sets[n % sets.count])
        talk.working = n % 3 == 0 && n > 0
        return talk
    }

    static func far(_ store: Store, _ slots: [Int]) {
        let host = Host(on: "attic", name: store.words.chinese ? "閣樓的 Mac" : "Attic Mac")
        for at in slots {
            let talk = store.bots[at].chat.flatMap { store.readings.removeValue(forKey: $0) }
            store.bots[at].host = host
            store.bots[at].chats = store.bots[at].chats.map { ChatRecord(id: ChatRef($0.id.id, on: host.on), title: $0.title, home: $0.home, at: $0.at) }
            store.bots[at].chat = store.bots[at].chats[0].id
            store.readings[store.bots[at].chat!] = talk
        }
    }

    static func markdown(_ words: Words) -> Talk {
        let zh = words.chinese
        return Talk(lines: [
            .mine(zh ? "比較一下兩種做法。" : "Compare the two options."),
            .bot(zh ? """
            ## 結論
            先用 **小盆**，成本低，也好搬。

            | 做法 | 花費 | 多久收 |
            |---|---|---|
            | 小盆 | 低 | 四週 |
            | 木箱 | 中 | 三週 |

            - 土用現成的就好
              - 加一點珍珠石
            - 每天看一次 `soil.log`

            ```
            water --every 2d --amount 200ml
            ```

            > 雨天不用澆。
            """ : """
            ## Short answer
            Start with **small pots**. They cost less and move easily.

            | Option | Cost | Harvest |
            |---|---|---|
            | Small pots | Low | 4 weeks |
            | Planter box | Medium | 3 weeks |

            - Ready-made soil is fine
              - Mix in a little perlite
            - Check `soil.log` once a day

            ```
            water --every 2d --amount 200ml
            ```

            > Skip rainy days.
            """)
        ])
    }

    static func reading(_ words: Words) -> Talk {
        let zh = words.chinese
        let picture = NSTemporaryDirectory() + "bot-dock-sample.png"
        if let data = self.picture().tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:]) { try? data.write(to: URL(fileURLWithPath: picture)) }
        return Talk(lines: [
            .mine(zh ? "把播種的步驟整理給我。" : "Write down the sowing steps for me."),
            .tools([ToolUse(name: "Read", count: 3), ToolUse(name: "Bash", count: 12)]),
            .bot(zh ? """
            ## 播種步驟

            1. **量深度**
                - 櫻桃蘿蔔 1 公分
                - 香菜 0.5 公分
            2. 跑一次澆水表：

               ```sh
               water --every 2d --amount 200ml \\
                 --from saturday
               ```

               第一週只要噴霧。
            3. 貼上標籤

            - [x] 土準備好了
            - [ ] 種子還沒到

            | 種類 | 深度 | 間距 | 幾天發芽 | 備註 |
            |---|---|---|---|---|
            | 蘿蔔 | 1 cm | 5 cm | 4 | `直播` |
            | 香菜 | 0.5 cm | 3 cm | 10 | 先泡水一晚 |

            > 發芽前**不要**曬太陽：
            > - 用報紙蓋著
            > - 早晚各看一次

            細節在[陽台菜園](item:12)，天氣看 https://example.com/weather。

            ::orca-visual{file="rain-7c1e.html" title="未來兩週的雨量"}

            ![這是盆子的樣子](\(picture))
            """ : """
            ## Sowing steps

            1. **Measure the depth**
                - Radishes 1 cm
                - Coriander 0.5 cm
            2. Run the watering plan:

               ```sh
               water --every 2d --amount 200ml \\
                 --from saturday
               ```

               Only mist in the first week.
            3. Add labels

            - [x] Soil is ready
            - [ ] Seeds have not arrived

            | Kind | Depth | Gap | Days to sprout | Note |
            |---|---|---|---|---|
            | Radish | 1 cm | 5 cm | 4 | `sow direct` |
            | Coriander | 0.5 cm | 3 cm | 10 | soak overnight |

            > Keep them **out of the sun** until they sprout:
            > - cover with newspaper
            > - look twice a day

            Details are in [Balcony garden](item:12), the weather is at https://example.com/weather.

            ::orca-visual{file="rain-7c1e.html" title="Rain in the next two weeks"}

            ![What the pot looks like](\(picture))
            """)
        ])
    }

    static func write(_ dock: Dock, _ slot: Int, _ letters: Int) {
        guard let chat = dock.store.bots[slot].chat, var talk = dock.store.readings[chat]?.talk else { return }
        let whole = dock.words.chinese ? String(repeating: "湯就用剩下的番茄，加兩片薑，煮滾之後放豆腐。", count: 9) : String(repeating: "Use the rest of the tomatoes, add ginger, then tofu. ", count: 9)
        if case .bot = talk.lines.last, talk.lines.count > 3 { talk.lines.removeLast() }
        talk.lines.append(.bot(String(whole.prefix(letters))))
        dock.store.readings[chat] = Reading(talk: talk)
    }

    static func picture() -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: true) { area in
            NSGradient(starting: NSColor(red: 0.99, green: 0.86, blue: 0.62, alpha: 1), ending: NSColor(red: 0.96, green: 0.62, blue: 0.45, alpha: 1))?.draw(in: area, angle: 90)
            NSColor(red: 0.22, green: 0.50, blue: 0.36, alpha: 1).setFill()
            for turn in [-38.0, 0, 38] {
                let leaf = NSBezierPath(ovalIn: CGRect(x: -6, y: -28, width: 12, height: 28))
                leaf.transform(using: AffineTransform(rotationByDegrees: turn))
                leaf.transform(using: AffineTransform(translationByX: 32, byY: 38))
                leaf.fill()
            }
            NSColor(red: 0.99, green: 0.97, blue: 0.93, alpha: 1).setFill()
            let pot = NSBezierPath()
            pot.move(to: NSPoint(x: 18, y: 36))
            pot.line(to: NSPoint(x: 46, y: 36))
            pot.line(to: NSPoint(x: 42, y: 56))
            pot.line(to: NSPoint(x: 22, y: 56))
            pot.close()
            pot.fill()
            return true
        }
    }

    static func question(_ words: Words, _ name: String, n: Int = 0) -> Question {
        let zh = words.chinese
        let seeds = Decision(
            prompt: zh ? "種子要買哪一種？" : "Which seeds should I buy?",
            options: [
                Choice(label: zh ? "原生種" : "Heirloom", detail: zh ? "可以自己留種，長得慢一點。" : "You can save the seeds. They grow a little slower."),
                Choice(label: zh ? "改良種" : "Hybrid", detail: zh ? "比較好照顧，每年要重買。" : "Easier to care for. You buy them again each year."),
                Choice(label: zh ? "兩種各買一半" : "Half of each")
            ],
            recommended: 0
        )
        let herbs = Decision(prompt: zh ? "旁邊要一起種什麼？" : "What should grow next to them?", options: (zh ? ["香菜", "芝麻葉", "青蔥", "先空著"] : ["Coriander", "Rocket", "Spring onion", "Leave it empty"]).map { Choice(label: $0) }, multi: true)
        let day = Decision(prompt: zh ? "哪一天播種？" : "Which day do I sow?", options: (zh ? ["週六早上", "週日早上"] : ["Saturday morning", "Sunday morning"]).map { Choice(label: $0) }, recommended: 1)
        var question = Question(key: AskKey(uid: id(900 + n), event: "e\(60 + n)"), number: 12 + n, title: zh ? "陽台菜園" : "Balcony garden", chat: ChatRef(id(110)))
        question.background = zh ? "這週白天 24 度，晚上 17 度，適合直接播種。盆子還剩**兩個**。" : "It is 24 degrees by day and 17 at night, good for sowing outside. **Two** pots are left."
        question.decisions = [seeds]
        switch name {
        case "ask-draft":
            question.title = zh ? "給鄰居的信" : "Letter to the neighbours"
            question.background = zh ? """
            這是要貼在公布欄的整份草稿，看過再決定。

            ## 頂樓菜園開放認養

            各位鄰居好：

            頂樓的六個木箱整理好了，下個月開始可以認養。每一戶一箱，先登記先選位置。

            | 箱子 | 日照 | 適合 |
            |---|---|---|
            | 1、2 | 整天 | 番茄、辣椒 |
            | 3、4 | 上午 | 葉菜 |
            | 5、6 | 下午 | 香草 |

            **要一起遵守的事**

            - 每週至少去看兩次
            - 不用農藥
            - 水管用完要收好
              - 夏天早上七點前澆水
            - 收成的時候拍一張照片貼在這裡

            > 第一次種也沒關係，週日下午會有人教。

            想認養的人在下面寫上門牌號碼和想要的箱子，月底前會排好。

            謝謝大家。
            """ : """
            This is the whole draft for the notice board. Read it before you decide.

            ## Adopt a box on the roof

            Dear neighbours,

            The six wooden boxes on the roof are ready. From next month each home can adopt one. First come, first served.

            | Box | Sun | Good for |
            |---|---|---|
            | 1, 2 | All day | Tomatoes, chillies |
            | 3, 4 | Morning | Leafy greens |
            | 5, 6 | Afternoon | Herbs |

            **What we all agree to**

            - Visit at least twice a week
            - No pesticides
            - Roll up the hose after use
              - In summer, water before seven
            - Post a photo here when you harvest

            > New to this? Someone will help on Sunday afternoon.

            Write your door number and the box you want below. We settle it by the end of the month.

            Thank you all.
            """
            question.decisions = [Decision(prompt: zh ? "這份要貼出去嗎？" : "Should I post this?", options: [
                Choice(label: zh ? "貼，照這一版" : "Post it as it is"),
                Choice(label: zh ? "先改短一點" : "Make it shorter first", detail: zh ? "拿掉表格，只留規則。" : "Drop the table and keep the rules."),
                Choice(label: zh ? "不要貼" : "Don't post it")
            ], recommended: 0)]
        case "ask-three": question.decisions = [seeds, herbs, day]
        case "ask-multi": question.decisions = [herbs]
        case "ask-words":
            question.decisions = []
            question.background = zh ? "蘿蔔發芽了，可是有一半倒在土上。要我先補種，還是你想先看照片？" : "The radishes are up, but half of them lie flat. Should I sow again, or do you want to see a photo first?"
        default: break
        }
        return question
    }

    static func ask(_ store: Store, _ at: Int, _ name: String = "", n: Int = 0) {
        var question = question(store.words, name, n: n)
        let bot = store.bots[at]
        question.key = AskKey(uid: question.key.uid, event: question.key.event, on: bot.host?.on)
        question.chat = bot.chat
        store.inquiries[question.key] = Inquiry(question: question)
        store.bots[at].asks.append(Ask(text: question.decisions.first?.prompt ?? question.background, more: max(0, question.decisions.count - 1), chat: bot.chat, key: question.key, number: question.number, title: question.title))
        if name == "ask-three" || name == "ask-multi" {
            let multi = question.decisions.firstIndex { $0.multi }!
            var picks = question.decisions.map { _ in Pick() }
            picks[multi].options = [0, 2]
            if name == "ask-three" { picks[0].options = [0] }
            store.picks[question.key] = picks
            store.steps[question.key] = multi
        }
        if name == "ask-other" { store.picks[question.key] = [Pick(options: [], other: store.words.chinese ? "都先不要買，用去年留的" : "Neither. Use last year's seeds", typing: true)] }
        if name == "ask-changed" { store.inquiries[question.key]?.fresh = true }
        let states: [String: ReplyState] = [
            "ask-holding": .holding(3), "ask-sending": .sending, "ask-sent": .sent(queued: false), "ask-unsure": .unsure(canRetry: true),
            "ask-failed": .failed("runtime_unavailable"), "ask-late": .late, "ask-left": .holding(2)
        ]
        guard let state = states[name] else { return }
        store.replies[question.key] = Reply(question: question, picks: [Pick(options: [0])], state: state)
        store.picks[question.key] = [Pick(options: [0])]
        store.shown[bot.id] = question.key
        store.bots[at].sending = store.replies[question.key]!.going
        if case .sent = state { store.bots[at].asks[store.bots[at].asks.count - 1].done = true }
    }
}
