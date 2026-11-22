import SwiftUI

/// I colori e i corpi con cui si disegna una risposta.
///
/// Due ambienti diversi usano lo stesso parser: la tendina del notch, sempre
/// scura, e le finestre normali, che seguono l'aspetto di sistema. Cambiando
/// solo lo stile, il Markdown si legge bene in entrambi.
struct MarkdownStyle {
    var bodyFont: Font
    var baseSize: CGFloat
    var textColor: Color
    var secondaryColor: Color
    var codeBackground: Color
    var codeTextColor: Color
    var accentColor: Color
    var quoteColor: Color

    /// Dentro la tendina del notch.
    static let notch = MarkdownStyle(
        bodyFont: Theme.Font.overlayBody(13),
        baseSize: 13,
        textColor: Theme.Notch.textPrimary,
        secondaryColor: Theme.Notch.textSecondary,
        codeBackground: Theme.Notch.codeBackground,
        codeTextColor: Theme.Notch.textPrimary,
        accentColor: Theme.Status.processing,
        quoteColor: Theme.Notch.textSecondary
    )

    /// Nelle finestre normali.
    static let document = MarkdownStyle(
        bodyFont: .system(size: 13.5),
        baseSize: 13.5,
        textColor: .primary,
        secondaryColor: .secondary,
        codeBackground: Color.primary.opacity(0.06),
        codeTextColor: .primary,
        accentColor: .accentColor,
        quoteColor: .secondary
    )
}

/// Disegna una risposta in Markdown.
struct MarkdownView: View {

    let text: String
    var style: MarkdownStyle = .notch

    @State private var cache = MarkdownRenderCache()

    var body: some View {
        let parsed = cache.result(for: text)

        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(parsed.blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block, style: style)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

/// Disegna un singolo blocco.
struct MarkdownBlockView: View {

    let block: MarkdownBlock
    let style: MarkdownStyle

    var body: some View {
        switch block {
        case .paragraph(let source):
            Text(inline(source))
                .lineSpacing(3)

        case .heading(let level, let source):
            // Il corpo va passato qui dentro, non applicato con `.font` dopo:
            // un `AttributedString` porta con se' il font di ogni tratto, e
            // quello vince su qualunque cosa si imposti dall'esterno.
            Text(inline(source, font: Theme.headingFont(level: level)))
                .foregroundStyle(style.textColor)
                .padding(.top, Theme.headingTopPadding(level: level))

        case .codeBlock(let language, let code, let isOpen):
            CodeBlockView(language: language, code: code, isOpen: isOpen, style: style)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("•")
                            .foregroundStyle(style.secondaryColor)
                        Text(inline(item))
                            .lineSpacing(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

        case .orderedList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("\(item.number).")
                            .foregroundStyle(style.secondaryColor)
                            .monospacedDigit()
                            .frame(minWidth: 16, alignment: .trailing)
                        Text(inline(item.text))
                            .lineSpacing(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

        case .quote(let source):
            HStack(alignment: .top, spacing: 9) {
                Capsule()
                    .fill(style.accentColor.opacity(0.6))
                    .frame(width: 2.5)
                Text(inline(source))
                    .foregroundStyle(style.quoteColor)
                    .lineSpacing(3)
            }
            .fixedSize(horizontal: false, vertical: true)

        case .rule:
            Rectangle()
                .fill(style.secondaryColor.opacity(0.25))
                .frame(height: 1)
                .padding(.vertical, 2)

        case .table(let headers, let rows):
            MarkdownTableView(headers: headers, rows: rows, style: style)
        }
    }

    private func inline(_ source: String, font: SwiftUI.Font? = nil) -> AttributedString {
        InlineMarkdown.attributed(
            source,
            font: font ?? style.bodyFont,
            color: style.textColor,
            codeBackground: style.codeBackground
        )
    }
}

/// Una tabella Markdown, resa come griglia con bordi tenui.
struct MarkdownTableView: View {

    let headers: [String]
    let rows: [[String]]
    let style: MarkdownStyle

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
            GridRow {
                ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                    Text(InlineMarkdown.attributed(
                        header,
                        font: style.bodyFont.bold(),
                        color: style.textColor,
                        codeBackground: style.codeBackground
                    ))
                }
            }
            Rectangle()
                .fill(style.secondaryColor.opacity(0.25))
                .frame(height: 1)
                .gridCellColumns(max(headers.count, 1))

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        Text(InlineMarkdown.attributed(
                            cell,
                            font: style.bodyFont,
                            color: style.textColor,
                            codeBackground: style.codeBackground
                        ))
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(style.codeBackground.opacity(0.5))
        )
    }
}
