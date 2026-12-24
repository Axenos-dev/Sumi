import AppKit
import Markdown

extension MarkdownConverter {
  /// Appends inline markup: text, emphasis, links, inline code, and so on.
  func appendInlines(
    _ markups: some Sequence<any Markup>,
    to text: NSMutableAttributedString,
    attributes: TextAttributes
  ) {
    for markup in markups {
      var attributes = attributes

      switch markup {
      case let plainText as Markdown.Text:
        appendText(plainText.string, to: text, attributes: attributes)

      case is SoftBreak:
        text.append(NSAttributedString(string: " ", attributes: attributes))

      case is Markdown.LineBreak:
        text.append(NSAttributedString(string: lineSeparator, attributes: attributes))

      case let inlineCode as InlineCode:
        text.append(inlineCodeText(inlineCode.code, attributes: attributes))

      case let strong as Strong:
        attributes[.font] = (attributes[.font] as? NSFont)?.adding(.bold)
        appendInlines(strong.children, to: text, attributes: attributes)

      case let emphasis as Emphasis:
        attributes[.font] = (attributes[.font] as? NSFont)?.adding(.italic)
        appendInlines(emphasis.children, to: text, attributes: attributes)

      case let strikethrough as Strikethrough:
        attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        appendInlines(strikethrough.children, to: text, attributes: attributes)

      case let link as Markdown.Link:
        appendLink(link, to: text, attributes: attributes)

      case let image as Markdown.Image:
        text.append(imageText(image, attributes: attributes))

      case let html as InlineHTML:
        let isLineBreak = ["<br>", "<br/>", "<br />"].contains(html.rawHTML.lowercased())
        let string = isLineBreak ? lineSeparator : html.rawHTML
        text.append(NSAttributedString(string: string, attributes: attributes))

      default:
        appendInlines(markup.children, to: text, attributes: attributes)
      }
    }
  }

  // MARK: Text and formulas

  /// Appends text, with a formula wherever there's a formula token.
  private func appendText(
    _ string: String,
    to text: NSMutableAttributedString,
    attributes: TextAttributes
  ) {
    guard !formulas.isEmpty else {
      appendPlainText(string, to: text, attributes: attributes)
      return
    }

    for piece in MathExtraction.pieces(of: string) {
      switch piece {
      case .text(let part):
        appendPlainText(String(part), to: text, attributes: attributes)

      case .formula(let number):
        guard formulas.indices.contains(number) else { continue }
        // The size of the text around it, so formulas in headings are bigger.
        let font = attributes[.font] as? NSFont ?? style.bodyFont
        text.append(formulaText(formulas[number], font: font, attributes: attributes))
      }
    }
  }

  /// Emoji are a quarter bigger than their font size, so they get a smaller font. Then
  /// they are about as big as the letters around them.
  private func appendPlainText(
    _ string: String,
    to text: NSMutableAttributedString,
    attributes: TextAttributes
  ) {
    let start = text.length
    text.append(NSAttributedString(string: string, attributes: attributes))

    // Every emoji has a byte from E2 on, and most text doesn't, so this skips the loop.
    guard string.utf8.contains(where: { $0 >= 0xE2 }) else { return }
    guard let font = attributes[.font] as? NSFont else { return }

    let emojiFont = font.withSize(font.pointSize * 0.83)
    var location = start
    for character in string {
      let length = character.utf16.count
      if character.isEmoji {
        let range = NSRange(location: location, length: length)
        text.addAttribute(.font, value: emojiFont, range: range)
      }
      location += length
    }
  }

  /// A formula, or its LaTeX if SwiftMath can't read it.
  func formulaText(
    _ formula: Formula,
    font: NSFont,
    attributes: TextAttributes
  ) -> NSAttributedString {
    let source = formula.isDisplay ? "$$\(formula.latex)$$" : "$\(formula.latex)$"
    let attachment = MathAttachment(
      latex: formula.latex,
      font: font,
      isDisplay: formula.isDisplay,
      copiedText: source
    )

    guard let attachment else {
      return NSAttributedString(string: source, attributes: attributes)
    }
    return attachmentText(attachment, attributes: attributes)
  }

  // MARK: Inline code

