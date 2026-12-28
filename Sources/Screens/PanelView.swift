import Core
import SwiftUI

/// What opens from the menu bar. It has no background: the window that holds it brings the system's material.
public struct PanelView: View {
  static let width: CGFloat = 340
  /// About six microphones, half of them on. More would not fit under the menu bar of a small MacBook.
  static let maxListHeight: CGFloat = 540

  private let state: PanelState
  private let send: (PanelAction) -> Void

  public init(state: PanelState, send: @escaping (PanelAction) -> Void) {
    (self.state, self.send) = (state, send)
  }

  public var body: some View {
    VStack(spacing: 10) {
      header
      content
      footer
    }
    .padding(12)
    .frame(width: Self.width)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var header: some View {
    HStack(spacing: 8) {
      Text(verbatim: "Mic Out").font(.headline).accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      if state.access == .allowed {
        systemOutput
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
    }
    .padding(.horizontal, 4)
  }

  private var systemOutput: Text {
    let output = state.mixer.outputs.first { $0.id == state.mixer.systemOutput }
    guard let output else { return Text(ours: "No sound output") }
    return Text(ours: "System output: \(output.name)")
  }

  @ViewBuilder private var content: some View {
    switch state.access {
    case .notAsked:
      Notice(
        icon: "mic", title: Text(ours: "Mic Out needs your microphones"),
        message: Text(ours: "It plays them on this Mac. Nothing is recorded.")
      ) {
        Button {
          send(.askForMicrophones)
        } label: {
          Text(ours: "Continue")
        }
      }
    case .refused:
      Notice(
        icon: "mic.slash", title: Text(ours: "Mic Out can’t use your microphones"),
        message: Text(ours: "Allow it in System Settings, under Privacy & Security.")
      ) {
        Button {
          send(.openPrivacySettings)
        } label: {
          Text(ours: "Open System Settings")
        }
      }
    case .allowed where state.mixer.channels.isEmpty:
      Notice(
        icon: "mic", title: Text(ours: "No microphone"),
        message: Text(ours: "Plug one in and it shows up here.")
      ) {}
    case .allowed:
      KillSwitch(isKilled: state.mixer.isKilled) { send(.toggleKillSwitch) }
      ScrollView {
        VStack(spacing: 8) {
          ForEach(state.mixer.channels) { channel in
            ChannelRow(channel: channel, state: state, send: send)
          }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .frame(maxHeight: Self.maxListHeight)
    }
  }

  private var footer: some View {
    HStack {
      Button {
        send(.openSettings)
      } label: {
        Text(ours: "Settings…")
      }
      .keyboardShortcut(",")
      Spacer()
      Button {
        send(.quit)
      } label: {
        Text(ours: "Quit")
      }
      .keyboardShortcut("q")
    }
    .buttonStyle(.borderless)
    .padding(.horizontal, 4)
  }
}

/// Takes the place of the microphones when there are none to show.
private struct Notice<Action: View>: View {
  let icon: String
  let title: Text
  let message: Text
  @ViewBuilder let action: Action

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 28))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      VStack(spacing: 4) {
        title.font(.headline)
        message.foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      action
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
    }
    .padding(20)
    .frame(maxWidth: .infinity)
    .background(.quinary, in: .rect(cornerRadius: 11))
  }
}
