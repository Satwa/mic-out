import Core
import Fakes
import Testing

@testable import Screens

struct VolumeDragTests {
  @Test func staysUnderTheFingerWhateverTheAppSays() {
    var drag = VolumeDrag()
    #expect(drag.shown(0.5) == 0.5)
    drag.begin(at: 0.5)
    drag.move(to: 0.8)
    #expect(drag.shown(0.5) == 0.8)
    #expect(drag.shown(0.6) == 0.8)
    drag.end()
    #expect(drag.shown(0.8) == 0.8)
    #expect(drag.shown(0.3) == 0.3, "follows the app again")
  }

  @Test func theKeyboardChangesItWithoutADrag() {
    var drag = VolumeDrag()
    drag.move(to: 0.8)
    #expect(drag.shown(0.55) == 0.55)
  }
}

@MainActor
struct LevelMeterTests {
  @Test(arguments: [(0, 0), (0.001, 0), (0.1, 0.6), (1, 1), (3, 1)] as [(Float, Double)])
  func followsDecibels(level: Float, fill: Double) {
    #expect(abs(LevelMeter.fill(for: level) - fill) < 0.001)
  }
}

@MainActor
struct OutputMenuTests {
  private let outputs = Devices.sample.outputs

  @Test func followsTheSystemAtFirst() {
    let options = OutputOptions(choice: .system, outputs: outputs)
    #expect(options.selected == .system)
    #expect(options.devices.map(\.name) == ["MacBook Pro Speakers", "AirPods Pro"])
  }

  @Test func findsARenamedOutput() {
    let options = OutputOptions(
      choice: .device(id: Output.airPods.id, name: "Old name"), outputs: outputs)
    #expect(options.selected == .airPods)
    #expect(options.devices.count == 2)
  }

  @Test func keepsAnUnpluggedChoice() {
    let gone = OutputChoice.device(id: "gone", name: "Studio Monitors")
    let options = OutputOptions(choice: gone, outputs: outputs)
    #expect(options.selected == gone)
    #expect(
      options.devices.last == .init(choice: gone, name: "Studio Monitors", isConnected: false))
  }

  @Test func onlyDrawsAgainForItsOwnChanges() {
    let channel = Channel(.usb, isOn: true)
    var louder = channel
    louder.volume = 1
    var moved = channel
    moved.output = .airPods
    let menu = OutputMenu(channel: channel, outputs: outputs) { _ in }
    #expect(menu == OutputMenu(channel: louder, outputs: outputs) { _ in })
    #expect(menu != OutputMenu(channel: moved, outputs: outputs) { _ in })
    #expect(menu != OutputMenu(channel: channel, outputs: []) { _ in })
  }
}
