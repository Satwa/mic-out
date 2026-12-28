/// Whether macOS lets the app hear.
public protocol MicrophonePermission: Sendable {
  var access: MicrophoneAccess { get }
  /// macOS only asks the first time.
  func ask() async -> MicrophoneAccess
}

public protocol DeviceList: Sendable {
  /// What is connected now, then again at each change. For one reader.
  var changes: AsyncStream<Devices> { get }
}

public protocol MicrophonePlayer: Sendable {
  /// Opens, closes and turns up or down what it takes to play exactly this. Returns once whatever isn't wanted any
  /// more is silent and closed.
  func play(_ wanted: [Playback]) async
  /// Those wanted whose state is known, at each change. For one reader.
  var states: AsyncStream<[Microphone.ID: PlaybackState]> { get }
  /// The loudest sample of each since the last time, several times a second while something plays. For one reader.
  var levels: AsyncStream<[Microphone.ID: Float]> { get }
}

/// What the user chose for each microphone, from one launch to the next.
public protocol ChannelMemory: Sendable {
  /// The channels to show once `devices` are connected. Those in `current` keep their place and their choices, even
  /// unplugged.
  func channels(for devices: Devices, current: [Channel]) -> [Channel]
  func save(_ channels: [Channel])
}
