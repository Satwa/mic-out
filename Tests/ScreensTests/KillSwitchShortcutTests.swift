import KeyboardShortcuts
import Testing

@testable import Screens

@MainActor
struct KillSwitchShortcutTests {
  @Test func isMOnAnyKeyboard() {
    let shortcut = KeyboardShortcuts.Name.killSwitch.initialShortcut
    #expect(shortcut?.description == "⌃⌥⌘M")
  }
}
