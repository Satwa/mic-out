import AppKit
import Core
import SwiftUI
import Testing

@testable import Screens

/// Draws every state, without showing a window. To write the pictures of the documentation:
/// `RENDER_SCREENS=docs/screens swift test --filter ScreenshotTests`
@MainActor
@Suite(.serialized)
struct ScreenshotTests {
  struct Look: Sendable, CustomTestStringConvertible {
    let language: String
    let isDark: Bool
    var testDescription: String { "\(language)-\(isDark ? "dark" : "light")" }

    static let all = ["en", "fr"].flatMap { language in
      [false, true].map { Look(language: language, isDark: $0) }
    }
  }

  @Test(arguments: PanelScene.all, Look.all)
  func drawsThePanel(_ scene: PanelScene, in look: Look) throws {
    let picture = try draw(PanelView(state: scene.state) { _ in }, as: scene.name, in: look)
    #expect(picture.size.width == PanelView.width)
    #expect(picture.size.height < 760, "too tall for a small MacBook")
  }

  @Test(arguments: Look.all)
  func drawsTheSettings(in look: Look) throws {
    let state = PanelState(opensAtLogin: true)
    _ = try draw(SettingsView(state: state, version: "1.0.0") { _ in }, as: "settings", in: look)
  }

  private func draw(_ view: some View, as name: String, in look: Look) throws -> NSBitmapImageRep {
    let picture = try Offscreen(view, language: look.language, isDark: look.isDark).picture()
    #expect(hasText(picture, isDark: look.isDark), "nothing drawn over the background")

    if let folder = ProcessInfo.processInfo.environment["RENDER_SCREENS"] {
      let url = URL(filePath: folder).appending(path: "\(look.testDescription)/\(name).png")
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try #require(picture.representation(using: .png, properties: [:])).write(to: url)
    }
    return picture
  }

  /// The background and the rows are never this dark on light, or this light on dark.
  private func hasText(_ picture: NSBitmapImageRep, isDark: Bool) -> Bool {
    for y in 0..<picture.pixelsHigh {
      for x in 0..<picture.pixelsWide {
        guard let color = picture.colorAt(x: x, y: y)?.usingColorSpace(.deviceGray) else {
          continue
        }
        if isDark ? color.whiteComponent > 0.8 : color.whiteComponent < 0.25 { return true }
      }
    }
    return false
  }
}
