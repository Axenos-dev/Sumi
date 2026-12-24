import AppKit
import SwiftUI

typealias TextAttributes = [NSAttributedString.Key: Any]

extension NSAttributedString {
  var fullRange: NSRange {
    NSRange(location: 0, length: length)
  }

  func font(at index: Int) -> NSFont? {
    guard index < length else { return nil }
    return attribute(.font, at: index, effectiveRange: nil) as? NSFont
  }
}

extension Character {
  /// Drawn in color. FE0F asks for that, like the one in ✔️.
  var isEmoji: Bool {
    unicodeScalars.contains { $0.properties.isEmojiPresentation || $0 == "\u{FE0F}" }
  }
}

extension NSFont {
  /// An emoji font.
  var drawsInColor: Bool {
    CTFontGetSymbolicTraits(self).contains(.traitColorGlyphs)
  }

  func adding(_ trait: NSFontDescriptor.SymbolicTraits) -> NSFont {
    let traits = fontDescriptor.symbolicTraits.union(trait)
    let descriptor = fontDescriptor.withSymbolicTraits(traits)
    return NSFont(descriptor: descriptor, size: pointSize) ?? self
  }

  /// The same family at another size and weight.
  func with(size: CGFloat, weight: NSFont.Weight) -> NSFont {
    let traits = [NSFontDescriptor.TraitKey.weight: weight]
    let descriptor = fontDescriptor.addingAttributes([.traits: traits])
    return NSFont(descriptor: descriptor, size: size) ?? self
  }

  /// The same font, but at least as heavy as `weight`.
  func atLeast(_ weight: NSFont.Weight) -> NSFont {
    let traits = fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
    let currentWeight = traits?[.weight] as? CGFloat ?? 0
    guard currentWeight < weight.rawValue else { return self }

    let font = with(size: pointSize, weight: weight)
    let isItalic = fontDescriptor.symbolicTraits.contains(.italic)
    return isItalic ? font.adding(.italic) : font
  }
}

extension NSFont.Weight {
  init(_ weight: Font.Weight) {
    switch weight {
    case .ultraLight: self = .ultraLight
    case .thin: self = .thin
    case .light: self = .light
    case .medium: self = .medium
    case .semibold: self = .semibold
    case .bold: self = .bold
    case .heavy: self = .heavy
    case .black: self = .black
    default: self = .regular
    }
  }
}

extension NSTrackingArea {
  /// Follows the pointer over the visible part of `owner`, for hover effects.
  static func hover(owner: NSView) -> NSTrackingArea {
    NSTrackingArea(
      rect: .zero,
      options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
      owner: owner
    )
  }
}

extension NSColor {
  /// The gray behind inline code and code blocks.
  static let markdownCodeBackground = NSColor(name: nil) { appearance in
    let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    return isDark ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 0, alpha: 0.06)
  }
}
