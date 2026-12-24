import SwiftUI

/// How new text appears at the end of `MarkdownText` while it streams in.
///
/// Only the drawing changes. The text takes its place at once, so lines don't move.
public struct MarkdownStreaming: Sendable {
  /// How a piece of new text looks at one moment.
  public struct Appearance: Sendable {
    public var opacity: Double
    public var offsetY: CGFloat

    /// The blur radius of letters. Emoji, icons, formulas, and images don't blur.
    public var blur: CGFloat

    public init(opacity: Double = 1, offsetY: CGFloat = 0, blur: CGFloat = 0) {
      self.opacity = opacity
      self.offsetY = offsetY
      self.blur = blur
    }
  }

  var duration: TimeInterval
  var appearance: @Sendable (Double) -> Appearance

  /// `appearance` gets the progress of a piece of text, from 0 to 1.
  public init(
    duration: TimeInterval,
    appearance: @escaping @Sendable (Double) -> Appearance
  ) {
    self.duration = duration
    self.appearance = appearance
  }

  public static func fade(duration: TimeInterval = 0.3) -> MarkdownStreaming {
    MarkdownStreaming(duration: duration) { progress in
      Appearance(opacity: easeOut(progress))
    }
  }

  public static func blur(
    duration: TimeInterval = 0.35,
    radius: CGFloat = 4
  ) -> MarkdownStreaming {
    MarkdownStreaming(duration: duration) { progress in
      let progress = easeOut(progress)
      return Appearance(opacity: progress, blur: radius * (1 - progress))
    }
  }

  private static func easeOut(_ progress: Double) -> Double {
    1 - (1 - progress) * (1 - progress)
  }
}

extension View {
  /// Animates the text that streams in. Set it only while the text streams. Without it,
  /// new text just appears.
  ///
  /// Code blocks, tables, and quotes appear once, as a whole. The animation is off when
  /// the user reduces motion.
  ///
  /// ```swift
  /// MarkdownText(text)
  ///   .markdownStreaming(isStreaming ? .blur() : nil)
  /// ```
  nonisolated public func markdownStreaming(_ streaming: MarkdownStreaming?) -> some View {
    environment(\.markdownStreaming, streaming)
  }
}

extension EnvironmentValues {
  @Entry var markdownStreaming: MarkdownStreaming? = nil
}
