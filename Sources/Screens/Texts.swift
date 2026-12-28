import Core
import SwiftUI

extension Text {
  /// Without the bundle, SwiftUI would look for our texts in the app and show the English ones.
  init(ours key: LocalizedStringKey) { self.init(key, bundle: .module) }

  init(percentage value: Double) {
    self.init(value, format: .percent.precision(.fractionLength(0)))
  }

  init(_ kind: Microphone.Kind) {
    switch kind {
    case .builtIn: self.init(ours: "Built in")
    case .usb: self.init(ours: "USB")
    case .bluetooth: self.init(ours: "Bluetooth")
    case .iPhone: self.init(ours: "Nearby")
    case .virtual: self.init(ours: "From another app")
    case .other: self.init(ours: "Microphone")
    }
  }

  /// `output` is where the channel plays now.
  init(_ warning: Warning, about channel: Channel, output: Output?) {
    switch warning {
    case .unplugged where channel.isOn:
      self.init(ours: "Unplugged. Comes back on when you plug it in")
    case .unplugged: self.init(ours: "Unplugged")
    case .outputUnplugged(let name): self.init(ours: "Silent until \(name) is back")
    case .noOutput: self.init(ours: "Silent: this Mac has no sound output")
    case .cannotOpen: self.init(ours: "Can’t open it. Try switching it off and on")
    case .mayHowl where channel.microphone.kind == .virtual:
      self.init(ours: "May howl: it can carry this Mac’s own sound")
    case .mayHowl: self.init(ours: "May howl: it hears the speakers")
    case .late(let milliseconds):
      let place = output?.name ?? ""
      self.init(ours: "About \(milliseconds) ms late on \(place)")
    case .lowersBluetoothQuality:
      self.init(ours: "Lowers Bluetooth sound quality, music included")
    }
  }
}
