import AppKit

/// A piece of text that just streamed in. It has its own layer while it appears, so Core
/// Animation can fade it without drawing the text again in every frame. Not a view,
/// because adding one makes AppKit go over all the views in the window.
@MainActor
final class Arrival: NSObject, @MainActor CALayerDelegate {
  /// The layout manager reads this, always on the main thread.
  nonisolated(unsafe) var range: NSRange
  let layer = CALayer()
  let animation: CAAnimation
  private weak var textView: BlockTextView?

  init(range: NSRange, streaming: MarkdownStreaming, textView: BlockTextView) {
    self.range = range
    self.animation = streaming.animation
    self.textView = textView
    super.init()
    layer.delegate = self
  }

  func draw(_ layer: CALayer, in context: CGContext) {
    guard let textView else { return }

    if !layer.contentsAreFlipped() {
      context.translateBy(x: 0, y: layer.bounds.height)
      context.scaleBy(x: 1, y: -1)
    }
    let origin = textView.textContainerOrigin
    let layerOrigin = layer.frame.origin

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    textView.effectiveAppearance.performAsCurrentDrawingAppearance {
      textView.arrivalLayoutManager?.draw(
        self,
        at: CGPoint(x: origin.x - layerOrigin.x, y: origin.y - layerOrigin.y)
      )
    }
    NSGraphicsContext.restoreGraphicsState()
  }

  /// A layer without a view animates each change of its frame by default.
  func action(for layer: CALayer, forKey event: String) -> (any CAAction)? {
    NSNull()
  }
}

/// Animates new text. The layout manager leaves the arrivals out until they are done.
extension BlockTextView {
  /// Call this after the text from `location` on was `oldText`.
  func animateNewText(
    after oldText: String,
    from location: Int,
    streaming: MarkdownStreaming?
  ) {
    guard let textStorage, let layoutManager = arrivalLayoutManager else { return }

    let newText = (textStorage.string as NSString).substring(from: location)
    let kept = zip(oldText.utf16, newText.utf16).prefix { $0 == $1 }.count

    // Finished Markdown gets shorter: `**bold` turns into bold text. What was there
    // before stays as it is, and only text that makes it longer is new.
    let change = newText.utf16.count - oldText.utf16.count
    let shift = min(change, 0)
    let keptEnd = location + kept
    for arrival in layoutManager.arrivals {
      if arrival.range.location >= keptEnd {
        arrival.range.location = max(keptEnd, arrival.range.location + shift)
      }
      arrival.range = NSIntersectionRange(arrival.range, textStorage.fullRange)
      if arrival.range.length == 0 {
        finish(arrival)
      }
    }

    // A view that starts with a lot of text shows an answer that was already there.
    let isOldAnswer = location == 0 && oldText.isEmpty && change > 80
    let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    guard let streaming, streaming.duration > 0, change > 0 else { return }
    guard !isOldAnswer, !reducesMotion else { return }

    // Not inside a letter that has more than one character, like an emoji.
    let start = (textStorage.string as NSString)
      .rangeOfComposedCharacterSequence(at: textStorage.length - change).location
    let range = NSRange(location: start, length: textStorage.length - start)
    show(Arrival(range: range, streaming: streaming, textView: self))
  }

  var arrivalLayoutManager: RoundedBackgroundLayoutManager? {
    layoutManager as? RoundedBackgroundLayoutManager
  }

  private func show(_ arrival: Arrival) {
    wantsLayer = true
    layer?.addSublayer(arrival.layer)
    arrivalLayoutManager?.arrivals.append(arrival)

    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in self?.finish(arrival) }
    arrival.layer.add(arrival.animation, forKey: nil)
    CATransaction.commit()
  }

  /// From now on, the text view draws this text itself.
  private func finish(_ arrival: Arrival) {
    arrivalLayoutManager?.arrivals.removeAll { $0 === arrival }
    arrival.layer.removeFromSuperlayer()
    setNeedsDisplay(arrival.layer.frame)
  }

  /// Puts each arrival exactly over its place in the text.
  func placeArrivals() {
    guard let textStorage, let textContainer else { return }
    guard let layoutManager = arrivalLayoutManager else { return }

    for arrival in layoutManager.arrivals {
      // The rest of a pill can arrive later, but the pill draws with its first letter.
      var pill = NSRange()
      let last = NSMaxRange(arrival.range) - 1
      let hasPill = textStorage.attribute(
        .codePill,
        at: last,
        longestEffectiveRange: &pill,
        in: textStorage.fullRange
      )
      let glyphs = layoutManager.glyphRange(
        forCharacterRange: hasPill == nil ? arrival.range : arrival.range.union(pill),
        actualCharacterRange: nil
      )
      // Without the lines of boxes: a layer as tall as a long table takes much memory.
      var rect = CGRect.null
      layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, line, _ in
        let start = layoutManager.characterIndexForGlyph(at: line.location)
        let value = textStorage.attribute(.attachment, at: start, effectiveRange: nil)
        guard !(value is BoxAttachment) else { return }

        let part = NSIntersectionRange(line, glyphs)
        let partRect = layoutManager.boundingRect(forGlyphRange: part, in: textContainer)
        rect = rect.union(partRect)
      }
      if rect.isNull { rect = .zero }

      // Pills and some letters reach out of their line.
      rect = rect.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
        .insetBy(dx: -12, dy: -12)
      arrival.layer.frame = backingAlignedRect(rect, options: .alignAllEdgesOutward)
      arrival.layer.contentsScale = window?.backingScaleFactor ?? 2
      arrival.layer.setNeedsDisplay()

      // Boxes have views of their own.
      textStorage.enumerateAttribute(.attachment, in: arrival.range) { value, _, _ in
        guard let layer = (value as? BoxAttachment)?.madeView?.layer else { return }

        if layer.animation(forKey: "arrival") == nil {
          layer.add(arrival.animation, forKey: "arrival")
        }
      }
    }
  }
}

extension MarkdownStreaming {
  /// Starts now, also when a layer gets it a bit later.
  fileprivate var animation: CAAnimation {
    let steps = max(Int(duration * 60), 1)
    let states = (0...steps).map { appearance(Double($0) / Double(steps)) }

    let opacity = CAKeyframeAnimation(keyPath: "opacity")
    opacity.values = states.map(\.opacity)
    let offset = CAKeyframeAnimation(keyPath: "transform.translation.y")
    offset.values = states.map(\.offsetY)

    let group = CAAnimationGroup()
    group.animations = [opacity, offset]
    group.duration = duration
    group.beginTime = CACurrentMediaTime()
    return group
  }
}
