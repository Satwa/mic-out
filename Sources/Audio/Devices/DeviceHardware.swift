import CoreAudio
import Foundation

/// What Core Audio says about one device.
struct DeviceFacts: Equatable, Sendable {
  var uid: String
  var name: String
  /// One of `kAudioDeviceTransportType...`.
  var transport: UInt32
  /// What the sound comes out of, one of `kIOAudioOutputPortSubType...`. Most devices don't say.
  var outputSource: UInt32?
  var hasInput = false
  var hasOutput = false
  var isHidden = false
  var isAlive = true
}

/// This Mac's sound devices, behind a protocol so that tests can plug and unplug made-up ones.
protocol DeviceHardware: Sendable {
  var devices: [AudioObjectID] { get throws }
  /// The UID of the output chosen for sound. Nil without any.
  var defaultOutput: String? { get throws }
  func facts(of device: AudioObjectID) throws -> DeviceFacts
  /// Calls back when `devices` or `defaultOutput` changes, for as long as the result is kept.
  func watch(_ onChange: @escaping @Sendable () -> Void) -> AnyObject
}

struct SystemDeviceHardware: DeviceHardware {
  var devices: [AudioObjectID] {
    get throws { try AudioHardwareSystem.shared.devices.map(\.id) }
  }

  var defaultOutput: String? {
    get throws { try AudioHardwareSystem.shared.defaultOutputDevice?.uid }
  }

  func facts(of id: AudioObjectID) throws -> DeviceFacts {
    let device = AudioHardwareDevice(id: id)
    let directions = try device.streams.map { try $0.direction }
    return DeviceFacts(
      uid: try device.uid, name: try device.name, transport: try device.transportType,
      outputSource: outputSource(of: device), hasInput: directions.contains(.input),
      hasOutput: directions.contains(.output), isHidden: try device.isHidden,
      isAlive: try device.isAlive)
  }

  func watch(_ onChange: @escaping @Sendable () -> Void) -> AnyObject {
    [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice].map {
      PropertyWatch(AudioHardwareSystem.shared.id, $0, queue: .global(), onChange: onChange)
    } as NSArray
  }

  private func outputSource(of device: AudioHardwareDevice) -> UInt32? {
    let address = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyDataSource, mScope: kAudioObjectPropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain)
    guard let data = try? device.propertyData(address: address),
      data.count == MemoryLayout<UInt32>.size
    else { return nil }
    return data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
  }
}
