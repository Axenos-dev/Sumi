import AppKit

/// A round bullet, centered on the capital letters. The character of the font is small,
/// and a bigger one makes its line taller.
final class BulletAttachment: NSTextAttachment, CopyableAttachment {
  let copiedText = "•"

  @MainActor
  init(size: CGFloat, color: NSColor, font: NSFont) {
    super.init(data: nil, ofType: nil)
    attachmentCell = BulletCell(size: size, color: color, font: font)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}

/// Fills a circle. An image does the same, but AppKit draws those much slower, and a list
/// has many bullets.
private final class BulletCell: NSTextAttachmentCell {
  private let size: CGFloat
  private let color: NSColor
  private let baselineOffset: CGFloat

  init(size: CGFloat, color: NSColor, font: NSFont) {
    self.size = size
    self.color = color
    baselineOffset = (font.capHeight - size) / 2
    super.init(textCell: "")
  }

  required init(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  nonisolated override func cellSize() -> NSSize {
    CGSize(width: size, height: size)
  }

  nonisolated override func cellBaselineOffset() -> NSPoint {
    CGPoint(x: 0, y: baselineOffset)
  }

  override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
    color.setFill()
    NSBezierPath(ovalIn: cellFrame).fill()
  }
}
