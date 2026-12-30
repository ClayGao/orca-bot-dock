import AppKit
import SwiftUI

private struct OnThisMac: EnvironmentKey { static let defaultValue = true }
private struct DockWords: EnvironmentKey { static let defaultValue = Words(chinese: false) }

extension EnvironmentValues {
    var onThisMac: Bool {
        get { self[OnThisMac.self] }
        set { self[OnThisMac.self] = newValue }
    }

    var dockWords: Words {
        get { self[DockWords.self] }
        set { self[DockWords.self] = newValue }
    }
}

struct Prose: View, Equatable {
    let source: String

    var body: some View { Blocks(blocks: Markdown.blocks(source)).font(Look.bodyFont).foregroundStyle(Look.text).tint(Look.text) }
}

struct Blocks: View {
    let blocks: [Block]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { at, block in
                view(block).padding(.top, at == 0 ? 0 : gap(blocks[at - 1], block))
            }
        }
    }

    private func gap(_ above: Block, _ below: Block) -> Double {
        if case .item = above, case .item = below { return 6 }
        if case .item = above, case .inside = below { return 7 }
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

    private func view(_ block: Block) -> AnyView {
        if case .inside(let depth, let inner) = block { return AnyView(view(inner).padding(.leading, Double(depth) * 16 + 19)) }
        return AnyView(plain(block))
    }

    @ViewBuilder
    private func plain(_ block: Block) -> some View {
        switch block {
        case .inside: EmptyView()
        case .image(let title, let source): PictureView(title: title, source: source)
        case .visual(let title, _): VisualCard(title: title)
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
        case .code(let text, let language): CodeBlock(text: text, language: language)
        case .quote(let inner):
            Blocks(blocks: inner).foregroundStyle(Look.soft)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Capsule().fill(Color.white.opacity(0.18)).frame(width: 3) }
        case .table(let rows): table(rows)
        case .rule:
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
        }
    }

    @ViewBuilder
    private func table(_ rows: [[String]]) -> some View {
        let wide = (rows.first?.count ?? 0) > 3
        let grid = Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { at, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        words(cell).font(.system(size: 12, weight: at == 0 ? .semibold : .regular)).lineSpacing(3)
                            .frame(maxWidth: wide ? 190 : nil, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if at == 0 { Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1).gridCellUnsizedAxes(.horizontal) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        Group {
            if wide {
                ViewThatFits(in: .horizontal) {
                    grid.fixedSize(horizontal: true, vertical: false)
                    ScrollView(.horizontal) { grid.fixedSize(horizontal: true, vertical: false) }.scrollIndicators(.automatic)
                }
            } else {
                grid
            }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.raised))
    }
}

struct CodeBlock: View {
    @Environment(\.dockWords) private var words
    let text: String
    let language: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language).font(.system(size: 10.5)).foregroundStyle(Look.faint)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copied = false
                    }
                } label: {
                    Label(copied ? words.copied : words.copy, systemImage: copied ? "checkmark" : "doc.on.doc").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Look.soft)
                }
                .buttonStyle(QuietButton(padding: EdgeInsets(top: 3, leading: 7, bottom: 3, trailing: 7), radius: 7, filled: false))
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            .padding(.top, 5)
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .lineSpacing(4)
                .foregroundStyle(Color.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 3)
                .padding(.bottom, 10)
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.raised))
    }
}

struct VisualCard: View {
    @Environment(\.dockWords) private var words
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis").font(.system(size: 15)).foregroundStyle(Look.soft)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.isEmpty ? words.visual : title).font(.system(size: 13, weight: .medium)).foregroundStyle(Look.text).lineLimit(2)
                Text(words.visualHint).font(.system(size: 11)).foregroundStyle(Look.faint)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Look.raised))
        .accessibilityElement(children: .combine)
    }
}

struct PictureView: View {
    @Environment(\.onThisMac) private var onThisMac
    @Environment(\.dockWords) private var words
    let title: String
    let source: String
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: min(image.size.width, 520), maxHeight: 260, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel(title)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "photo").font(.system(size: 12)).foregroundStyle(Look.faint)
                    if let link = URL(string: source), Markdown.isWeb(link) {
                        SwiftUI.Link(title.isEmpty ? words.picture : title, destination: link).underline()
                    } else {
                        Text(title.isEmpty ? words.picture : title)
                        Text(words.inOrcaOnly).foregroundStyle(Look.faint)
                    }
                }
                .font(.system(size: 12))
                .foregroundStyle(Look.soft)
            }
        }
        .task(id: source) { if onThisMac, let file = Pictures.file(source) { image = await Pictures.load(file) } }
    }
}

enum Pictures {
    static let kinds: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff"]
    static let largest = 24 * 1024 * 1024

    static var places: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [home + "/Library/Application Support/orca/chat-scratch/", home + "/Library/Application Support/orca/agent-session-attachments/", home + "/.orca/", "/private/tmp/", "/private/var/folders/"]
    }

    static func file(_ source: String, places: [String] = Pictures.places) -> URL? {
        let path = source.hasPrefix("file://") ? URL(string: source)?.path ?? "" : source.removingPercentEncoding ?? source
        guard path.hasPrefix("/"), kinds.contains((path as NSString).pathExtension.lowercased()) else { return nil }
        guard let real = realpath(path, nil) else { return nil }
        defer { free(real) }
        let whole = String(cString: real)
        guard places.contains(where: whole.hasPrefix), kinds.contains((whole as NSString).pathExtension.lowercased()) else { return nil }
        let url = URL(fileURLWithPath: whole)
        guard let facts = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), facts.isRegularFile == true, facts.fileSize ?? .max <= largest else { return nil }
        return url
    }

    static func load(_ file: URL) async -> NSImage? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1040, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
                guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return done.resume(returning: nil) }
                done.resume(returning: NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2)))
            }
        }
    }
}
