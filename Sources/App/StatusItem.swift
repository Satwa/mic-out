import AppKit
import Core
import Icons
import Observation
import Screens
import SwiftUI

/// The icon in the menu bar, and the panel under it.
///
/// AppKit rather than `MenuBarExtra`, which can't tell an Option-click from another.
@MainActor
final class StatusItem: NSObject, NSPopoverDelegate {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let popover = NSPopover()
  private let console: Console
  private var drawing: Task<Void, Never>?

  init(console: Console) {
    self.console = console
    super.init()
    popover.behavior = .transient
    popover.delegate = self
    // macOS then keeps it where the user drags it.
    item.autosaveName = "MicOut"
    item.button?.target = self
    item.button?.action = #selector(click)
    item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    drawing = Task { [weak self, console] in
      var shown: MenuBarState?
      // Levels change the state many times a second, and the icon hardly ever.
      for await state in Observations({ console.state.menuBar }) where state != shown {
        shown = state
        self?.item.button?.image = MenuBarIcon.image(for: state)
      }
    }
  }

  isolated deinit { drawing?.cancel() }

  @objc private func click() {
    if Self.isKillSwitch(NSApp.currentEvent) {
      console.send(.toggleKillSwitch)
    } else if popover.isShown {
      close()
    } else {
      open()
    }
  }

  /// VoiceOver presses the icon without any click, and the last event can then be an older one.
  static func isKillSwitch(_ event: NSEvent?) -> Bool {
    guard let event, [.leftMouseDown, .rightMouseDown].contains(event.type) else { return false }
    return event.modifierFlags.contains(.option)
  }

  func open() {
    guard let button = item.button, !popover.isShown else { return }
    console.refresh()
    let content = NSHostingController(rootView: Panel(console: console))
    content.sizingOptions = .preferredContentSize
    popover.contentViewController = content
    // Without this, the panel gets no keys, and a click in another app doesn't close it.
    NSApp.activate()
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    popover.contentViewController?.view.window?.makeKey()
  }

  func close() { popover.performClose(nil) }

  /// A closed panel would still be drawn at each level.
  func popoverDidClose(_ notification: Notification) {
    // Said at the end of the animation, when the user may have opened it again.
    if !popover.isShown { popover.contentViewController = nil }
  }
}

private struct Panel: View {
  let console: Console
  var body: some View { PanelView(state: console.state, send: console.send) }
}
