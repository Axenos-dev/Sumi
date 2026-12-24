import AppKit

extension NSAttributedString.Key {
  static let codePill = NSAttributedString.Key("SumiCodePill")
}

/// The shape of the background of inline code.
struct CodePill: Hashable {
  var cornerRadius: CGFloat
  var verticalPadding: CGFloat
}

/// Draws text backgrounds, like inline code, as rounded pills. The default layout manager
/// fills the whole line, line spacing included. The horizontal padding comes from kerns
/// in the text, so a pill is as wide as its text.
final class RoundedBackgroundLayoutManager: NSLayoutManager, NSLayoutManagerDelegate {
  /// New text that is still appearing, in the order of the text.
  var arrivals: [Arrival] = []

  override init() {
    super.init()
    delegate = self
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    delegate = self
  }

  /// Moves inline code to the next line in one piece when it fits there. Otherwise a path
  /// like `internal/volume/create.go` breaks after a slash.
  func layoutManager(
    _ layoutManager: NSLayoutManager,
    shouldBreakLineByWordBeforeCharacterAt index: Int
  ) -> Bool {
    guard index > 0 else { return true }

    let background: NSColor? = attribute(.backgroundColor, at: index)
    let backgroundBefore: NSColor? = attribute(.backgroundColor, at: index - 1)
    return background == nil || backgroundBefore == nil
  }

  /// Draws the pills in whole pieces. AppKit asks for the background in one piece for each
  /// change of any attribute, so an underline would cut a pill in two.
  override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
    if let textStorage, let textContainer = textContainers.first {
      let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
      textStorage.enumerateAttribute(.codePill, in: characters) { shape, range, _ in
        guard let shape = shape as? CodePill else { return }
        drawPill(shape, at: range.location, origin: origin, in: textContainer)
      }
    }

