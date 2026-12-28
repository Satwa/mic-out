import AppKit
import Core

/// What the menu bar shows: the state must be readable by shape alone, since macOS picks the color.
public enum MenuBarIcon {
  /// Wide enough for the waves on both sides: the microphone stays at the same place in every state.
  static let size = NSSize(width: 22, height: 18)

  public static func image(for state: MenuBarState) -> NSImage {
    image(for: state, languages: Bundle.main.preferredLocalizations)
  }

  static func image(for state: MenuBarState, languages: [String]) -> NSImage {
    // A handler instead of a bitmap: AppKit calls it again for the resolution of each screen.
    let image = NSImage(size: size, flipped: true) { _ in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      draw(state, in: context)
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = description(of: state, languages: languages)
    return image
  }

  /// Here and not in a string catalog: four sentences don't justify a resource bundle for this target.
  private static func description(of state: MenuBarState, languages: [String]) -> String {
    let isFrench = languages.first?.hasPrefix("fr") == true
    return switch state {
    case .idle: isFrench ? "Mic Out, aucun micro en cours" : "Mic Out, no microphone playing"
    case .live: isFrench ? "Mic Out, micro en cours" : "Mic Out, microphone playing"
    case .muted: isFrench ? "Mic Out, tout est coupé" : "Mic Out, everything is muted"
    case .needsAttention: isFrench ? "Mic Out, action requise" : "Mic Out, needs attention"
    }
  }
}

// The proportions of Apple's own microphone symbol, a little bolder because this one is drawn smaller.
extension MenuBarIcon {
  private static let line = 1.35
  private static let middle = size.width / 2

  private static func draw(_ state: MenuBarState, in context: CGContext) {
    context.setLineWidth(line)
    context.setLineCap(.round)
    // The slash erases what is around it: without a layer, it would also erase the menu bar.
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    defer { context.endTransparencyLayer() }

    drawMicrophone(isFilled: state == .live || state == .muted, in: context)
    switch state {
    case .idle: break
    case .live: drawWaves(in: context)
    case .muted: drawSlash(in: context)
    case .needsAttention: drawExclamationMark(in: context)
    }
  }

  private static func drawMicrophone(isFilled: Bool, in context: CGContext) {
    let capsule = CGRect(x: middle - 3, y: 1, width: 6, height: 10.4)
    if isFilled {
      context.addPath(
        CGPath(roundedRect: capsule, cornerWidth: 3, cornerHeight: 3, transform: nil))
      context.fillPath()
    } else {
      let inner = capsule.insetBy(dx: line / 2, dy: line / 2)
      context.addPath(
        CGPath(
          roundedRect: inner, cornerWidth: inner.width / 2, cornerHeight: inner.width / 2,
          transform: nil))
      context.strokePath()
    }

    let stand = CGPoint(x: middle, y: 8)
    context.move(to: CGPoint(x: middle - 5.25, y: 7.2))
    context.addArc(center: stand, radius: 5.25, startAngle: .pi, endAngle: 0, clockwise: true)
    context.addLine(to: CGPoint(x: middle + 5.25, y: 7.2))
    context.move(to: CGPoint(x: middle, y: 13.25))
    context.addLine(to: CGPoint(x: middle, y: 16.3))
    context.move(to: CGPoint(x: middle - 3.4, y: 16.3))
    context.addLine(to: CGPoint(x: middle + 3.4, y: 16.3))
    context.strokePath()
  }

  private static func drawWaves(in context: CGContext) {
    let center = CGPoint(x: middle, y: 4.6)
    for (radius, spread) in [(7.7, 0.3), (10.2, 0.37)] {
      for side in [0, Double.pi] {
        let (start, end) = (side - spread, side + spread)
        context.move(
          to: CGPoint(x: center.x + radius * cos(start), y: center.y + radius * sin(start)))
        context.addArc(
          center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
      }
    }
    context.strokePath()
  }

  private static func drawSlash(in context: CGContext) {
    let ends = [CGPoint(x: middle - 6.7, y: 1.3), CGPoint(x: middle + 6.7, y: 14.7)]
    context.saveGState()
    context.setBlendMode(.clear)
    context.setLineWidth(line + 2.2)
    context.strokeLineSegments(between: ends)
    context.restoreGState()
    context.strokeLineSegments(between: ends)
  }

  private static func drawExclamationMark(in context: CGContext) {
    let x = middle + 8.8
    context.setLineWidth(2)
    context.strokeLineSegments(between: [CGPoint(x: x, y: 2), CGPoint(x: x, y: 7.5)])
    context.fillEllipse(in: CGRect(x: x - 1.2, y: 10, width: 2.4, height: 2.4))
  }
}
