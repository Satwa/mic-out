import CoreAudio
import Foundation
import Synchronization
import Testing

@testable import Audio

struct PropertyWatchTests {
  /// Uses a hint that only concerns this process, so that nothing changes on the Mac.
  @Test func callsBackOnItsQueueUntilItIsLetGo() throws {
    let key = DispatchSpecificKey<Bool>()
    let queue = DispatchQueue(label: "watch")
    queue.setSpecific(key: key, value: true)
    let calls = Mutex<[Bool]>([])
    var watch: PropertyWatch? = PropertyWatch(
      AudioHardwareSystem.shared.id, kAudioHardwarePropertyPowerHint, queue: queue
    ) {
      let isOnQueue = DispatchQueue.getSpecific(key: key) == true
      calls.withLock { $0.append(isOnQueue) }
    }
    try changeHint()
    #expect(calls.withLock { !$0.isEmpty && $0.allSatisfy(\.self) })

    withExtendedLifetime(watch) {}
    watch = nil
    let count = calls.withLock { $0.count }
    try changeHint()
    #expect(calls.withLock { $0.count } == count)
  }

  private func changeHint() throws {
    for hint: UInt32 in [1, 0] {
      try AudioHardwareSystem.shared.setPowerHint(
        try #require(AudioHardwarePowerHint(rawValue: hint)))
    }
    Thread.sleep(forTimeInterval: 0.2)
  }
}
