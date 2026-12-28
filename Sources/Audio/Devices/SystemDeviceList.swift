import Core

/// The devices connected to this Mac. It opens none of them, and stops watching once `changes` is let go.
public struct SystemDeviceList: DeviceList {
  public let changes: AsyncStream<Devices>

  public init() { self.init(hardware: SystemDeviceHardware()) }

  init(hardware: some DeviceHardware) {
    let (changes, report) = AsyncStream.makeStream(of: Devices.self)
    self.changes = changes
    // Detached to leave the main thread: Core Audio can take a while to answer when a device comes or goes.
    let reading = Task.detached {
      // One change often sends several notifications: those that come during a read only need one more.
      let (signals, signal) = AsyncStream.makeStream(
        of: Void.self, bufferingPolicy: .bufferingNewest(1))
      // Before the first read, so that no change is missed in between.
      let watch = hardware.watch { signal.yield() }
      signal.yield()
      var last: Devices?
      for await _ in signals {
        // Without an answer, what was last known is still the best guess.
        guard let devices = try? Devices(hardware), devices != last else { continue }
        last = devices
        report.yield(devices)
      }
      withExtendedLifetime(watch) {}
    }
    report.onTermination = { _ in reading.cancel() }
  }
}
