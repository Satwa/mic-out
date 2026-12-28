import Core
import SwiftUI

/// A microphone, its switch, and its settings once it's on.
struct ChannelRow: View {
  let channel: Channel
  let state: PanelState
  let send: (PanelAction) -> Void

  var body: some View {
    VStack(spacing: 8) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 2) {
          Text(channel.microphone.name)
            .fontWeight(.semibold)
            .lineLimit(1)
            .truncationMode(.middle)
            .help(channel.microphone.name)
            // The switch already says it.
            .accessibilityHidden(true)
          status
        }
        Spacer(minLength: 0)
        Toggle(isOn: Binding(get: { channel.isOn }, set: { send(.setOn(channel.id, $0)) })) {
          Text(channel.microphone.name)
        }
        .toggleStyle(.switch)
        .labelsHidden()
      }
      if channel.isOn {
        VolumeControl(channel: channel, level: state.mixer.isKilled ? 0 : level) {
          send(.setVolume(channel.id, $0))
        }
        // Drawing it again while it's open could close it, and levels redraw the panel many times a second.
        OutputMenu(channel: channel, outputs: state.mixer.outputs) {
          send(.setOutput(channel.id, $0))
        }
        .equatable()
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(.quinary, in: .rect(cornerRadius: 11))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(channel.microphone.name))
  }

  private var level: Float { state.levels[channel.id] ?? 0 }

  @ViewBuilder private var status: some View {
    if let warning = state.warning(for: channel) {
      Label {
        Text(warning, about: channel, output: state.mixer.output(of: channel))
          .fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
      }
      .labelIconToTitleSpacing(4)
      .font(.callout)
      .foregroundStyle(.warning)
    } else {
      (state.mixer.isKilled && channel.isOn ? Text(ours: "Muted") : Text(channel.microphone.kind))
        .font(.callout)
        .foregroundStyle(.secondary)
    }
  }
}

extension ShapeStyle where Self == Color {
  /// The system's orange is too pale for small text on a light panel.
  fileprivate static var warning: Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
          ? NSColor(srgbRed: 1, green: 0.7, blue: 0.48, alpha: 1)
          : NSColor(srgbRed: 0.68, green: 0.25, blue: 0, alpha: 1)
      })
  }
}
