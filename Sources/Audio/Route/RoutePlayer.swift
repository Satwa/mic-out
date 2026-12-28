import Core
import Foundation

/// Plays each wanted microphone through a route of its own, so that a change to one never cuts the others.
///
/// Nothing here ever calls Core Audio: it can block, and this has to stay free to silence everything at any moment.
/// The routes do it on their own lanes.
public actor RoutePlayer: MicrophonePlayer {
  struct Voice {
    let attempt: RouteAttempt
    var state: PlaybackState?
    /// How many times in a row it was lost without having stayed open for long.
    var losses = 0
    /// Until it's tried again when it failed, or until it counts as steady when it plays.
    var timer: Task<Void, Never>?

    var isPlaying: Bool {
      if case .playing = state { true } else { false }
    }
  }

  /// Not the threads Swift shares between all tasks: they can all be busy.
  private let queue = DispatchSerialQueue(label: "app.satwa.micout.player", qos: .userInteractive)
  public nonisolated var unownedExecutor: UnownedSerialExecutor {
    queue.asUnownedSerialExecutor()
  }

  public nonisolated let states: AsyncStream<[Microphone.ID: PlaybackState]>
  public nonisolated let levels: AsyncStream<[Microphone.ID: Float]>
  private let reportStates: AsyncStream<[Microphone.ID: PlaybackState]>.Continuation
  private let reportLevels: AsyncStream<[Microphone.ID: Float]>.Continuation

  /// The longest wait for a route that keeps being lost.
  private static let longestDelay = Duration.seconds(30)
  /// How many times in a row a route is opened again at once. Turning a Bluetooth microphone on or off changes the
  /// sample rate of its output, and the others that play there have to follow: this is on, off, on and off again.
  static let quickReopenings = 4
  /// A route that stays open this long is steady: losing it later has nothing to do with opening it.
  private static let steadyDelay = Duration.seconds(10)

  private let hardware: any RouteHardware
  private let clock: any Clock<Duration>
  private let retryDelay: Duration
  private let levelInterval: Duration
  private(set) var voices: [Microphone.ID: Voice] = [:]
  /// Kept once made, as one can be stuck. There are only as many as pairs of devices the user has tried.
  private var lanes: [RouteEnds: RouteLane] = [:]
  private var reported: [Microphone.ID: PlaybackState] = [:]
  private var meter: Task<Void, Never>?

  public init() { self.init(hardware: SystemRouteHardware()) }

  init(
    hardware: any RouteHardware, clock: any Clock<Duration> = ContinuousClock(),
    retryDelay: Duration = .seconds(1), levelInterval: Duration = .seconds(1) / 15
  ) {
    self.hardware = hardware
    self.clock = clock
    self.retryDelay = retryDelay
    self.levelInterval = levelInterval
    // A reader that is late only needs to know how things are now.
    (states, reportStates) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    (levels, reportLevels) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
  }

  deinit {
    meter?.cancel()
    for voice in voices.values {
      voice.timer?.cancel()
      voice.attempt.dismiss()
    }
  }

  // Both go straight to the queue: tasks started one after the other can arrive in another order.
  public nonisolated func play(_ wanted: [Playback]) {
    queue.async { self.assumeIsolated { $0.change(to: wanted) } }
  }

  public nonisolated func settle() async {
    let leaving = await withCheckedContinuation { waiting in
      queue.async { waiting.resume(returning: self.assumeIsolated { $0.unwantedLanes }) }
    }
    for lane in leaving { await lane.waitUntilClosed() }
  }

  private var unwantedLanes: [RouteLane] {
    let wanted = Set(voices.values.map(\.attempt.ends))
    return lanes.filter { !wanted.contains($0.key) }.map(\.value)
  }

  private func change(to wanted: [Playback]) {
    let wanted = Dictionary(wanted.map { ($0.microphone, $0) }) { $1 }
    // First, and without waiting for any: they all fade out together, whatever their devices are doing.
    for (microphone, voice) in voices
    where wanted[microphone]?.output != voice.attempt.ends.output {
      stop(microphone)
    }
    for playback in wanted.values {
      if let voice = voices[playback.microphone] {
        voice.attempt.controls.setGain(playback.gain)
      } else {
        start(playback).open()
      }
    }
    report()
  }

  private func start(_ playback: Playback) -> RouteAttempt {
    let lane = lanes[playback.ends] ?? RouteLane()
    lanes[playback.ends] = lane
    let attempt = RouteAttempt(
      playback.ends, gain: playback.gain, lane: lane, hardware: hardware
    ) { [weak self, queue] event, attempt in
      // Straight to the queue rather than in a task, to keep the events in order.
      queue.async { [weak self] in self?.assumeIsolated { $0.handle(event, of: attempt) } }
    }
    voices[playback.microphone] = Voice(attempt: attempt)
    return attempt
  }

  private func stop(_ microphone: Microphone.ID) {
    let voice = voices.removeValue(forKey: microphone)
    voice?.timer?.cancel()
    voice?.attempt.dismiss()
  }

  private func handle(_ event: RouteAttempt.Event, of attempt: RouteAttempt) {
    let ends = attempt.ends
    // It can be about a route that was closed or replaced in the meantime.
    guard var voice = voices[ends.microphone], voice.attempt === attempt else { return }
    switch event {
    case .opened(let delay):
      voice.state = .playing(delay: delay)
      voice.timer = timer(for: attempt, Self.steadyDelay)
      voices[ends.microphone] = voice
    case .failed(let error):
      if voice.state != .failed {
        RouteLog.route.error(
          """
          \(ends.microphone, privacy: .public) can't play on \(ends.output, privacy: .public) yet: \
          \(error, privacy: .public)
          """)
      }
      voice.state = .failed
      // A device can take a moment to be ready after it is plugged in, so this insists until it works.
      voice.timer = timer(for: attempt, retryDelay)
      voices[ends.microphone] = voice
    case .lost:
      let gain = attempt.controls.gain
      stop(ends.microphone)
      let next = start(
        Playback(microphone: ends.microphone, output: ends.output, gain: gain))
      voices[ends.microphone]?.losses = voice.losses + 1
      if voice.losses < Self.quickReopenings {
        next.open()
      } else {
        // Opening may be what loses it each time, and that must not go on in a loop.
        let delay = min(
          retryDelay * (1 << min(voice.losses - Self.quickReopenings, 16)), Self.longestDelay)
        RouteLog.route.error(
          """
          \(ends.microphone, privacy: .public) keeps being lost on \(ends.output, privacy: .public), \
          next try in \(delay, privacy: .public)
          """)
        voices[ends.microphone]?.state = .failed
        voices[ends.microphone]?.timer = timer(for: next, delay)
      }
    }
    report()
  }

  private func timer(for attempt: RouteAttempt, _ delay: Duration) -> Task<Void, Never> {
    Task { [weak self, clock] in
      guard (try? await clock.sleep(for: delay)) != nil else { return }
      await self?.timeIsUp(for: attempt)
    }
  }

  private func timeIsUp(for attempt: RouteAttempt) {
    let microphone = attempt.ends.microphone
    guard let voice = voices[microphone], voice.attempt === attempt else { return }
    if voice.isPlaying { voices[microphone]?.losses = 0 } else { attempt.open() }
  }

  private func report() {
    let states = voices.compactMapValues(\.state)
    if states != reported {
      reported = states
      reportStates.yield(states)
    }
    let isPlaying = voices.values.contains(where: \.isPlaying)
    if isPlaying, meter == nil {
      meter = Task { [weak self, levelInterval] in
        while (try? await Task.sleep(for: levelInterval)) != nil { await self?.measure() }
      }
    } else if !isPlaying, let meter {
      meter.cancel()
      self.meter = nil
      reportLevels.yield([:])
    }
  }

  private func measure() {
    // It may have been stopped just as it was about to report, and the last report is the empty one.
    guard !Task.isCancelled else { return }
    reportLevels.yield(
      voices.filter(\.value.isPlaying).mapValues { $0.attempt.controls.takePeak() })
  }
}

extension Playback {
  fileprivate var ends: RouteEnds { RouteEnds(microphone: microphone, output: output) }
}
