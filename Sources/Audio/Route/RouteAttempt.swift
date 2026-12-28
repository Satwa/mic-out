import Core
import Foundation

/// The thread of one microphone on one output. Core Audio calls can block, even for good, so nothing else waits on
/// it. Turning a stuck one on and off adds to its queue, never another thread.
final class RouteLane: Sendable {
  let queue = DispatchQueue(label: "app.satwa.micout.route", qos: .userInitiated)
  private let closing = DispatchGroup()

  func open(_ work: @escaping @Sendable () -> Void) { queue.async(execute: work) }
  func close(_ work: @escaping @Sendable () -> Void) { queue.async(group: closing, execute: work) }

  /// Returns once everything that had to close here has.
  func waitUntilClosed() async {
    await withCheckedContinuation { waiting in
      closing.notify(queue: .global(qos: .userInitiated)) { waiting.resume() }
    }
  }
}

/// One time a microphone is wanted on an output, from the first try to open it until it is closed.
///
/// Unchecked because `line` is only used on the lane.
final class RouteAttempt: @unchecked Sendable {
  enum Event: Sendable {
    case opened(delay: TimeInterval)
    case failed(any Error)
    case lost
  }

  let ends: RouteEnds
  let controls: VoiceControls
  private let lane: RouteLane
  private let hardware: any RouteHardware
  private let report: @Sendable (Event, RouteAttempt) -> Void
  private var line: (any RouteLine)?

  init(
    _ ends: RouteEnds, gain: Float, lane: RouteLane, hardware: any RouteHardware,
    report: @escaping @Sendable (Event, RouteAttempt) -> Void
  ) {
    self.ends = ends
    controls = VoiceControls(gain: gain)
    (self.lane, self.hardware, self.report) = (lane, hardware, report)
  }

  /// Returns at once. The same attempt can try again after a failure.
  func open() {
    lane.open { [self] in
      guard !controls.isSilenced else { return }
      do {
        let line = try hardware.open(ends, controls: controls, lane: lane.queue) { [weak self] in
          // A change noticed before a failure can still be on its way, and retries already follow a failure.
          if let self, self.line != nil { report(.lost, self) }
        }
        self.line = line
        report(.opened(delay: line.delay), self)
      } catch {
        report(.failed(error), self)
      }
    }
  }

  /// Returns at once. The sound fades out even if the lane is busy, and a line that is still opening closes as soon
  /// as it's open, without having been heard.
  func dismiss() {
    controls.silence()
    lane.close { [self] in
      line?.close()
      line = nil
    }
  }
}
