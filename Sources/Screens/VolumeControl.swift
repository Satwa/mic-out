import Core
import SwiftUI

/// The volume while the user moves it. Until they let go, what comes from the app is late and would pull the slider
/// back under their finger.
struct VolumeDrag: Equatable {
  private var dragged: Double?

  mutating func begin(at volume: Double) { dragged = volume }
  mutating func end() { dragged = nil }

  /// The keyboard and VoiceOver change it without any drag.
  mutating func move(to volume: Double) {
    if dragged != nil { dragged = volume }
  }

  func shown(_ stored: Double) -> Double { dragged ?? stored }
}

struct VolumeControl: View {
  let channel: Channel
  let level: Float
  let set: (Double) -> Void

  @State private var drag = VolumeDrag()

  var body: some View {
    Grid(horizontalSpacing: 10, verticalSpacing: 4) {
      GridRow {
        Slider(value: volume) {
          Text(ours: "Volume of \(channel.microphone.name)")
        } onEditingChanged: { isEditing in
          if isEditing { drag.begin(at: channel.volume) } else { drag.end() }
        }
        .labelsHidden()
        .accessibilityValue(percentage)
        percentage
          .font(.callout.monospacedDigit())
          .frame(width: 44, alignment: .trailing)
          .accessibilityHidden(true)
      }
      GridRow {
        LevelMeter(level: level)
      }
    }
  }

  private var volume: Binding<Double> {
    Binding {
      drag.shown(channel.volume)
    } set: {
      drag.move(to: $0)
      set($0)
    }
  }

  private var percentage: Text {
    var shown = channel
    shown.volume = drag.shown(channel.volume)
    return Text(percentage: Double(shown.gain))
  }
}

struct LevelMeter: View {
  /// Quieter than this, there is only the noise of the room.
  private static let floor: Float = -50

  let level: Float
  @Environment(\.accessibilityReduceMotion) private var reducesMotion

  var body: some View {
    let fill = Self.fill(for: level)
    Capsule()
      .fill(.quaternary)
      .overlay(alignment: .leading) {
        GeometryReader { track in
          Rectangle().fill(.green).frame(width: track.size.width * fill)
        }
      }
      .clipShape(.capsule)
      .frame(height: 5)
      .animation(reducesMotion ? nil : .linear(duration: 0.1), value: fill)
      .accessibilityRepresentation {
        Gauge(value: fill) { Text(ours: "Level") }
          .accessibilityValue(Text(percentage: fill))
          .accessibilityAddTraits(.updatesFrequently)
      }
  }

  /// In decibels, as ears hear: a normal voice is around a tenth of the loudest sample and would barely show.
  static func fill(for level: Float) -> Double {
    guard level > 0 else { return 0 }
    let decibels = 20 * log10(level)
    return Double(min(max(1 - decibels / floor, 0), 1))
  }
}
