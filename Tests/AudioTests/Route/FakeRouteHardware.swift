import Core
import Foundation
import Synchronization
import Testing

@testable import Audio

/// Devices that open, fail, get stuck or get lost as the test says.
final class FakeRouteHardware: RouteHardware {
  struct Busy: Error {}

  final class Line: RouteLine {
    let delay: TimeInterval = 0.02
    private let onClose: () -> Void
    private var isClosed = false

    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    deinit { close() }

    func close() {
      if !isClosed { onClose() }
      isClosed = true
    }
  }

  private struct State {
    var failing: Set<Microphone.ID> = []
    var lanes: [Microphone.ID: DispatchQueue] = [:]
    var stuck: [Microphone.ID: DispatchSemaphore] = [:]
    var closingTogether: DispatchGroup?
    var tried: [RouteEnds] = []
    var opened: [RouteEnds] = []
    var open: [RouteEnds] = []
    var closedLoud: [RouteEnds] = []
    var controls: [Microphone.ID: VoiceControls] = [:]
    var losers: [Microphone.ID: @Sendable () -> Void] = [:]
  }

  private let state = Mutex(State())

  /// Every try, every one that worked, and those open now.
  var tried: [RouteEnds] { state.withLock { $0.tried } }
  var opened: [RouteEnds] { state.withLock { $0.opened } }
  var open: Set<RouteEnds> { state.withLock { Set($0.open) } }
  var openCount: Int { state.withLock { $0.open.count } }
  /// Lines that closed without having been silenced first.
  var closedLoud: [RouteEnds] { state.withLock { $0.closedLoud } }

  func controls(of microphone: Microphone.ID) -> VoiceControls? {
    state.withLock { $0.controls[microphone] }
  }

  func fail(_ microphone: Microphone.ID, _ isFailing: Bool = true) {
    state.withLock {
      if isFailing { $0.failing.insert(microphone) } else { $0.failing.remove(microphone) }
    }
  }

  /// Returns once everything asked so far of the latest route of this microphone is done.
  func finishWork(of microphone: Microphone.ID) async {
    let lane = state.withLock { $0.lanes[microphone] }
    await withCheckedContinuation { waiting in lane?.async { waiting.resume() } }
  }

  /// The next openings of this microphone block until the result is signalled, once for each.
  func block(_ microphone: Microphone.ID) -> DispatchSemaphore {
    let gate = DispatchSemaphore(value: 0)
    state.withLock { $0.stuck[microphone] = gate }
    return gate
  }

  /// Each line then waits, while closing, for this many to be closing too.
  func expectClosingTogether(_ count: Int) {
    let group = DispatchGroup()
    for _ in 0..<count { group.enter() }
    state.withLock { $0.closingTogether = group }
  }

  /// What macOS does when the device goes away or changes its sample rate.
  func lose(_ microphone: Microphone.ID) {
    let lose = state.withLock { $0.losers[microphone] }
    lose?()
  }

  /// Waiting forever would block the tests instead of showing what failed.
  private static func expectInTime(_ result: DispatchTimeoutResult, _ message: Comment) {
    if result == .timedOut { Issue.record(message) }
  }

  func open(
    _ ends: RouteEnds, controls: VoiceControls, lane: DispatchQueue,
    onLost: @escaping @Sendable () -> Void
  ) throws -> any RouteLine {
    let gate = state.withLock { state in
      state.tried.append(ends)
      state.controls[ends.microphone] = controls
      state.lanes[ends.microphone] = lane
      return state.stuck[ends.microphone]
    }
    if let gate {
      Self.expectInTime(gate.wait(timeout: .now() + 5), "A stuck opening held the test")
    }
    try state.withLock { state in
      if state.failing.contains(ends.microphone) {
        // As when the device goes away in the middle of it.
        lane.async(execute: onLost)
        throw Busy()
      }
      state.opened.append(ends)
      state.open.append(ends)
      state.losers[ends.microphone] = { lane.async(execute: onLost) }
    }
    return Line { [self] in
      if let group = state.withLock({ $0.closingTogether }) {
        group.leave()
        Self.expectInTime(group.wait(timeout: .now() + 5), "Lines closed one after the other")
      }
      state.withLock { state in
        if !controls.isSilenced || controls.gain != 0 { state.closedLoud.append(ends) }
        if let index = state.open.firstIndex(of: ends) { state.open.remove(at: index) }
      }
    }
  }
}
