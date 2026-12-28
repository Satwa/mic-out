import Core
import KeyboardShortcuts
import SwiftUI

/// The little that has no place in the panel.
public struct SettingsView: View {
  private let state: PanelState
  private let version: String
  private let send: (PanelAction) -> Void

  public init(state: PanelState, version: String, send: @escaping (PanelAction) -> Void) {
    (self.state, self.version, self.send) = (state, version, send)
  }

  public var body: some View {
    Form {
      Toggle(
        isOn: Binding(get: { state.opensAtLogin }, set: { send(.setOpensAtLogin($0)) })
      ) {
        Text(ours: "Open at login")
      }
      KeyboardShortcuts.Recorder(for: .killSwitch) {
        Text(ours: "Kill switch")
        Text(ours: "Works from any app")
      }
      // The field is AppKit's and doesn't know the text beside it.
      .accessibilityLabel(Text(ours: "Kill switch"))
      LabeledContent {
        Text(verbatim: version)
      } label: {
        Text(ours: "Version")
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .frame(width: 400)
    .fixedSize()
  }
}
