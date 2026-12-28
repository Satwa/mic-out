import Core
import Fakes
import Testing

struct FakeMemoryTests {
  @Test func keepsThePlaceOfAnUnpluggedMicrophoneAndBringsItBack() {
    let memory = FakeMemory([Channel(.mac, isConnected: false, volume: 0.2)])
    let current = [Channel(.usb, isOn: true), Channel(.iPhone)]
    let unplugged = memory.channels(for: Devices(microphones: [.iPhone, .mac]), current: current)
    #expect(
      unplugged == [
        Channel(.usb, isConnected: false, isOn: true), Channel(.iPhone), Channel(.mac, volume: 0.2),
      ])
    let back = memory.channels(for: Devices(microphones: [.usb, .iPhone]), current: unplugged)
    #expect(back.map(\.isConnected) == [true, true, false])
  }
}
