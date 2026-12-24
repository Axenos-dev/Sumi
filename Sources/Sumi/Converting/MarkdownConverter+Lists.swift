import AppKit
import Markdown

/// Every item starts on a new line. The first paragraph goes right after the marker, and
/// the rest of the item goes below it, lined up with the text.
extension MarkdownConverter {
  func appendList(_ list: any ListItemContainer, to text: NSMutableAttributedString) {
    let depth = nestingDepth(of: list)

    for (index, item) in list.listItems.enumerated() {
      if index > 0 {
        text.append(NSAttributedString(string: "\n"))
      }
      appendListItem(item, at: index, depth: depth, to: text)
    }
  }

  private func appendListItem(
    _ item: ListItem,
    at index: Int,
    depth: Int,
    to text: NSMutableAttributedString
  ) {
    let levelWidth = style.list.indent + style.list.markerWidth
    let markerIndent = CGFloat(depth) * levelWidth + style.list.indent
    let marker = marker(for: item, at: index)

    // A wide marker, like a task box or a long number, moves the text of its item.
    let width = ceil(marker.size().width)
    let markerWidth = max(style.list.markerWidth, width + 4)
    let textIndent = markerIndent + markerWidth

    let children = Array(item.children)
    let firstParagraph = children.first as? Paragraph
    let otherBlocks = firstParagraph == nil ? children : Array(children.dropFirst())
    let endsList = endsOutermostList(item)

    // The marker line.
    let paragraphStyle = listParagraphStyle(
      firstLineIndent: markerIndent,
      indent: textIndent,
      endsList: endsList && otherBlocks.isEmpty,
      endsItem: otherBlocks.isEmpty || otherBlocks[0] is any ListItemContainer
    )
    let attributes = bodyAttributes(paragraphStyle)

    // The space fills up the marker width, so every line starts at the same place.
    var spaceAttributes = attributes
    spaceAttributes[.kern] = markerWidth - width - style.spaceWidth
    marker.addAttribute(.paragraphStyle, value: paragraphStyle, range: marker.fullRange)
    text.append(marker)
    text.append(NSAttributedString(string: " ", attributes: spaceAttributes))
    if let firstParagraph {
      appendInlines(firstParagraph.children, to: text, attributes: attributes)
    }

    // The rest of the item.
    guard !otherBlocks.isEmpty else { return }
    text.append(NSAttributedString(string: "\n", attributes: attributes))

    for (blockIndex, block) in otherBlocks.enumerated() {
      if blockIndex > 0 {
        text.append(NSAttributedString(string: "\n"))
      }

      guard let paragraph = block as? Paragraph else {
        appendBlock(block, to: text)
        continue
      }

      let isLast = blockIndex == otherBlocks.count - 1
      let paragraphStyle = listParagraphStyle(
        firstLineIndent: textIndent,
        indent: textIndent,
        endsList: endsList && isLast,
        endsItem: isLast || otherBlocks[blockIndex + 1] is any ListItemContainer
      )
      let attributes = bodyAttributes(paragraphStyle)
      appendInlines(paragraph.children, to: text, attributes: attributes)
    }
  }

  /// A bullet, a number, or a task box.
  private func marker(
    for item: ListItem,
    at index: Int
  ) -> NSMutableAttributedString {
    let body = style.bodyFont
    let attributes: TextAttributes = [.font: body]

    if let checkbox = item.checkbox {
      let isChecked = checkbox == .checked
      let box = IconAttachment(
        image: .symbol(isChecked ? "checkmark.square" : "square", font: body),
        color: isChecked ? style.linkColor : .secondaryLabelColor,
        font: body,
        copiedText: isChecked ? "[x]" : "[ ]"
      )
      return NSMutableAttributedString(
        attributedString: attachmentText(box, attributes: attributes)
      )
    }

    if let list = item.parent as? OrderedList {
      let number = Int(list.startIndex) + index
      return NSMutableAttributedString(string: "\(number).", attributes: attributes)
    }

    return NSMutableAttributedString(attributedString: bulletText(attributes: attributes))
  }

  func bulletText(attributes: TextAttributes) -> NSAttributedString {
    let bullet = BulletAttachment(
      size: style.list.bulletSize,
      color: style.textColor,
      font: attributes[.font] as? NSFont ?? style.bodyFont
    )
    return attachmentText(bullet, attributes: attributes)
  }

  /// How many lists contain `list`.
  private func nestingDepth(of list: any ListItemContainer) -> Int {
    var depth = 0
    var ancestor = list.parent
    while let markup = ancestor {
      if markup is ListItemContainer {
        depth += 1
      }
      ancestor = markup.parent
    }
    return depth
  }
}
