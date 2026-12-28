import AppKit
import SwiftUI
import Testing

/// A view in a window that is never shown.
@MainActor
struct Offscreen {
  /// Controls turn grey in a window that isn't the active one, and ours can't be.
  private final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
  }

  private let window: NSWindow
  let host: NSView

  init(_ view: some View, language: String = "en", isDark: Bool = false) {
    // The same pictures on every Mac, whatever its accent colour. 4 is blue.
    UserDefaults.standard.setVolatileDomain(
      ["AppleAccentColor": 4], forName: UserDefaults.argumentDomain)
    let host = NSHostingView(
      rootView: view.environment(\.locale, Locale(identifier: language))
        .environment(\.appearsActive, true)
        .background(Color(nsColor: .windowBackgroundColor)))
    window = ActiveWindow(
      contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    window.contentView = host
    window.setContentSize(host.fittingSize)
    host.layoutSubtreeIfNeeded()
    // Only tells the controls that they are in the active window. Nothing is shown.
    window.becomeKey()
    self.host = host
    settle()
  }

  /// Controls and scroll views settle on the next turns of the run loop.
  func settle() { RunLoop.main.run(until: .now + 0.1) }

  func picture() throws -> NSBitmapImageRep {
    coverSearchFields(in: host)
    let size = host.bounds.size
    let image = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    // Two pixels per point, as on a Retina screen.
    image.size = size
    host.cacheDisplay(in: host.bounds, to: image)
    return image
  }

  /// Here, unlike on screen, a search field draws its text itself under the label that already shows it.
  private func coverSearchFields(in view: NSView) {
    guard view is NSSearchField else { return view.subviews.forEach(coverSearchFields) }
    view.layer?.cornerRadius = view.bounds.height / 2
    view.layer?.masksToBounds = true
    let cover = NSBox(frame: view.bounds)
    cover.boxType = .custom
    cover.isTransparent = false
    cover.borderWidth = 0
    cover.fillColor = .textBackgroundColor
    view.addSubview(cover, positioned: .below, relativeTo: nil)
  }
}
