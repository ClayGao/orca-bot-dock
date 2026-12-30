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

    static func ask(_ words: Words, chat: ChatRef?) -> Ask {
        Ask(text: words.chinese ? "種子要買原生種還是改良種？原生種可以自己留種，改良種比較好照顧。" : "Heirloom or hybrid seeds? You can save heirloom seeds, hybrids are easier to care for.", more: 0, chat: chat, item: true)
    }
}
