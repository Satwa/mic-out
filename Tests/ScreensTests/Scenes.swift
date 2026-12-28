import Core
import Fakes
import Testing

@testable import Screens

/// Every state of the panel, on made-up devices.
struct PanelScene: Sendable, CustomTestStringConvertible {
  let name: String
  let state: PanelState

  var testDescription: String { name }

  static let all = [
    PanelScene(name: "not-asked", state: PanelState()),
    PanelScene(name: "refused", state: PanelState(access: .refused)),
    PanelScene(name: "no-microphone", state: panel([])),
    PanelScene(name: "live", state: live),
    PanelScene(name: "all-muted", state: muted),
    PanelScene(name: "all-off", state: panel(others)),
    PanelScene(
      name: "may-howl",
      state: panel([
        Channel(.mac, isOn: true), Channel(.loopback, isOn: true, output: .airPods),
      ])),
    PanelScene(
      name: "late",
      state: panel([
        Channel(.usb, isOn: true, output: .airPods), Channel(.mac),
      ])),
    PanelScene(
      name: "bluetooth-quality", state: panel([Channel(.airPods, isOn: true, output: .airPods)])),
    PanelScene(name: "cannot-open", state: cannotOpen),
    PanelScene(
      name: "unplugged",
      state: panel([
        Channel(.usb, isConnected: false, isOn: true), Channel(.iPhone, isConnected: false),
        Channel(.mac),
      ])),
    PanelScene(
      name: "output-unplugged",
      state: panel([
        Channel(.usb, isOn: true, output: .device(id: "gone", name: "Studio Monitors"))
      ])),
    PanelScene(name: "no-output", state: panel([Channel(.usb, isOn: true)], outputs: [])),
    PanelScene(name: "crowd", state: crowd),
  ]

  static let live = panel([Channel(.usb, isOn: true)] + others)

  private static let others = [
    Channel(.mac, volume: 0.4), Channel(.airPods), Channel(.iPhone),
  ]
  private static let muted: PanelState = {
    var state = live
    state.mixer.isKilled = true
    return state
  }()
  private static let cannotOpen: PanelState = {
    var state = panel([Channel(.usb, isOn: true), Channel(.mac)])
    state.playback[Microphone.usb.id] = .failed
    state.levels = [:]
    return state
  }()
  /// Long names, and more than the panel can show at once.
  private static let crowd: PanelState = {
    let long = Microphone(
      id: "long", name: "Extraordinarily Long USB Conference Microphone", kind: .usb)
    let output = OutputChoice.device(
      id: "long", name: "Extraordinarily Long Meeting Room Speakers")
    return panel(
      [
        Channel(long, isOn: true, volume: 1, output: output),
        Channel(.usb, isOn: true, volume: 0.6), Channel(.mac, isOn: true, volume: 0),
      ]
        + (1...5).map {
          Channel(Microphone(id: "\($0)", name: "Spare microphone \($0)", kind: .other))
        })
  }()

  private static func panel(
    _ channels: [Channel], outputs: [Output] = Devices.sample.outputs
  ) -> PanelState {
    let mixer = Mixer(
      channels: channels, outputs: outputs, systemOutput: outputs.first?.id, isKilled: false)
    return PanelState(
      access: .allowed, mixer: mixer,
      playback: Dictionary(
        uniqueKeysWithValues: mixer.playing.map {
          ($0.microphone, .playing(delay: $0.output == Output.airPods.id ? 0.166 : 0.023))
        }),
      levels: Dictionary(
        uniqueKeysWithValues: mixer.playing.map { ($0.microphone, 0.2 * $0.gain) }))
  }
}

extension OutputChoice {
  static let airPods = Self.device(id: Output.airPods.id, name: Output.airPods.name)
}
