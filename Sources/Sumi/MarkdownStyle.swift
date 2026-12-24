import SwiftUI

/// How `MarkdownText` looks. The defaults look like the Codex app, so most apps change
/// only a few values:
///
/// ```swift
/// MarkdownText(text)
///   .markdownStyle { style in
///     style.link.color = .blue
///     style.codeBlock.theme = CodeTheme(light: "github", dark: "github-dark")
///   }
/// ```
public struct MarkdownStyle: Equatable, Sendable {
  /// The body font. Without one, the text uses the font of the environment.
  public var font: Font?
  public var textColor: Color = .primary
  public var lineSpacing: CGFloat = 6

  /// Extra space after every letter, for looser or tighter text. Code keeps its own.
  public var letterSpacing: CGFloat = 0

  /// The space between blocks: paragraphs, lists, code blocks, and so on.
  public var blockSpacing: CGFloat = 14

  /// Where relative links and images start from.
  public var baseURL: URL?

  public var headings = Headings()
  public var link = Link()
  public var inlineCode = InlineCode()
  public var codeBlock = CodeBlock()
  public var table = Table()
  public var quote = Quote()
  public var list = List()
  public var math = Math()

  public init() {}

  /// A level without a font gets the body font, bigger and semibold.
  public struct Headings: Equatable, Sendable {
    public var h1: Font?
    public var h2: Font?
    public var h3: Font?
    public var h4: Font?
    public var h5: Font?
    public var h6: Font?
  }

  public struct Link: Equatable, Sendable {
    public var color: Color = .accentColor

    /// Underlines every link. Otherwise only the link under the pointer gets one.
    public var isUnderlined = false

    /// Without one, links are as heavy as the text around them. Links in heavier text,
    /// like headings, keep the weight of that text.
    public var weight: Font.Weight?

    /// Extra space around an icon from `markdownLinkStyle`.
    public var spaceBeforeIcon: CGFloat = 1.5
    public var spaceAfterIcon: CGFloat = 5.5
  }

  public struct InlineCode: Equatable, Sendable {
    /// The font in body text. In bigger text, like headings, the code grows too. Without
    /// one, inline code uses a monospaced font a bit smaller than the body.
    public var font: Font?
    public var color: Color = .primary
    public var background = Color(nsColor: .markdownCodeBackground)
    public var cornerRadius: CGFloat = 6

    /// The space between the code and the left and right edges of its background.
    public var horizontalPadding: CGFloat = 6.5

    /// The space above the capital letters and below the baseline.
    public var verticalPadding: CGFloat = 4.6
  }

  public struct CodeBlock: Equatable, Sendable {
    /// Without one, code blocks use a monospaced font a bit smaller than the body.
    public var font: Font?
    public var background = Color(nsColor: .markdownCodeBackground)
    public var theme = CodeTheme.standard
  }

  public struct Table: Equatable, Sendable {
    /// Without one, cells use the body font.
    public var font: Font?

    /// Without one, the header uses the body font in semibold.
    public var headerFont: Font?

    /// Lines between rows. The line under the header is always there.
    public var showsRowLines = true
  }

  public struct Quote: Equatable, Sendable {
    /// Without one, quotes use the body font.
    public var font: Font?
    public var barColor = Color(nsColor: .quaternaryLabelColor)
  }

  public struct List: Equatable, Sendable {
    /// The space before the bullet or number. Nested lists start at the text of the item
    /// around them.
    public var indent: CGFloat = 8

    /// The space from the start of the bullet or number to the text.
    public var markerWidth: CGFloat = 16

    /// The space between items, on top of the line spacing.
    public var itemSpacing: CGFloat = 3
    public var bulletSize: CGFloat = 5
  }

  public struct Math: Equatable, Sendable {
    /// Draws LaTeX in `$`, `$$`, `\(`, and `\[` as formulas.
    public var isEnabled = true
  }
}

/// The colors of code, as highlight.js theme names, like "github" and "github-dark".
public struct CodeTheme: Equatable, Sendable {
  public var light: String
  public var dark: String

  public init(light: String, dark: String) {
    self.light = light
    self.dark = dark
  }

  public static let standard = CodeTheme(light: "xcode", dark: "xcode-dark")
}

extension EnvironmentValues {
  @Entry var markdownStyle = MarkdownStyle()
}