  /// Monospaced code on a gray pill. The padding inside the pill is kerning on word
  /// joiners around the code, so it stays with the code when lines wrap.
  func inlineCodeText(_ code: String, attributes: TextAttributes) -> NSAttributedString {
    let font = attributes[.font] as? NSFont ?? style.bodyFont

    // Bold text around the code makes bold code. The text storage does that anyway.
    let scale = font.pointSize / style.bodyFont.pointSize
    var codeFont = style.inlineCodeFont
    codeFont = codeFont.withSize(codeFont.pointSize * scale)
    if font.fontDescriptor.symbolicTraits.contains(.bold) {
      codeFont = codeFont.adding(.bold)
    }

    var codeAttributes = attributes
    codeAttributes[.font] = codeFont
    codeAttributes[.backgroundColor] = style.inlineCodeBackground
    codeAttributes[.codePill] = CodePill(
      cornerRadius: style.inlineCode.cornerRadius,
      verticalPadding: style.inlineCode.verticalPadding
    )
    codeAttributes[.kern] = nil
    // Code inside a link keeps the link color.
    if attributes[.link] == nil {
      codeAttributes[.foregroundColor] = style.inlineCodeColor
    }

    var paddingAttributes = codeAttributes
    paddingAttributes[.kern] = style.inlineCode.horizontalPadding
    paddingAttributes[.underlineStyle] = nil
    let padding = NSAttributedString(string: wordJoiner, attributes: paddingAttributes)

    // A zero-width space lets the line break right before the code.
    let text = NSMutableAttributedString(string: zeroWidthSpace, attributes: attributes)
    text.append(padding)
    text.append(NSAttributedString(string: code, attributes: codeAttributes))
    text.append(padding)
    return text
  }

  // MARK: Links and images

  private func appendLink(
    _ link: Markdown.Link,
    to text: NSMutableAttributedString,
    attributes: TextAttributes
  ) {
    guard let url = link.destination.flatMap(style.url(for:)) else {
      appendInlines(link.children, to: text, attributes: attributes)
      return
    }

    var attributes = attributes
    attributes[.link] = url
    attributes[.foregroundColor] = style.linkColor
    if let weight = style.link.weight, let font = attributes[.font] as? NSFont {
      attributes[.font] = font.atLeast(NSFont.Weight(weight))
    }
    if let icon = linkIcon(for: link, url: url, attributes: attributes) {
      text.append(icon)
    }

    if style.link.isUnderlined {
      attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
    }
    appendInlines(link.children, to: text, attributes: attributes)
  }

  /// The icon before a link, if the link style gives it one. A word joiner keeps the icon
  /// on the line of the first word.
  private func linkIcon(
    for link: Markdown.Link,
    url: URL,
    attributes: TextAttributes
  ) -> NSAttributedString? {
    guard let linkStyle = style.linkStyle else { return nil }

    let font = attributes[.font] as? NSFont ?? style.bodyFont
    let image: NSImage?
    let markdownLink = MarkdownLink(
      url: url,
      label: link.plainText,
      isCode: link.children.allSatisfy { $0 is InlineCode }
    )
    switch linkStyle.style(markdownLink) {
    case .text: return nil
    case .symbol(let name): image = .symbol(name, font: font)
    case .image(let icon): image = icon
    }

    let icon = IconAttachment(
      image: image,
      color: style.linkColor,
      font: font,
      spaceBefore: style.link.spaceBeforeIcon,
      spaceAfter: style.link.spaceAfterIcon
    )

    let text = NSMutableAttributedString()
    text.append(attachmentText(icon, attributes: attributes))
    text.append(NSAttributedString(string: wordJoiner, attributes: attributes))
    return text
  }

  /// An image, or its alt text when the source isn't a valid URL.
  private func imageText(
    _ image: Markdown.Image,
    attributes: TextAttributes
  ) -> NSAttributedString {
    guard let url = image.source.flatMap(style.url(for:)) else {
      return NSAttributedString(string: image.plainText, attributes: attributes)
    }

    let attachment = ImageAttachment(url: url, alternativeText: image.plainText)
    return attachmentText(attachment, attributes: attributes)
  }
}
