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
  /// New text that is still appearing, in the order of the text. It has its own layers.
  var arrivals: [Arrival] = []
  private var drawnArrival: Arrival?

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
    drawPills(forGlyphRange: glyphsToShow, at: origin)
    super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
  }

  private func drawPills(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
    if let textStorage, let textContainer = textContainers.first {
      let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
      textStorage.enumerateAttribute(.codePill, in: characters) { shape, range, _ in
        guard let shape = shape as? CodePill else { return }
        drawPill(shape, at: range.location, origin: origin, in: textContainer)
      }
    }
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
    // A pill draws once, together with its first letter.
    guard arrival(at: range.location) === drawnArrival else { return }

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

    background.setFill()
    path.fill()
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

  private func arrival(at index: Int) -> Arrival? {
    arrivals.first { NSLocationInRange(index, $0.range) }
  }

  /// Draws only the text of `arrival`.
  func draw(_ arrival: Arrival, at origin: CGPoint) {
    drawnArrival = arrival
    defer { drawnArrival = nil }

    let glyphs = glyphRange(forCharacterRange: arrival.range, actualCharacterRange: nil)
    drawPills(forGlyphRange: glyphs, at: origin)
    super.drawGlyphs(forGlyphRange: glyphs, at: origin)
  }

  /// Draws everything but the arrivals.
  override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
    var start = glyphsToShow.location

    for arrival in arrivals {
      let glyphs = glyphRange(forCharacterRange: arrival.range, actualCharacterRange: nil)
      let hidden = NSIntersectionRange(glyphs, glyphsToShow)
      guard hidden.length > 0 else { continue }

      if hidden.location > start {
        let before = NSRange(location: start, length: hidden.location - start)
        super.drawGlyphs(forGlyphRange: before, at: origin)
      }
      start = max(start, NSMaxRange(hidden))
    }

    let rest = NSRange(location: start, length: NSMaxRange(glyphsToShow) - start)
    super.drawGlyphs(forGlyphRange: rest, at: origin)
  }

  private func attribute<Value>(_ key: NSAttributedString.Key, at index: Int) -> Value? {
    guard let textStorage, index < textStorage.length else { return nil }
    return textStorage.attribute(key, at: index, effectiveRange: nil) as? Value
  }
}
