import AppKit

/// An icon in the text, like a link icon or a task box, centered on the capital letters.
final class IconAttachment: NSTextAttachment, CopyableAttachment {
  let copiedText: String

  init(
    image icon: NSImage?,
    color: NSColor,
    font: NSFont,
    spaceBefore: CGFloat = 0,
    spaceAfter: CGFloat = 0,
    copiedText: String = ""
  ) {
    self.copiedText = copiedText
    super.init(data: nil, ofType: nil)

    let iconSize = icon?.size ?? .zero
    let size = CGSize(
      width: spaceBefore + iconSize.width + spaceAfter,
      height: iconSize.height
    )

    image = NSImage(size: size, flipped: false) { _ in
      guard let icon, let context = NSGraphicsContext.current?.cgContext else { return false }
      let rect = CGRect(origin: CGPoint(x: spaceBefore, y: 0), size: iconSize)

      // The layer keeps the color inside the shape of the icon.
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      icon.draw(in: rect)
      if icon.isTemplate {
        color.set()
        rect.fill(using: .sourceIn)
      }
      context.endTransparencyLayer()
      return true
    }

    let y = (font.capHeight - size.height) / 2
    bounds = CGRect(origin: CGPoint(x: 0, y: y), size: size)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
}

extension NSImage {
  /// An SF Symbol at the size of text in `font`.
  static func symbol(_ name: String, font: NSFont) -> NSImage? {
    let configuration = NSImage.SymbolConfiguration(
      pointSize: font.pointSize * 0.8,
      weight: .medium
    )
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
      .withSymbolConfiguration(configuration)
  }
}
