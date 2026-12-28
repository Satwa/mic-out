import Foundation

/// How a wanted microphone is doing.
public enum PlaybackState: Equatable, Sendable {
  /// Seconds from the microphone to the output, as far as the devices say.
  case playing(delay: TimeInterval)
  case failed
}

/// What the user should know about a microphone. Only the most pressing one is shown.
public enum Warning: Equatable, Sendable {
  case unplugged
  case outputUnplugged(name: String)
  case noOutput
  case cannotOpen
  case mayHowl
  case late(milliseconds: Int)
  case lowersBluetoothQuality
}

public enum MenuBarState: Equatable, Sendable, CaseIterable {
  case idle, live, muted, needsAttention
}

/// Everything the panel and the settings show.
public struct PanelState: Equatable, Sendable {
  /// Past this, people hear themselves twice.
  private static let echo: TimeInterval = 0.04

  public var access: MicrophoneAccess
  public var mixer: Mixer
  /// Without a state, a wanted microphone is about to play.
  public var playback: [Microphone.ID: PlaybackState]
  /// From 0 to 1, after the volume.
  public var levels: [Microphone.ID: Float]
  public var opensAtLogin: Bool

  public init(
    access: MicrophoneAccess = .notAsked, mixer: Mixer = Mixer(),
    playback: [Microphone.ID: PlaybackState] = [:], levels: [Microphone.ID: Float] = [:],
    opensAtLogin: Bool = false
  ) {
    (self.access, self.mixer, self.playback, self.levels) = (access, mixer, playback, levels)
    self.opensAtLogin = opensAtLogin
  }

  public func warning(for channel: Channel) -> Warning? {
    guard channel.isConnected else { return .unplugged }
    guard channel.isOn, !mixer.isKilled else { return nil }
    guard let output = mixer.output(of: channel) else {
      if case .device(_, let name) = channel.output { return .outputUnplugged(name: name) }
      return .noOutput
    }
    let state = playback[channel.id]
    if state == .failed { return .cannotOpen }
    if channel.microphone.kind == .virtual
      || (channel.microphone.kind == .builtIn && output.kind == .builtInSpeakers)
    {
      return .mayHowl
    }
    // Before the delay: a Bluetooth output is always late, and this explains more of what is heard.
    let system = mixer.outputs.first { $0.id == mixer.systemOutput }
    if channel.microphone.kind == .bluetooth, [output.kind, system?.kind].contains(.bluetooth) {
      return .lowersBluetoothQuality
    }
    if case .playing(let delay) = state, delay > Self.echo {
      return .late(milliseconds: Int((delay * 1000).rounded()))
    }
    return nil
  }

  public var menuBar: MenuBarState {
    if access == .refused { return .needsAttention }
    if mixer.isKilled { return .muted }
    let playing = mixer.playing
    if playing.contains(where: { playback[$0.microphone] == .failed }) { return .needsAttention }
    return playing.isEmpty ? .idle : .live
  }
}

/// Everything the panel and the settings can ask for.
public enum PanelAction: Equatable, Sendable {
  case askForMicrophones
  case openPrivacySettings
  case toggleKillSwitch
  case setOn(Microphone.ID, Bool)
  case setVolume(Microphone.ID, Double)
  case setOutput(Microphone.ID, OutputChoice)
  case openSettings
  case setOpensAtLogin(Bool)
  case quit
}
