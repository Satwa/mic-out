import CoreAudio
import Synchronization

@testable import Audio

/// Devices the test plugs and unplugs, without the notifications: the test decides when they come.
final class FakeDeviceHardware: DeviceHardware {
  struct Unreadable: Error {}

  struct State {
    /// Nil for a device that throws.
    var devices: [DeviceFacts?] = []
    var defaultOutput: String?
    /// How many times in a row the list, then the default output, throw before they answer.
    var listFailures = 0
    var defaultOutputFailures = 0
    var reads = 0
    var readsOnMainThread = 0
  }

  private final class Watch: Sendable {
    let onEnd: @Sendable () -> Void
    init(onEnd: @escaping @Sendable () -> Void) { self.onEnd = onEnd }
    deinit { onEnd() }
  }

  let state: Mutex<State>
  /// One element once somebody watches, and the end once nobody does.
  let watching: AsyncStream<Void>
  private let reportWatching: AsyncStream<Void>.Continuation
  private let onChange = Mutex<(@Sendable () -> Void)?>(nil)

  init(_ devices: [DeviceFacts?] = [], defaultOutput: String? = nil) {
    state = Mutex(State(devices: devices, defaultOutput: defaultOutput))
    (watching, reportWatching) = AsyncStream.makeStream()
  }

  func change(_ update: (inout State) -> Void) {
    state.withLock { update(&$0) }
    notify()
  }

  func notify() { onChange.withLock { $0 }?() }

  var devices: [AudioObjectID] {
    get throws {
      try state.withLock { state in
        state.reads += 1
        if pthread_main_np() != 0 { state.readsOnMainThread += 1 }
        try Self.fail(&state.listFailures)
        return state.devices.indices.map { AudioObjectID($0) }
      }
    }
  }

  var defaultOutput: String? {
    get throws {
      try state.withLock { state in
        try Self.fail(&state.defaultOutputFailures)
        return state.defaultOutput
      }
    }
  }

  func facts(of device: AudioObjectID) throws -> DeviceFacts {
    let facts = state.withLock { state in
      state.devices.indices.contains(Int(device)) ? state.devices[Int(device)] : nil
    }
    guard let facts else { throw Unreadable() }
    return facts
  }

  private static func fail(_ failures: inout Int) throws {
    guard failures > 0 else { return }
    failures -= 1
    throw Unreadable()
  }

  func watch(_ onChange: @escaping @Sendable () -> Void) -> AnyObject {
    self.onChange.withLock { $0 = onChange }
    reportWatching.yield()
    return Watch { [reportWatching] in reportWatching.finish() }
  }
}

extension DeviceFacts {
  static let macMicrophone = DeviceFacts(
    uid: "mac-mic", name: "Mac Microphone", transport: kAudioDeviceTransportTypeBuiltIn,
    hasInput: true)
  static let macSpeakers = DeviceFacts(
    uid: "mac-speakers", name: "Mac Speakers", transport: kAudioDeviceTransportTypeBuiltIn,
    hasOutput: true)
  static let headset = DeviceFacts(
    uid: "headset", name: "Headset", transport: kAudioDeviceTransportTypeUSB, hasInput: true,
    hasOutput: true)
}
