import Core

/// The devices connected to this Mac. It opens none of them, and stops watching once `changes` is let go.
public struct SystemDeviceList: DeviceList {
  private enum Signal { case change, retry }

  /// Bounded, so that a device that never answers doesn't keep the Mac busy for as long as it is plugged in.
  static let retries = 5

  public let changes: AsyncStream<Devices>

  public init() { self.init(hardware: SystemDeviceHardware(), retryDelay: .seconds(1)) }

  init(hardware: some DeviceHardware, retryDelay: Duration) {
    let (changes, report) = AsyncStream.makeStream(of: Devices.self)
    self.changes = changes
    // Detached to leave the main thread: Core Audio can take a while to answer when a device comes or goes.
    let reading = Task.detached {
      let (signals, signal) = AsyncStream.makeStream(of: Signal.self)
      // Before the first read, so that no change is missed in between.
      let watch = hardware.watch { signal.yield(.change) }
      signal.yield(.change)
      var last: Devices?
      var retriesLeft = 0
      var retry: Task<Void, any Error>?
      for await reason in signals {
        retry?.cancel()
        if reason == .change { retriesLeft = Self.retries }
        // Without an answer, what was last known is still the best guess.
        let read = try? Devices.read(hardware)
        if let devices = read?.devices, devices != last {
          last = devices
          report.yield(devices)
        }
        // A device can be announced before it answers, and nothing tells when it does.
        if read?.isComplete != true, retriesLeft > 0 {
          retriesLeft -= 1
          retry = Task {
            try await Task.sleep(for: retryDelay)
            signal.yield(.retry)
          }
        }
      }
      retry?.cancel()
      withExtendedLifetime(watch) {}
    }
    report.onTermination = { _ in reading.cancel() }
  }
}
