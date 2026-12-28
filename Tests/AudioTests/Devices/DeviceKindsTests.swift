import Core
import CoreAudio
import IOKit.audio
import Testing

@testable import Audio

struct DeviceKindsTests {
  @Test func listsMicrophonesAndOutputs() throws {
    let hardware = FakeDeviceHardware(
      [.macMicrophone, .macSpeakers, .headset], defaultOutput: "headset")
    #expect(
      try Devices.read(hardware).devices
        == Devices(
          microphones: [
            Microphone(id: "mac-mic", name: "Mac Microphone", kind: .builtIn),
            Microphone(id: "headset", name: "Headset", kind: .usb),
          ],
          outputs: [
            Output(id: "mac-speakers", name: "Mac Speakers", kind: .builtInSpeakers),
            Output(id: "headset", name: "Headset", kind: .usb),
          ], systemOutput: "headset"))
  }

  @Test func leavesOutHiddenDeadAndPrivateDevices() throws {
    var (hidden, dead, ours, mute) = (
      DeviceFacts.headset, DeviceFacts.headset, DeviceFacts.headset, DeviceFacts.headset
    )
    hidden.isHidden = true
    dead.isAlive = false
    ours.uid = PrivateDevice.newUID()
    (mute.hasInput, mute.hasOutput) = (false, false)
    let read = try Devices.read(FakeDeviceHardware([hidden, dead, ours, mute]))
    #expect(read.devices == Devices())
    #expect(read.isComplete)
  }

  @Test func skipsOnlyTheDeviceThatCannotBeRead() throws {
    let hardware = FakeDeviceHardware([.macMicrophone, nil, .macSpeakers])
    let (devices, isComplete) = try Devices.read(hardware)
    #expect(!isComplete)
    #expect(devices.microphones.map(\.id) == ["mac-mic"])
    #expect(devices.outputs.map(\.id) == ["mac-speakers"])
  }

  @Test(arguments: [
    (kAudioDeviceTransportTypeBuiltIn, Microphone.Kind.builtIn, Output.Kind.builtInSpeakers),
    (kAudioDeviceTransportTypeUSB, .usb, .usb),
    (kAudioDeviceTransportTypeBluetooth, .bluetooth, .bluetooth),
    (kAudioDeviceTransportTypeBluetoothLE, .bluetooth, .bluetooth),
    (kAudioDeviceTransportTypeContinuityCaptureWired, .iPhone, .other),
    (kAudioDeviceTransportTypeContinuityCaptureWireless, .iPhone, .other),
    (kAudioDeviceTransportTypeVirtual, .virtual, .virtual),
    (kAudioDeviceTransportTypeAggregate, .other, .other),
    (kAudioDeviceTransportTypeHDMI, .other, .other),
    (kAudioDeviceTransportTypeThunderbolt, .other, .other),
    (kAudioDeviceTransportTypeUnknown, .other, .other),
  ])
  func tellsKindsFromTheTransport(
    transport: UInt32, microphone: Microphone.Kind, output: Output.Kind
  ) {
    let facts = DeviceFacts(uid: "device", name: "Device", transport: transport)
    #expect(facts.microphoneKind == microphone)
    #expect(facts.outputKind == output)
  }

  @Test(arguments: [
    (kIOAudioOutputPortSubTypeInternalSpeaker, Output.Kind.builtInSpeakers),
    (kIOAudioOutputPortSubTypeHeadphones, .headphones),
    (kIOAudioOutputPortSubTypeExternalSpeaker, .headphones),
  ])
  func tellsTheJackFromTheSpeakers(source: Int, kind: Output.Kind) {
    var facts = DeviceFacts.macSpeakers
    facts.outputSource = UInt32(source)
    #expect(facts.outputKind == kind)
  }
}
