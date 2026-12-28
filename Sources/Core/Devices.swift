/// Something this Mac can hear with.
public struct Microphone: Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable, CaseIterable {
    case builtIn, usb, bluetooth, iPhone
    /// Made up by another app. It can carry the Mac's own sound.
    case virtual
    case other
  }

  /// Core Audio's UID. A USB microphone can get another one in another port.
  public let id: String
  public let name: String
  public let kind: Kind

  public init(id: String, name: String, kind: Kind) {
    (self.id, self.name, self.kind) = (id, name, kind)
  }
}

/// Something this Mac can be heard with.
public struct Output: Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable, CaseIterable {
    /// Next to the Mac's own microphone.
    case builtInSpeakers
    case headphones, usb, bluetooth, virtual, other
  }

  /// Core Audio's UID.
  public let id: String
  public let name: String
  public let kind: Kind

  public init(id: String, name: String, kind: Kind) {
    (self.id, self.name, self.kind) = (id, name, kind)
  }
}

/// What is connected to this Mac now.
public struct Devices: Equatable, Sendable {
  public var microphones: [Microphone]
  public var outputs: [Output]
  /// The one chosen in macOS for sound, not the one for alerts. Nil without any.
  public var systemOutput: Output.ID?

  public init(
    microphones: [Microphone] = [], outputs: [Output] = [], systemOutput: Output.ID? = nil
  ) {
    (self.microphones, self.outputs, self.systemOutput) = (microphones, outputs, systemOutput)
  }
}

public enum MicrophoneAccess: Equatable, Sendable {
  case notAsked, refused, allowed
}
