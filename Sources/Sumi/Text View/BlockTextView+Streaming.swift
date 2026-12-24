import AppKit

/// A piece of text that just streamed in.
struct Arrival {
  var range: NSRange
  let time: TimeInterval
  let streaming: MarkdownStreaming

  /// `nil` when the animation is over.
  func appearance(at now: TimeInterval) -> MarkdownStreaming.Appearance? {
    let progress = (now - time) / streaming.duration
    return progress < 1 ? streaming.appearance(max(progress, 0)) : nil
  }
}

/// Animates new text. The layout manager draws the arrivals, and a display link redraws
/// their lines until they are done.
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
    layoutManager.arrivals = layoutManager.arrivals.compactMap { arrival in
      var arrival = arrival
      if arrival.range.location >= keptEnd {
        arrival.range.location = max(keptEnd, arrival.range.location + shift)
      }
      arrival.range = NSIntersectionRange(arrival.range, textStorage.fullRange)
      return arrival.range.length > 0 ? arrival : nil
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
    layoutManager.arrivals.append(
      Arrival(range: range, time: CACurrentMediaTime(), streaming: streaming)
    )
    startStreamingLink()
  }

  var arrivalLayoutManager: RoundedBackgroundLayoutManager? {
    layoutManager as? RoundedBackgroundLayoutManager
  }

  func startStreamingLink() {
    guard streamingLink == nil, window != nil else { return }
    guard arrivalLayoutManager?.arrivals.isEmpty == false else { return }

    let link = displayLink(target: self, selector: #selector(redrawArrivals))
    link.add(to: .main, forMode: .common)
    streamingLink = link
  }

  /// The link holds this view, so it must not outlive the time in the window.
  func stopStreamingLink() {
    streamingLink?.invalidate()
    streamingLink = nil
  }

  @objc private func redrawArrivals() {
    guard let layoutManager = arrivalLayoutManager, let textContainer else { return }

    let origin = textContainerOrigin
    for arrival in layoutManager.arrivals {
      let glyphs = layoutManager.glyphRange(
        forCharacterRange: arrival.range,
        actualCharacterRange: nil
      )
      let rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
      setNeedsDisplay(rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -12, dy: -12))
    }

    updateArrivingBoxes()

    let now = CACurrentMediaTime()
    layoutManager.arrivals.removeAll { $0.appearance(at: now) == nil }
    if layoutManager.arrivals.isEmpty {
      stopStreamingLink()
    }
  }

  /// Boxes are views, so they take the opacity themselves.
  func updateArrivingBoxes() {
    guard let textStorage, let layoutManager = arrivalLayoutManager else { return }

    let now = CACurrentMediaTime()
    for arrival in layoutManager.arrivals {
      let opacity = arrival.appearance(at: now)?.opacity ?? 1
      textStorage.enumerateAttribute(.attachment, in: arrival.range) { value, _, _ in
        (value as? BoxAttachment)?.madeView?.alphaValue = opacity
      }
    }
  }
}