    super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
  }

  override func fillBackgroundRectArray(
    _ rectArray: UnsafePointer<NSRect>,
    count rectCount: Int,
    forCharacterRange charRange: NSRange,
    color: NSColor
  ) {
    // The selection comes through here too, in its own color. It draws as usual.
    let shape: CodePill? = attribute(.codePill, at: charRange.location)
    let background: NSColor? = attribute(.backgroundColor, at: charRange.location)
    guard shape == nil || background != color else { return }

    super.fillBackgroundRectArray(
      rectArray,
      count: rectCount,
      forCharacterRange: charRange,
      color: color
    )
  }

  /// Draws the whole pill around the character at `index`, with one part for each line.
  private func drawPill(
    _ shape: CodePill,
    at index: Int,
    origin: CGPoint,
    in textContainer: NSTextContainer
  ) {
    guard let textStorage else { return }

    var range = NSRange()
    textStorage.attribute(
      .codePill,
      at: index,
      longestEffectiveRange: &range,
      in: textStorage.fullRange
    )
    let background: NSColor? = attribute(.backgroundColor, at: range.location)
    let font: NSFont? = attribute(.font, at: range.location)
    guard let background, let font else { return }

    let path = NSBezierPath()
    enumerateEnclosingRects(
      forGlyphRange: glyphRange(forCharacterRange: range, actualCharacterRange: nil),
      withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
      in: textContainer
    ) { rect, _ in
      let pill = self.pillRect(around: rect, font: font, shape: shape, in: textContainer)
        .offsetBy(dx: origin.x, dy: origin.y)
      path.append(
        NSBezierPath(roundedRect: pill, xRadius: shape.cornerRadius, yRadius: shape.cornerRadius)
      )
    }

    NSGraphicsContext.saveGraphicsState()
    if let appearance = appearance(at: range.location) {
      NSGraphicsContext.current?.cgContext.setAlpha(appearance.opacity)
      path.transform(using: AffineTransform(translationByX: 0, byY: appearance.offsetY))
    }
    background.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
  }

  /// A pill from a bit above the capital letters to a bit below the baseline.
  private func pillRect(
    around rect: CGRect,
    font: NSFont,
    shape: CodePill,
    in textContainer: NSTextContainer
  ) -> CGRect {
    let point = CGPoint(x: rect.midX, y: rect.midY)
    let glyph = glyphIndex(for: point, in: textContainer)
    let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
    let baseline = line.minY + location(forGlyphAt: glyph).y

    // When code wraps, `rect` goes to the end of the line. The pill stops at the text.
    let usedLine = lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
    let maxX = min(rect.maxX, usedLine.maxX)

    return CGRect(
      x: rect.minX,
      y: baseline - font.capHeight - shape.verticalPadding,
      width: maxX - rect.minX,
      height: font.capHeight + shape.verticalPadding * 2
    )
  }

  // MARK: Streaming

  private func appearance(at index: Int) -> MarkdownStreaming.Appearance? {
    let arrival = arrivals.first { NSLocationInRange(index, $0.range) }
    return arrival?.appearance(at: CACurrentMediaTime())
  }

  override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
    let now = CACurrentMediaTime()
    var start = glyphsToShow.location

    for arrival in arrivals {
      guard let appearance = arrival.appearance(at: now) else { continue }

      let glyphs = glyphRange(forCharacterRange: arrival.range, actualCharacterRange: nil)
      let shown = NSIntersectionRange(glyphs, glyphsToShow)
      guard shown.length > 0, shown.location >= start else { continue }

      let before = NSRange(location: start, length: shown.location - start)
      super.drawGlyphs(forGlyphRange: before, at: origin)
      drawGlyphs(shown, as: appearance, at: origin)
      start = NSMaxRange(shown)
    }

    let rest = NSRange(location: start, length: NSMaxRange(glyphsToShow) - start)
    super.drawGlyphs(forGlyphRange: rest, at: origin)
  }

  private func drawGlyphs(
    _ glyphs: NSRange,
    as appearance: MarkdownStreaming.Appearance,
    at origin: CGPoint
  ) {
    guard let textStorage, let context = NSGraphicsContext.current?.cgContext else { return }

    let origin = CGPoint(x: origin.x, y: origin.y + appearance.offsetY)
    let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)

    // Each run has one color, and so does its blur.
    textStorage.enumerateAttributes(in: characters) { attributes, range, _ in
      let run = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
      let color = attributes[.foregroundColor] as? NSColor ?? .textColor
      let font = attributes[.font] as? NSFont
      let isPicture = attributes[.attachment] != nil || font?.drawsInColor == true

      context.saveGState()
      if appearance.blur > 0.1, !isPicture {
        drawBlurred(run, color: color, appearance: appearance, at: origin, in: context)
      } else {
        // Attachments set their own opacity, so it goes on a layer around them.
        context.setAlpha(appearance.opacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        super.drawGlyphs(forGlyphRange: run, at: origin)
        context.endTransparencyLayer()
      }
      context.restoreGState()
    }
  }

  /// Draws only the shadow of the text, with the text itself far outside. That is much
  /// faster than an image filter. It needs a bitmap, because a view skips text that is
  /// outside of it, together with its shadow.
  private func drawBlurred(
    _ glyphs: NSRange,
    color: NSColor,
    appearance: MarkdownStreaming.Appearance,
    at origin: CGPoint,
    in context: CGContext
  ) {
    guard let textContainer = textContainers.first else { return }

    let area = boundingRect(forGlyphRange: glyphs, in: textContainer)
      .offsetBy(dx: origin.x, dy: origin.y)
      .insetBy(dx: -3 * appearance.blur, dy: -3 * appearance.blur)
      .integral
    let scale = max(1, abs(context.convertToDeviceSpace(CGSize(width: 1, height: 0)).width))
    let bitmap = CGContext(
      data: nil,
      width: Int(area.width * scale),
      height: Int(area.height * scale),
      bitsPerComponent: 8,
      bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        | CGBitmapInfo.byteOrder32Little.rawValue
    )
    guard let bitmap else { return }

    // Flipped, like the view.
    bitmap.translateBy(x: 0, y: area.height * scale)
    bitmap.scaleBy(x: scale, y: -scale)
    bitmap.translateBy(x: -area.minX, y: -area.minY)

    // Shadows ignore the scale of the context.
    let distance = area.width + 100
    bitmap.setShadow(
      offset: CGSize(width: distance * scale, height: 0),
      blur: appearance.blur * 2 * scale,
      color: color.cgColor
    )

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
    super.drawGlyphs(
      forGlyphRange: glyphs,
      at: CGPoint(x: origin.x - distance, y: origin.y)
    )
    NSGraphicsContext.restoreGraphicsState()

    guard let image = bitmap.makeImage() else { return }
    context.setAlpha(appearance.opacity)
    context.translateBy(x: area.minX, y: area.maxY)
    context.scaleBy(x: 1, y: -1)
    context.draw(image, in: CGRect(origin: .zero, size: area.size))
  }

  private func attribute<Value>(_ key: NSAttributedString.Key, at index: Int) -> Value? {
    guard let textStorage, index < textStorage.length else { return nil }
    return textStorage.attribute(key, at: index, effectiveRange: nil) as? Value
  }
}
