import AppKit
import Screens
import SwiftUI

@MainActor
final class SettingsWindow {
  private let console: Console
  private var window: NSWindow?

  init(console: Console) { self.console = console }

  func show() {
    let window = window ?? make()
    self.window = window
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func make() -> NSWindow {
    let window = NSWindow(
      contentViewController: NSHostingController(rootView: Content(console: console)))
    window.title = "Mic Out"
    window.styleMask = [.titled, .closable]
    window.isReleasedWhenClosed = false
    window.center()
    return window
  }

  private struct Content: View {
    let console: Console
    var body: some View {
      SettingsView(
        state: console.state,
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
          ?? "–",
        send: console.send)
    }
  }
}
