import Core
import CoreAudio
import IOKit.audio

extension Devices {
  /// Leaves out what can't be read, without losing the rest: while something is being plugged or unplugged, Core Audio
  /// can list a device that is not there yet or not any more. `isComplete` is false when that happened.
  static func read(
    _ hardware: some DeviceHardware
  ) throws -> (devices: Devices, isComplete: Bool) {
    let listed = try hardware.devices
    let readable = listed.compactMap { try? hardware.facts(of: $0) }
    var isComplete = readable.count == listed.count
    var systemOutput: String?
    do { systemOutput = try hardware.defaultOutput } catch { isComplete = false }
    let devices = readable.filter {
      $0.isAlive && !$0.isHidden && !PrivateDevice.isOurs(uid: $0.uid)
    }
    let connected = Devices(
      microphones: devices.filter(\.hasInput).map {
        Microphone(id: $0.uid, name: $0.name, kind: $0.microphoneKind)
      },
      outputs: devices.filter(\.hasOutput).map {
        Output(id: $0.uid, name: $0.name, kind: $0.outputKind)
      },
      systemOutput: systemOutput)
    return (connected, isComplete)
  }
}

extension DeviceFacts {
  var microphoneKind: Microphone.Kind {
    switch transport {
    case kAudioDeviceTransportTypeBuiltIn: .builtIn
    case kAudioDeviceTransportTypeUSB: .usb
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
    case kAudioDeviceTransportTypeContinuityCaptureWired,
      kAudioDeviceTransportTypeContinuityCaptureWireless:
      .iPhone
    case kAudioDeviceTransportTypeVirtual: .virtual
    default: .other
    }
  }

  var outputKind: Output.Kind {
    switch transport {
    case kAudioDeviceTransportTypeBuiltIn: isJack ? .headphones : .builtInSpeakers
    case kAudioDeviceTransportTypeUSB: .usb
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
    case kAudioDeviceTransportTypeVirtual: .virtual
    default: .other
    }
  }

  /// The Mac's speakers and its headphone jack are both "built in". Their data source tells them apart: only the
  /// speakers are "internal". The name is translated, and the terminal type of the stream is less reliable: Core Audio
  /// documents some values, but the Mac's own devices answer with those of the USB standard.
  ///
  /// Without a data source it counts as the speakers: a needless warning is better than a howl nobody expected.
  private var isJack: Bool {
    guard let outputSource else { return false }
    return outputSource != UInt32(kIOAudioOutputPortSubTypeInternalSpeaker)
  }
}
