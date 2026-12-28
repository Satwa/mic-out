import AppKit
import Core
import Testing

/// Where to write, with the sizes of the app icon already exported in `app-icon-<pixels>.png`.
private let folder = ProcessInfo.processInfo.environment["ICON_PREVIEWS"].map { URL(filePath: $0) }

/// Draws the pictures of docs/icons. `docs/icons/preview.sh` runs it, a normal test run skips it.
@MainActor
@Suite(.enabled(if: folder != nil))
struct Previews {
  /// Enlarged pixel by pixel to judge the sharpness, then at real size to judge the weight.
  @Test func `menu bar`() throws {
    let states = MenuBarState.allCases
    let (cell, panel) = (NSSize(width: 208, height: 176), NSSize(width: 832, height: 440))
    let picture = NSBitmapImageRep.canvas(width: Int(panel.width) * 2, height: Int(panel.height)) {
      _ in
      for (side, (ground, ink)) in [
        (NSColor(white: 0.95, alpha: 1), NSColor.black), (NSColor(white: 0.13, alpha: 1), .white),
      ].enumerated() {
        let left = Double(side) * panel.width
        ground.setFill()
        NSRect(origin: NSPoint(x: left, y: 0), size: panel).fill()
        for (column, state) in states.enumerated() {
          let middle = left + (Double(column) + 0.5) * cell.width
          for (row, scale) in [2, 1].enumerated() {
            let bitmap = Drawing(state, scale: scale).bitmap
            draw(
              bitmap, in: ink, enlarged: 8 / scale,
              at: NSPoint(x: middle, y: 88 + (Double(row) + 0.5) * cell.height))
            draw(
              bitmap, in: ink, enlarged: 1,
              at: NSPoint(x: middle + (row == 0 ? 24 : -32), y: 48))
          }
        }
      }
    }
    try write(picture, as: "menu-bar.png")
  }

  @Test func `app icon`() throws {
    let sizes = [512, 128, 32, 16]
    let icons = try sizes.map {
      try #require(NSImage(contentsOf: folder!.appending(path: "app-icon-\($0).png")))
    }
    let picture = NSBitmapImageRep.canvas(width: 1000, height: 592) { frame in
      NSColor(white: 0.95, alpha: 1).setFill()
      frame.fill()
      var left = 40.0
      for (size, icon) in zip(sizes, icons) {
        let size = Double(size)
        icon.draw(in: NSRect(x: left, y: (frame.height - size) / 2, width: size, height: size))
        left += size + 48
      }
    }
    try write(picture, as: "app-icon.png")
  }

  /// Colors a template the way the menu bar does.
  private func draw(_ mask: NSBitmapImageRep, in ink: NSColor, enlarged: Int, at middle: NSPoint) {
    let size = NSSize(width: mask.pixelsWide * enlarged, height: mask.pixelsHigh * enlarged)
    let colored = NSBitmapImageRep.canvas(width: mask.pixelsWide, height: mask.pixelsHigh) {
      mask.draw(in: $0)
      ink.setFill()
      $0.fill(using: .sourceIn)
    }
    NSGraphicsContext.current?.imageInterpolation = .none
    colored.draw(
      in: NSRect(
        origin: NSPoint(x: middle.x - size.width / 2, y: middle.y - size.height / 2), size: size),
      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
  }

  private func write(_ picture: NSBitmapImageRep, as name: String) throws {
    let data = try #require(picture.representation(using: .png, properties: [:]))
    try data.write(to: folder!.appending(path: name))
  }
}
