import Core
import SwiftUI

/// What the menu lists after "System output".
struct OutputOptions: Equatable {
  struct Option: Hashable {
    let choice: OutputChoice
    let name: String
    let isConnected: Bool
  }

  let devices: [Option]
  let selected: OutputChoice

  init(choice: OutputChoice, outputs: [Output]) {
    let connected = outputs.map {
      Option(choice: .device(id: $0.id, name: $0.name), name: $0.name, isConnected: true)
    }
    guard case .device(let id, let name) = choice else {
      (devices, selected) = (connected, .system)
      return
    }
    // By its identifier alone: its name may have changed since it was chosen.
    if let index = outputs.firstIndex(where: { $0.id == id }) {
      (devices, selected) = (connected, connected[index].choice)
    } else {
      devices = connected + [Option(choice: choice, name: name, isConnected: false)]
      selected = choice
    }
  }
}

struct OutputMenu: View, Equatable {
  private let microphone: String
  private let options: OutputOptions
  private let choose: (OutputChoice) -> Void

  init(channel: Channel, outputs: [Output], choose: @escaping (OutputChoice) -> Void) {
    microphone = channel.microphone.name
    options = OutputOptions(choice: channel.output, outputs: outputs)
    self.choose = choose
  }

  nonisolated static func == (one: Self, other: Self) -> Bool {
    one.microphone == other.microphone && one.options == other.options
  }

  var body: some View {
    HStack(spacing: 8) {
      Text(ours: "Plays in")
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize()
        .accessibilityHidden(true)
      Spacer(minLength: 0)
      Picker(selection: Binding(get: { options.selected }, set: { choose($0) })) {
        Text(ours: "System output").tag(OutputChoice.system)
        Divider()
        ForEach(options.devices, id: \.self) { option in
          (option.isConnected ? Text(option.name) : Text(ours: "\(option.name) (unplugged)"))
            .tag(option.choice)
        }
      } label: {
        Text(ours: "Output of \(microphone)")
      }
      .pickerStyle(.menu)
      .labelsHidden()
      .controlSize(.small)
    }
  }
}
