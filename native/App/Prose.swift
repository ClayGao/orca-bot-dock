import SwiftUI

struct Prose: View, Equatable {
    let source: String

    var body: some View {
        let blocks = Markdown.blocks(source)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { at, block in
                view(block).padding(.top, at == 0 ? 0 : gap(blocks[at - 1], block))
            }
        }
        .font(Look.bodyFont)
        .foregroundStyle(Look.text)
        .tint(Look.text)
    }

    private func gap(_ above: Block, _ below: Block) -> Double {
        if case .item = above, case .item = below { return 6 }
        if case .heading = below { return 16 }
        if case .heading = above { return 6 }
        return 11
    }

    private func words(_ text: String) -> Text {
        var styled = Markdown.inline(text)
        for run in styled.runs {
            if run.inlinePresentationIntent?.contains(.code) == true {
                styled[run.range].font = .system(size: 12, design: .monospaced)
                styled[run.range].backgroundColor = Color.white.opacity(0.10)
            }
            if run.link != nil {
                styled[run.range].underlineStyle = .single
                styled[run.range].foregroundColor = Look.text
            }
        }
        return Text(styled)
    }

    @ViewBuilder
    private func view(_ block: Block) -> some View {
        switch block {
        case .paragraph(let text):
            words(text).lineSpacing(Look.lineSpacing).fixedSize(horizontal: false, vertical: true)
        case .heading(let level, let text):
            words(text).font(.system(size: level == 1 ? 16 : level == 2 ? 14.5 : 13, weight: .semibold)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        case .item(let depth, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(marker).foregroundStyle(Look.soft).monospacedDigit().frame(minWidth: 12, alignment: .trailing)
                words(text).lineSpacing(Look.lineSpacing).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, Double(depth) * 16)
        case .code(let text):
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .lineSpacing(4)
                .foregroundStyle(Color.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.raised))
        case .quote(let text):
            words(text).lineSpacing(Look.lineSpacing).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Capsule().fill(Color.white.opacity(0.18)).frame(width: 3) }
        case .table(let rows):
            Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 7) {
                ForEach(Array(rows.enumerated()), id: \.offset) { at, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            words(cell).font(.system(size: 12, weight: at == 0 ? .semibold : .regular)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.raised))
        case .rule:
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
        }
    }
}
