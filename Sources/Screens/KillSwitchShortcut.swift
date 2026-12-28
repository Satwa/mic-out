import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  /// ⌃⌥⌘M until the user picks another one.
  @MainActor public static let killSwitch = Self("killSwitch", initial: .controlOptionCommandM)
}

extension KeyboardShortcuts.Shortcut {
  /// A shortcut is stored as the place of a key, and M isn't at the same place on every keyboard: on a French one,
  /// the American M types a comma.
  @MainActor static var controlOptionCommandM: Self {
    let letters = (0..<50).map {
      Self(carbonKeyCode: $0, carbonModifiers: american.carbonModifiers)
    }
    return letters.first { $0.nsMenuItemKeyEquivalent == "m" } ?? american
  }

  private static var american: Self { Self(.m, modifiers: [.control, .option, .command]) }
}
