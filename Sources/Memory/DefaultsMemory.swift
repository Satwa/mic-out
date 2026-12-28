import Core
import Foundation
import Synchronization

/// Remembers the choices in the app's settings. The kill switch isn't one of them: the app always starts muted.
public final class DefaultsMemory: ChannelMemory {
  static let key = "channels"

  /// Its lock also covers the writes, so that the last choice is the one that stays.
  private let remembered: Mutex<Remembered>
  /// Safe: Apple documents it as thread-safe, its header just doesn't say so to Swift.
  nonisolated(unsafe) private let defaults: UserDefaults

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    // Starting fresh costs the user a few clicks. Not starting would cost them the app.
    let saved = defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode(Remembered.self, from: $0) }
    remembered = Mutex(saved ?? Remembered())
  }

  public func channels(for devices: Devices, current: [Channel]) -> [Channel] {
    change { $0.channels(for: devices, current: current) }
  }

  public func save(_ channels: [Channel]) {
    change { $0.update(with: channels) }
  }

  private func change<Result: Sendable>(_ body: (inout Remembered) -> Result) -> Result {
    remembered.withLock { remembered in
      let before = remembered
      let result = body(&remembered)
      // Comparing is much cheaper than writing, and a slider calls this many times a second.
      if remembered != before, let data = try? JSONEncoder().encode(remembered) {
        defaults.set(data, forKey: Self.key)
      }
      return result
    }
  }
}
