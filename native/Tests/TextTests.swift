import Foundation

@MainActor
func textTests() async {
    await Check.test("markdown becomes blocks") {
        let blocks = Markdown.blocks("# Title\n\nHello **you**\nnext\n\n- a\n  - b\n1. c\n- [x] done\n\n```swift\nlet x = 1\n\n```\n> said\n> more\n\n| a | b |\n|---|:-:|\n| 1 |\n\n---\nend")
        Check.that(blocks == [
            .heading(1, "Title"), .paragraph("Hello **you**\nnext"), .item(depth: 0, marker: "•", text: "a"), .item(depth: 1, marker: "•", text: "b"),
            .item(depth: 0, marker: "1.", text: "c"), .item(depth: 0, marker: "☑", text: "done"), .code("let x = 1", language: "swift"), .quote([.paragraph("said\nmore")]),
            .table([["a", "b"], ["1", ""]]), .rule, .paragraph("end")
        ], "\(blocks)")
    }

    await Check.test("lists nest by their own indent, and keep what belongs to a point inside it") {
        let blocks = Markdown.blocks("1. one\n    - deep\n        - deeper\n\n   ```sh\n   run\n     more\n   ```\n\n   still one\n2. two\n\t- tab\n\nout\n- a\n- b")
        Check.that(blocks == [
            .item(depth: 0, marker: "1.", text: "one"), .item(depth: 1, marker: "•", text: "deep"), .item(depth: 2, marker: "•", text: "deeper"),
            .inside(depth: 0, .code("run\n  more", language: "sh")), .inside(depth: 0, .paragraph("still one")),
            .item(depth: 0, marker: "2.", text: "two"), .item(depth: 1, marker: "•", text: "tab"), .paragraph("out"),
            .item(depth: 0, marker: "•", text: "a"), .item(depth: 0, marker: "•", text: "b")
        ], "\(blocks)")
        Check.that(Markdown.blocks("> - a\n>   - b\n>\n> > in") == [.quote([.item(depth: 0, marker: "•", text: "a"), .item(depth: 1, marker: "•", text: "b"), .quote([.paragraph("in")])])], "quotes hold lists and quotes")
        Check.that(Markdown.blocks("- a\nlazy") == [.item(depth: 0, marker: "•", text: "a\nlazy")], "a wrapped point")
    }

    await Check.test("table cells may hold bars and code") {
        Check.that(Markdown.blocks("| a | b |\n|---|---|\n| x \\| y | `p|q` |") == [.table([["a", "b"], ["x | y", "`p|q`"]])], "\(Markdown.blocks("| a | b |\n|---|---|\n| x \\| y | `p|q` |"))")
    }

    await Check.test("visuals and pictures are blocks, never raw text") {
        Check.that(Markdown.blocks("see\n::orca-visual{file=\"rain-7c1e.html\" title=\"Rain by week\"}\nmore") == [.paragraph("see"), .visual("Rain by week", file: "rain-7c1e.html"), .paragraph("more")], "visual")
        Check.that(Markdown.blocks("::orca-visual{file=\"a.html\"}") == [.visual("", file: "a.html")] && Markdown.blocks("::orca-visual{file=\"a.ht") == [.visual("", file: "a.ht")], "without a title, or still being written")
        Check.that(Markdown.blocks("![A leaf](/tmp/leaf.png)") == [.image("A leaf", source: "/tmp/leaf.png")], "picture")
    }

    await Check.test("bare addresses and item links work, other schemes do not") {
        func links(_ text: String) -> [String] { Markdown.inline(text).runs.compactMap { $0.link?.absoluteString } }
        Check.that(links("看 https://example.com/a_b?c=1，然後 (http://example.com/x_(y)).") == ["https://example.com/a_b?c=1", "http://example.com/x_(y)"], "\(links("看 https://example.com/a_b?c=1，然後 (http://example.com/x_(y))."))")
        Check.that(links("[https://example.com/a](https://example.com/b)") == ["https://example.com/a"], "an address shown as a link goes where it says")
        Check.that(links("`https://example.com`").isEmpty, "not inside code")
        Check.that(links("[the draft](item:27) and [x](item:0) [y](item:4a) [z](file:///a)") == ["item:27"], "\(links("[the draft](item:27) and [x](item:0) [y](item:4a) [z](file:///a)"))")
        Check.that(String(Markdown.inline("[the draft](item:27)").characters) == "the draft", "no raw syntax")
        Check.that(Markdown.itemNumber(URL(string: "item:27")!) == 27 && Markdown.itemNumber(URL(string: "https://item:27")!) == nil, "number")
    }

    await Check.test("what was read stays, and new entries join on") {
        func say(_ n: Int) -> Passage { Passage(kind: n % 2 == 0 ? .user : .bot, text: "line \(n)") }
        let bash = Passage(kind: .tool, text: "Bash")
        var history = History().joined(with: (0..<10).map(say), limited: true)
        history = history.joined(with: (6..<16).map(say), limited: true)
        Check.that(history.entries == (0..<16).map(say) && history.cut, "joined, \(history.entries.count)")
        history = history.joined(with: (7..<15).map(say) + [Passage(kind: .bot, text: "line 15 and more"), bash], limited: true)
        Check.that(history.entries.count == 17 && history.entries[15].text == "line 15 and more", "a growing reply is replaced, not repeated")
        let before = history
        Check.that(history.joined(with: Array(before.entries.suffix(9)), limited: true) == before, "nothing new, nothing changes")
        history = history.joined(with: (40..<50).map(say), limited: true)
        Check.that(history.entries == (40..<50).map(say) && history.cut, "a gap starts over and never pretends")
        history = history.joined(with: [say(1)], limited: false)
        Check.that(history.entries == [say(1)] && !history.cut, "a whole short chat is taken as it is")
        var long = History()
        for n in 0..<80 { long = long.joined(with: (n * 10..<n * 10 + 30).map(say), limited: true) }
        Check.that(long.entries.count == History.most && long.entries.last == say(819), "bounded, \(long.entries.count)")
        let waits = Passage(kind: .asked, text: "May I?", pending: true)
        let moved = History().joined(with: [waits] + (0..<9).map(say), limited: true).joined(with: (3..<12).map(say), limited: true)
        Check.that(moved.entries.count == 13 && Records.talk(moved, working: false, mailLabel: "").ask == nil, "an old question does not wait forever")
        let tools = History().joined(with: [say(0)] + Array(repeating: bash, count: 30), limited: true).joined(with: Array(repeating: bash, count: 25) + [say(1)], limited: true)
        Check.that(tools.entries.first == say(0) && tools.entries.last == say(1), "a run of tools does not break the join")
    }

    await Check.test("tools fold into one line, and the one in use is named") {
        let rows: [[String: Any]] = [["kind": "message", "role": "user", "text": "go"], ["kind": "tool", "name": "Bash", "state": "completed"], ["kind": "tool", "name": "mcp__garden__water_pots", "state": "completed"], ["kind": "tool", "name": "Bash", "state": "running"]]
        let talk = Records.talk(["state": "working", "limited": true, "entries": rows], mailLabel: "")
        Check.that(talk.lines == [.mine("go"), .tools([ToolUse(name: "water pots", count: 1), ToolUse(name: "Bash", count: 2)])], "\(talk.lines)")
        Check.that(talk.doing == ToolUse(name: "Bash", count: 2) && talk.cut && !talk.speaking, "in use")
        let done = Records.talk(["entries": rows + [["kind": "message", "role": "assistant", "text": "ok"]]], mailLabel: "")
        Check.that(done.doing == nil && done.lines.count == 3 && !done.cut, "done")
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
        Check.that(talk.lines == [.mine("hi"), .tools([ToolUse(name: "x", count: 1)]), .mail("Seeds are in"), .mine("and mine"), .bot("**he")], "\(talk.lines)")
        Check.that(talk.speaking && talk.ask == nil, "is speaking")
        let asked = Records.talk(["entries": [["kind": "question", "pending": true, "text": "Which?"]]], mailLabel: "")
        Check.that(asked.ask?.text == "Which?", "a pending question")
    }

    await Check.test("both languages") {
        Check.that(Words.system(["zh-Hant-TW", "en"]).chinese && !Words.system(["en-US", "zh-Hant"]).chinese && !Words.system([]).chinese, "follows the first language")
        Check.that(Words(chinese: true).summary(waiting: 2, working: 1) == "2 題等你" && Words(chinese: false).summary(waiting: 0, working: 0).isEmpty, "summary")
    }
}
