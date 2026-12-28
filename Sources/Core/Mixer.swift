/// Where a microphone plays.
public enum OutputChoice: Hashable, Codable, Sendable {
  /// Whatever macOS uses, and it follows when that changes.
  case system
  /// The name is for when it's unplugged.
  case device(id: Output.ID, name: String)
}

/// A microphone and what the user wants from it.
public struct Channel: Equatable, Sendable, Identifiable {
  public var microphone: Microphone
  public var isConnected: Bool
  public var isOn: Bool
  /// From 0 to 1. Halfway is the microphone's own level.
  public var volume: Double
  public var output: OutputChoice

  public var id: Microphone.ID { microphone.id }

  /// A new microphone is off: nobody expects to be heard because they plugged something in.
  public init(
    _ microphone: Microphone, isConnected: Bool = true, isOn: Bool = false, volume: Double = 0.5,
    output: OutputChoice = .system
  ) {
    self.microphone = microphone
    self.isConnected = isConnected
    self.isOn = isOn
    self.volume = volume
    self.output = output
  }

  /// How much louder than the microphone itself, up to four times: many are much quieter than music.
  public var gain: Float {
    let volume = Float(min(max(volume, 0), 1))
    return 4 * volume * volume
  }
}

/// One microphone to be heard.
public struct Playback: Hashable, Sendable {
  public let microphone: Microphone.ID
  public let output: Output.ID
  public let gain: Float

  public init(microphone: Microphone.ID, output: Output.ID, gain: Float) {
    (self.microphone, self.output, self.gain) = (microphone, output, gain)
  }
}

/// Every microphone, and the only rule for what is heard.
public struct Mixer: Equatable, Sendable {
  public var channels: [Channel]
  public var outputs: [Output]
  public var systemOutput: Output.ID?
  /// Silences everything and leaves the switches alone, so the same microphones come back.
  public var isKilled: Bool

  /// Killed at first: the app can open at login, when nobody thinks of a live microphone.
  public init(
    channels: [Channel] = [], outputs: [Output] = [], systemOutput: Output.ID? = nil,
    isKilled: Bool = true
  ) {
    self.channels = channels
    self.outputs = outputs
    self.systemOutput = systemOutput
    self.isKilled = isKilled
  }

  public subscript(id: Microphone.ID) -> Channel? {
    get { channels.first { $0.id == id } }
    set {
      guard let newValue, let index = channels.firstIndex(where: { $0.id == id }) else { return }
      channels[index] = newValue
    }
  }

  /// Nil when the chosen one is unplugged. The speakers don't take over: that could surprise a whole room.
  public func output(of channel: Channel) -> Output? {
    let id =
      switch channel.output {
      case .system: systemOutput
      case .device(let id, _): Optional(id)
      }
    return outputs.first { $0.id == id }
  }

  public var playing: [Playback] {
    guard !isKilled else { return [] }
    return channels.compactMap { channel in
      guard channel.isOn, channel.isConnected, let output = output(of: channel) else { return nil }
      return Playback(microphone: channel.id, output: output.id, gain: channel.gain)
    }
  }
}
