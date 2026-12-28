import Core
import Synchronization

public final class FakePermission: MicrophonePermission {
  private let state: Mutex<MicrophoneAccess>
  private let answer: MicrophoneAccess

  public init(_ access: MicrophoneAccess = .allowed, answer: MicrophoneAccess = .allowed) {
    state = Mutex(access)
    self.answer = answer
  }

  public var access: MicrophoneAccess { state.withLock { $0 } }

  public func ask() async -> MicrophoneAccess {
    state.withLock { access in
      if access == .notAsked { access = answer }
      return access
    }
  }
}

/// Devices the test plugs and unplugs.
public final class FakeDeviceList: DeviceList {
  public let changes: AsyncStream<Devices>
  private let report: AsyncStream<Devices>.Continuation

  public init(_ devices: Devices = .sample) {
    (changes, report) = AsyncStream.makeStream()
    report.yield(devices)
  }

  public func change(to devices: Devices) { report.yield(devices) }
}

/// Remembers what it was asked to play, and says what the test wants.
public final class FakePlayer: MicrophonePlayer {
  public let states: AsyncStream<[Microphone.ID: PlaybackState]>
  public let levels: AsyncStream<[Microphone.ID: Float]>
  private let reportStates: AsyncStream<[Microphone.ID: PlaybackState]>.Continuation
  private let reportLevels: AsyncStream<[Microphone.ID: Float]>.Continuation
  private let requests = Mutex<[[Playback]]>([])

  public init() {
    (states, reportStates) = AsyncStream.makeStream()
    (levels, reportLevels) = AsyncStream.makeStream()
  }

  /// Everything asked so far, oldest first.
  public var played: [[Playback]] { requests.withLock { $0 } }

  public func play(_ wanted: [Playback]) { requests.withLock { $0.append(wanted) } }
  public func settle() async {}
  public func report(_ states: [Microphone.ID: PlaybackState]) { reportStates.yield(states) }
  public func report(_ levels: [Microphone.ID: Float]) { reportLevels.yield(levels) }
}

/// Only knows what it is given.
public final class FakeMemory: ChannelMemory {
  private let state = Mutex<[Channel]>([])

  public init(_ saved: [Channel] = []) { state.withLock { $0 = saved } }

  public var saved: [Channel] { state.withLock { $0 } }

  public func channels(for devices: Devices, current: [Channel]) -> [Channel] {
    let saved = saved
    let kept = current.map { channel in
      var channel = channel
      channel.isConnected = devices.microphones.contains { $0.id == channel.id }
      return channel
    }
    let new = devices.microphones.filter { microphone in
      !current.contains { $0.id == microphone.id }
    }
    return kept
      + new.map { microphone in
        var channel = saved.first { $0.id == microphone.id } ?? Channel(microphone)
        channel.isConnected = true
        return channel
      }
  }

  public func save(_ channels: [Channel]) { state.withLock { $0 = channels } }
}
