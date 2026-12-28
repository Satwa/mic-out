import Combine
import KeyboardShortcuts
import SwiftUI

/// The biggest thing in the panel: whoever needs it is in a hurry.
struct KillSwitch: View {
  let isKilled: Bool
  let toggle: () -> Void

  @State private var shortcut = KeyboardShortcuts.Name.killSwitch.shortcut

  var body: some View {
    Button(action: toggle) {
      HStack(spacing: 10) {
        if isKilled {
          Text(ours: "All muted. Bring them back")
        } else {
          Text(ours: "Mute all")
          if let shortcut {
            Text(verbatim: shortcut.description).font(.callout.weight(.medium))
          }
        }
      }
      .font(.title3.bold())
    }
    .buttonStyle(KillSwitchStyle(isKilled: isKilled))
    // The settings can change it while the panel lives on, and the library has no public way to follow it.
    .onReceive(
      NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
        .receive(on: RunLoop.main)
    ) { _ in shortcut = KeyboardShortcuts.Name.killSwitch.shortcut }
  }
}

private struct KillSwitchStyle: ButtonStyle {
  /// Darker than the system's red, for white text to be readable on it.
  private static let red = Color(red: 0.85, green: 0.16, blue: 0.11)

  let isKilled: Bool

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 11)
    configuration.label
      .foregroundStyle(isKilled ? AnyShapeStyle(.primary) : AnyShapeStyle(.white))
      .frame(maxWidth: .infinity, minHeight: 54)
      .background(isKilled ? AnyShapeStyle(.quinary) : AnyShapeStyle(Self.red), in: shape)
      .overlay { if isKilled { shape.strokeBorder(Self.red, lineWidth: 2) } }
      .brightness(configuration.isPressed ? -0.08 : 0)
      .contentShape(.interaction, shape)
      .contentShape(.focusEffect, shape)
  }
}
