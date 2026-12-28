import AppKit
import Audio
import Core
import KeyboardShortcuts
import Memory
import Screens

@MainActor
public final class MicOutApp: NSObject, NSApplicationDelegate {
  private lazy var console = Console(
    permission: SystemPermission(), devices: SystemDeviceList(), player: RoutePlayer(),
    memory: DefaultsMemory(defaults: .standard), login: SystemLoginItem()
  ) { [weak self] in self?.perform($0) }
  private lazy var statusItem = StatusItem(console: console)
  private lazy var settings = SettingsWindow(console: console)

  public static func main() {
    let app = NSApplication.shared
    let delegate = MicOutApp()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.mainMenu = shortcutsMenu(texts: .module)
    // The app doesn't keep its delegate.
    withExtendedLifetime(delegate) { app.run() }
  }

  public func applicationDidFinishLaunching(_ notification: Notification) {
    let statusItem = statusItem
    KeyboardShortcuts.onKeyDown(for: .killSwitch) { [console] in console.send(.toggleKillSwitch) }
    // Otherwise nothing shows that the app has opened. The icon needs a moment to find its place.
    if console.state.access == .notAsked {
      Task {
        try? await Task.sleep(for: .milliseconds(300))
        statusItem.open()
      }
    }
  }

  /// The user may be back from System Settings, with the app's settings still open.
  public func applicationDidBecomeActive(_ notification: Notification) { console.refresh() }

  /// Opening it again is how to find it when the menu bar is too full to show the icon.
  public func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows: Bool
  ) -> Bool {
    statusItem.open()
    return false
  }

  public func applicationShouldTerminate(
    _ sender: NSApplication
  ) -> NSApplication.TerminateReply {
    // Quitting at once would cut the sound with a click.
    Task {
      await console.close(within: .seconds(1))
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }

  private func perform(_ action: PanelAction) {
    switch action {
    case .openSettings:
      statusItem.close()
      settings.show()
    case .openPrivacySettings:
      statusItem.close()
      let page = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
      if let url = URL(string: page) { NSWorkspace.shared.open(url) }
    case .quit: NSApp.terminate(nil)
    default: break
    }
  }

  /// Never seen, as the app has no menu bar of its own, but its shortcuts work in the settings. Their names show up there
  /// when the user picks one of them for the kill switch.
  static func shortcutsMenu(texts: Bundle) -> NSMenu {
    let actions = NSMenu()
    actions.addItem(
      withTitle: String(localized: "Close", bundle: texts),
      action: #selector(NSWindow.performClose), keyEquivalent: "w")
    actions.addItem(
      withTitle: String(localized: "Quit", bundle: texts),
      action: #selector(NSApplication.terminate), keyEquivalent: "q")
    let menu = NSMenu()
    menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = actions
    return menu
  }
}
