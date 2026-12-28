import Testing

@testable import Audio

struct PrivateDeviceTests {
  @Test func recognisesItsOwnDevicesOnly() {
    #expect(PrivateDevice.isOurs(uid: PrivateDevice.newUID()))
    #expect(PrivateDevice.newUID() != PrivateDevice.newUID())
    #expect(!PrivateDevice.isOurs(uid: "BuiltInMicrophoneDevice"))
  }
}
