import Core
import Testing

@testable import Audio

@Suite(.timeLimit(.minutes(1)))
struct SystemDeviceListTests {
  @Test func tellsWhatIsConnectedThenEachChange() async {
    let hardware = FakeDeviceHardware([.macSpeakers], defaultOutput: "mac-speakers")
    var changes = SystemDeviceList(hardware: hardware).changes.makeAsyncIterator()
    #expect(await changes.next()?.outputs.map(\.id) == ["mac-speakers"])

    hardware.change { $0.devices.append(.headset) }
    let plugged = await changes.next()
    #expect(plugged?.outputs.map(\.id) == ["mac-speakers", "headset"])
    #expect(plugged?.microphones.map(\.id) == ["headset"])

    hardware.change { $0.defaultOutput = "headset" }
    #expect(await changes.next()?.systemOutput == "headset")

    hardware.change { $0 = .init(devices: [.macSpeakers], defaultOutput: "mac-speakers") }
    let unplugged = await changes.next()
    #expect(unplugged?.outputs.map(\.id) == ["mac-speakers"])
    #expect(unplugged?.systemOutput == "mac-speakers")
  }

  @Test func staysQuietWhenNothingChangedOrNothingCanBeRead() async throws {
    let hardware = FakeDeviceHardware([.macSpeakers])
    var changes = SystemDeviceList(hardware: hardware).changes.makeAsyncIterator()
    _ = await changes.next()

    hardware.notify()
    try await Task.sleep(for: .milliseconds(50))
    hardware.change { $0.isListReadable = false }
    try await Task.sleep(for: .milliseconds(50))
    hardware.change { $0 = .init(devices: [.macSpeakers, .headset]) }
    #expect(await changes.next()?.outputs.map(\.id) == ["mac-speakers", "headset"])
  }

  @MainActor @Test func readsAwayFromTheMainThread() async {
    let hardware = FakeDeviceHardware([.macSpeakers])
    var changes = SystemDeviceList(hardware: hardware).changes.makeAsyncIterator()
    _ = await changes.next()
    #expect(hardware.state.withLock { $0.readsOnMainThread } == 0)
  }

  @Test func stopsWatchingOnceLetGo() async {
    let hardware = FakeDeviceHardware()
    var list: SystemDeviceList? = SystemDeviceList(hardware: hardware)
    var watching = hardware.watching.makeAsyncIterator()
    #expect(await watching.next() != nil)
    withExtendedLifetime(list) {}
    list = nil
    #expect(await watching.next() == nil)
  }

  /// Only reads properties: no device is opened.
  @Test func readsThisMac() async throws {
    var changes = SystemDeviceList().changes.makeAsyncIterator()
    let devices = try #require(await changes.next())
    let outputs = devices.outputs.map(\.id)
    #expect(devices.systemOutput.map(outputs.contains) ?? true)
  }
}
