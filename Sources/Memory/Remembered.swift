import Core

/// Every microphone and output met so far, and how to recognise them when their ID changes.
struct Remembered: Codable, Equatable {
  private struct KnownMicrophone: Codable, Equatable {
    var id: Microphone.ID
    /// The one from macOS, never the one with a number: a twin is recognised by it at the next launch.
    var name: String
    /// The name of the case. `Microphone.Kind` can't be saved by itself.
    var kind: String
    var isOn: Bool
    var volume: Double
    var output: OutputChoice

    init(_ channel: Channel, name: String) {
      id = channel.id
      self.name = name
      kind = "\(channel.microphone.kind)"
      (isOn, volume, output) = (channel.isOn, channel.volume, channel.output)
    }

    func channel(named name: String, isConnected: Bool) -> Channel {
      let kind = Microphone.Kind.allCases.first { "\($0)" == self.kind } ?? .other
      return Channel(
        Microphone(id: id, name: name, kind: kind), isConnected: isConnected, isOn: isOn,
        volume: volume, output: output)
    }
  }

  private struct KnownOutput: Codable, Equatable {
    let id: Output.ID
    let name: String
  }

  /// What two microphones of the same model share.
  private struct Model: Hashable {
    let name: String
    let kind: String
  }

  /// How many unplugged ones are kept. The ones unplugged for longest are forgotten first.
  static let unpluggedLimit = 50

  /// Those shown come first, in their order. The unplugged ones from other launches follow.
  private var microphones: [KnownMicrophone] = []
  /// Also those nobody chose: without them, the twin of an unplugged output would look like that output in another
  /// port, and the voice would come out of the wrong one.
  private var outputs: [KnownOutput] = []

  mutating func update(with channels: [Channel]) {
    let names = Dictionary(microphones.map { ($0.id, $0.name) }) { first, _ in first }
    show(channels.map { KnownMicrophone($0, name: names[$0.id] ?? $0.microphone.name) })
  }

  mutating func channels(for devices: Devices, current: [Channel]) -> [Channel] {
    update(with: current)
    recognise(devices.outputs)
    recognise(devices.microphones)
    let known = Set(microphones.map(\.id))
    let connected = Set(devices.microphones.map(\.id))
    let new = devices.microphones.filter { !known.contains($0.id) }.sorted(by: Self.isBefore)
    let shown =
      microphones.prefix(current.count)
      + microphones.dropFirst(current.count).filter { connected.contains($0.id) }
      + new.map { KnownMicrophone(Channel($0), name: $0.name) }
    show(Array(shown))
    // Only now: before, one of those forgotten could be one that was just plugged in.
    microphones = Array(microphones.prefix(shown.count + Self.unpluggedLimit))
    return zip(shown, Self.numbered(shown.map(\.name))).map { microphone, name in
      microphone.channel(named: name, isConnected: connected.contains(microphone.id))
    }
  }

  private mutating func show(_ shown: [KnownMicrophone]) {
    let ids = Set(shown.map(\.id))
    microphones = shown + microphones.filter { !ids.contains($0.id) }
  }

  // MARK: Another port, another ID

  private mutating func recognise(_ connected: [Microphone]) {
    let moves = Self.moves(
      from: microphones.map { ($0.id, Model(name: $0.name, kind: $0.kind)) },
      to: connected.map { ($0.id, Model(name: $0.name, kind: "\($0.kind)")) })
    for index in microphones.indices {
      let id = moves[microphones[index].id] ?? microphones[index].id
      guard let microphone = connected.first(where: { $0.id == id }) else { continue }
      // The name too: the user can change it in macOS.
      microphones[index].id = id
      microphones[index].name = microphone.name
      microphones[index].kind = "\(microphone.kind)"
    }
  }

  /// Also changes the choices of the microphones that aren't there: they would no longer find their output later.
  private mutating func recognise(_ connected: [Output]) {
    let chosen = microphones.compactMap { microphone -> KnownOutput? in
      guard case .device(let id, let name) = microphone.output else { return nil }
      return KnownOutput(id: id, name: name)
    }
    let moves = Self.moves(
      from: (outputs + chosen).map { ($0.id, $0.name) }, to: connected.map { ($0.id, $0.name) })
    for index in microphones.indices {
      guard case .device(let old, _) = microphones[index].output,
        let output = connected.first(where: { $0.id == moves[old] ?? old })
      else { continue }
      microphones[index].output = .device(id: output.id, name: output.name)
    }
    let ids = Set(connected.map(\.id))
    let unplugged = outputs.filter { !ids.contains($0.id) && moves[$0.id] == nil }
    // Sorted, because macOS promises no order and another one would be written again for nothing.
    outputs =
      connected.map { KnownOutput(id: $0.id, name: $0.name) }.sorted { $0.id < $1.id }
      + unplugged.prefix(Self.unpluggedLimit)
  }

  /// The new ID of each one that came back with another. Only when a single one of its model is gone and a single one
  /// is new: a wrong guess would turn on a microphone, or an output, that the user didn't choose.
  private static func moves<Model: Hashable>(
    from known: [(id: String, model: Model)], to connected: [(id: String, model: Model)]
  ) -> [String: String] {
    let (knownIDs, connectedIDs) = (Set(known.map(\.id)), Set(connected.map(\.id)))
    var gone: [Model: Set<String>] = [:]
    for (id, model) in known where !connectedIDs.contains(id) {
      gone[model, default: []].insert(id)
    }
    var new: [Model: Set<String>] = [:]
    for (id, model) in connected where !knownIDs.contains(id) { new[model, default: []].insert(id) }
    var moves: [String: String] = [:]
    for (model, old) in gone where old.count == 1 && new[model]?.count == 1 {
      moves[old.first!] = new[model]!.first!
    }
    return moves
  }

  // MARK: What the user sees

  /// Those someone plugged in on purpose come first. The Mac's own is close to the speakers, and one made up by
  /// another app is rarely a voice. The ID comes last, to keep twins in the same order.
  private static func isBefore(_ one: Microphone, _ other: Microphone) -> Bool {
    func rank(_ kind: Microphone.Kind) -> Int {
      switch kind {
      case .usb: 0
      case .other: 1
      case .bluetooth: 2
      case .iPhone: 3
      case .builtIn: 4
      case .virtual: 5
      }
    }
    return (rank(one.kind), one.name, one.id) < (rank(other.kind), other.name, other.id)
  }

  /// Two of the same model have the same name: a number tells them apart. It never changes while the app is open,
  /// because nothing shown leaves its place.
  private static func numbered(_ names: [String]) -> [String] {
    let counts = Dictionary(names.map { ($0, 1) }, uniquingKeysWith: +)
    var last: [String: Int] = [:]
    return names.map { name in
      guard counts[name, default: 0] > 1 else { return name }
      last[name, default: 0] += 1
      return "\(name) \(last[name, default: 0])"
    }
  }
}
