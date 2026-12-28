import AppKit
import Core

@testable import Icons

/// A state of the menu bar icon as pixels, for a screen of a given resolution.
@MainActor
struct Drawing {
  let bitmap: NSBitmapImageRep
  private let scale: Int

  init(_ state: MenuBarState, scale: Int) {
    self.scale = scale
    let image = MenuBarIcon.image(for: state)
    bitmap = .canvas(
      width: Int(image.size.width) * scale, height: Int(image.size.height) * scale
    ) { frame in
      image.draw(in: frame)
    }
  }

  /// The opacity of the pixel at a point of the icon, from the top left.
  func alpha(x: Double, y: Double) -> Double {
    alpha(column: Int(x * Double(scale)), row: Int(y * Double(scale)))
  }

  var coverage: Double {
    average { alpha(column: $0, row: $1) }
  }

  func difference(from other: Drawing) -> Double {
    average { abs(alpha(column: $0, row: $1) - other.alpha(column: $0, row: $1)) }
  }

  private func alpha(column: Int, row: Int) -> Double {
    Double(bitmap.colorAt(x: column, y: row)?.alphaComponent ?? 0)
  }

  private func average(_ value: (Int, Int) -> Double) -> Double {
    let (columns, rows) = (bitmap.pixelsWide, bitmap.pixelsHigh)
    let sum = (0..<rows).reduce(0) { sum, row in
      (0..<columns).reduce(sum) { $0 + value($1, row) }
    }
    return sum / Double(columns * rows)
  }
}

extension NSBitmapImageRep {
  static func canvas(width: Int, height: Int, draw: (NSRect) -> Void) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    draw(NSRect(x: 0, y: 0, width: width, height: height))
    return bitmap
  }
}
