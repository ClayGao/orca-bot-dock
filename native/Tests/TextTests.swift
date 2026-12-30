import Foundation

@MainActor
func textTests() async {
    await Check.test("markdown becomes blocks") {
        let blocks = Markdown.blocks("# Title\n\nHello **you**\nnext\n\n- a\n  - b\n1. c\n- [x] done\n\n```swift\nlet x = 1\n\n```\n> said\n> more\n\n| a | b |\n|---|:-:|\n| 1 |\n\n---\nend")
        Check.that(blocks == [
            .heading(1, "Title"), .paragraph("Hello **you**\nnext"), .item(depth: 0, marker: "•", text: "a"), .item(depth: 1, marker: "•", text: "b"),
            .item(depth: 0, marker: "1.", text: "c"), .item(depth: 0, marker: "☑", text: "done"), .code("let x = 1"), .quote("said\nmore"),
            .table([["a", "b"], ["1", ""]]), .rule, .paragraph("end")
        ], "\(blocks)")
    }

    await Check.test("no markdown signs are left in what you see") {
        let cases = [
            "**bold** and *thin* and `code`": "bold and thin and code",
            "half **bol": "half bol", "half **bold*": "half bold", "just **": "just ", "open `cod": "open cod", "tick `": "tick ",
            "[text](https://example.com)": "text", "see [text](https://exam": "see text", "![cat](https://example.com/cat.png)": "cat",
            "2 * 3 = 6": "2 * 3 = 6", "`**raw**`": "**raw**", "蛋**半熟就關火**": "蛋半熟就關火"
        ]
        for (source, seen) in cases {
            let got = String(Markdown.inline(source).characters)
            Check.that(got == seen, "\(source) gave \(got)")
        }
        Check.that(Markdown.blocks("```\nhalf") == [.code("half")], "an open fence is code")
    }

    await Check.test("only web links open") {
        for (source, fine) in ["[a](https://example.com)": true, "[a](http://example.com)": true, "[a](file:///etc/hosts)": false, "[a](javascript:alert(1))": false, "[a](orca://x)": false] {
            Check.that(Markdown.inline(source).runs.contains { $0.link != nil } == fine, source)
        }
    }

    await Check.test("dangerous text is refused") {
        for bad in ["", " ", "/clear", "/ x", "a\u{0}b", "a\u{1b}[31m", "a\u{202e}b", "a\u{2066}b", "a\u{200b}b", "a\u{7f}", "a\u{feff}b", "a\u{e0041}", " lead", "tail\n", String(repeating: "x", count: 24001)] {
            Check.that(!Commands.isSendable(bad), "refuses \(bad.debugDescription.prefix(30))")
        }
        for fine in ["hi", "兩行\n文字", "a/b", "--now", "$(rm -rf ~) `x` \"y\" 'z'; &", "👩‍👩‍👧 ok", "❤️"] {
            Check.that(Commands.isSendable(fine), "takes \(fine)")
        }
        Check.that(Commands.tidy("  \r\n\ta\r\nb\t ") == "a\nb", "tidy")
        Check.that(!Commands.isSendable(Commands.tidy("  /clear")), "no way around with spaces")
    }

    await Check.test("only known commands run") {
        let id = "3540ecf3-47c3-4876-b825-81bf5d6b3595"
        Check.that((try? Commands.send(chat: ChatRef(id), text: "--now"))?.args == ["agent", "send", "--id", "orca_session_id:\(id)", "--text=--now", "--json"], "text is one argument")
        for args in [["bot", "rm"], ["agent", "send", "--id", "orca_session_id:\(id)", "--text=/x", "--json"], ["agent", "read", "--help", "--limit", "60", "--json"], ["bot", "chats", "--bot", "--all", "--json"], ["bot", "list", "--json", "--x"], ["bot", "list", "--json\n"]] {
            Check.that(!Commands.isAllowed(args), "\(args)")
        }
        for name in ["-x", "", "a\nb", "a\u{202e}"] { Check.that((try? Commands.chats(bot: name)) == nil, "name \(name.debugDescription)") }
        for name in ["小幫手", "Nova in x", "b.o_t-1"] { Check.that((try? Commands.chats(bot: name)).map { Commands.isAllowed($0.args) } == true, "name \(name)") }
        for bad in ["x", id.uppercased(), id + "\n"] { Check.that((try? Commands.read(chat: ChatRef(bad))) == nil, "id \(bad)") }
    }

    await Check.test("a chat is read into lines") {
        let mail = "── From: Someone (term_1) ─────\nSubject: Seeds are in\nbody\n────────────────────\n[Orca: a note]\nand mine"
        let talk = Records.talk(["state": "working", "entries": [
            ["kind": "message", "role": "user", "text": "hi\u{202e}"], ["kind": "tool", "name": "x"], ["kind": "message", "role": "assistant", "text": "NO_REPLY"],
            ["kind": "message", "role": "user", "text": mail], ["kind": "message", "role": "assistant", "text": "**he"], ["kind": "odd"], ["kind": "message", "role": "system", "text": "hidden"]
        ]], mailLabel: "mail")
        Check.that(talk.lines == [.mine("hi"), .mail("Seeds are in"), .mine("and mine"), .bot("**he")], "\(talk.lines)")
        Check.that(talk.speaking && talk.ask == nil, "is speaking")
        let asked = Records.talk(["entries": [["kind": "question", "pending": true, "text": "Which?"]]], mailLabel: "")
        Check.that(asked.ask?.text == "Which?", "a pending question")
    }

    await Check.test("both languages") {
        Check.that(Words.system(["zh-Hant-TW", "en"]).chinese && !Words.system(["en-US", "zh-Hant"]).chinese && !Words.system([]).chinese, "follows the first language")
        Check.that(Words(chinese: true).summary(waiting: 2, working: 1) == "2 題等你" && Words(chinese: false).summary(waiting: 0, working: 0).isEmpty, "summary")
    }
}
