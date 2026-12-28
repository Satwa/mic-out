import CoreAudio
import Foundation

/// A private device that joins a microphone and an output. macOS then keeps their two clocks together, and the
/// devices chosen by the user or by other apps are left alone.
final class VoiceRoute: RouteLine {
  /// About 1.5 ms. Half of it would only save as much again, and would crackle sooner on a busy Mac.
  private static let blockFrames = 64
  /// A route can stay open all day, and what went wrong with it must be known before the end.
  private static let reportInterval = Duration.seconds(60)

  let delay: TimeInterval
  private let controls: VoiceControls
  private let device: AudioHardwareAggregateDevice
  /// For the log: several can be open at once.
  private let name: String
  private let timing = VoiceTiming()
  /// Seconds until the last block of a fade out has been handed over.
  private let fadeOut: TimeInterval
  private var callback: AudioDeviceIOProcID?
  private var watches: [PropertyWatch] = []
  private var reports: Task<Void, Never>?
  private var isClosed = false

  init(
    microphone: AudioHardwareDevice, output: AudioHardwareDevice, controls: VoiceControls,
    lane: DispatchQueue, onLost: @escaping @Sendable () -> Void
  ) throws {
    let isOneDevice = try microphone.uid == output.uid
    let stream = Self.stream(isOneDevice: isOneDevice, ofOutput: try output.streams(.input).count)
    let channels = try output.streams(.output).reduce(0) {
      $0 + Int(try $1.virtualFormat.mChannelsPerFrame)
    }
    let sampleRate = try output.nominalSampleRate
    let captureDelay = try microphone.delay(.input)
    let playDelay = try output.delay(.output)
    let name = "\(try microphone.name) to \(try output.name)"

    let device = try Self.join(
      microphone: isOneDevice ? nil : try microphone.uid, output: try output.uid)
    do { try device.setBufferFrameSize(Self.blockFrames) } catch {
      // Some devices only take longer blocks: better a late voice than none.
      RouteLog.route.error(
        "\(name, privacy: .public): blocks: \(error.localizedDescription, privacy: .public)")
    }
    let blockFrames = (try? device.bufferFrameSize) ?? Self.blockFrames
    (self.controls, self.device, self.name) = (controls, device, name)
    fadeOut = TimeInterval(VoiceEngine.fadeOut) + Double(2 * blockFrames) / sampleRate
    delay = DeviceDelay.total(
      microphone: captureDelay, output: playDelay, blockFrames: blockFrames)
    // Everything is set from here on, so a failure runs `deinit`, which cleans up.

    watches = [
      PropertyWatch(device.id, kAudioDeviceProcessorOverload, queue: .global(qos: .utility)) {
        [timing] in timing.recordOverload()
      }
    ]
    let check: @Sendable () -> Void = {
      let isAlive = [microphone, output].allSatisfy { (try? $0.isAlive) ?? false }
      let newRate = try? output.nominalSampleRate
      guard Self.isLost(isAlive: isAlive, rate: newRate, openedAt: sampleRate) else { return }
      RouteLog.route.notice(
        """
        \(name, privacy: .public): lost, devices alive: \(isAlive, privacy: .public), \
        rate \(sampleRate, privacy: .public) then \(newRate ?? 0, privacy: .public)
        """)
      onLost()
    }
    watches += [
      (microphone, kAudioDevicePropertyDeviceIsAlive), (output, kAudioDevicePropertyDeviceIsAlive),
      (output, kAudioDevicePropertyNominalSampleRate),
    ].map { PropertyWatch($0.id, $1, queue: lane, onChange: check) }

    let engine = VoiceEngine(sampleRate: sampleRate, channels: channels, controls: controls)
    let status = AudioDeviceCreateIOProcIDWithBlock(&callback, device.id, nil) {
      [timing] _, captured, capturedAt, played, playedAt in
      let captured = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: captured))
      let frames = engine.render(
        captured, stream: stream, into: UnsafeMutableAudioBufferListPointer(played))
      timing.record(
        frames: frames, isCutShort: stream < captured.count && captured[stream].isCutShort,
        capturedAt: capturedAt.pointee, playedAt: playedAt.pointee)
    }
    guard status == noErr else { throw AudioHardwareError(status) }
    // The devices may have taken their time: the microphone isn't opened for someone who has left.
    guard !controls.isSilenced else { throw RouteError.silenced }
    try device.start(IOProcID: callback)

    RouteLog.route.notice(
      """
      \(name, privacy: .public): open at \(sampleRate, privacy: .public) Hz, blocks of \
      \(blockFrames, privacy: .public), microphone in stream \(stream, privacy: .public), \
      \(channels, privacy: .public) output channels, \
      \(Int((self.delay * 1000).rounded()), privacy: .public) ms
      """)
    // For what changed before the watches were there.
    lane.async(execute: check)
    reports = Task { [name, controls, timing] in
      while (try? await Task.sleep(for: Self.reportInterval)) != nil {
        Self.report(name, controls, timing)
      }
    }
  }

  deinit { close() }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    reports?.cancel()
    watches = []
    if let callback {
      Thread.sleep(forTimeInterval: fadeOut)
      try? device.stop(IOProcID: callback)
      AudioDeviceDestroyIOProcID(device.id, callback)
    }
    do { try AudioHardwareSystem.shared.destroyAggregateDevice(device) } catch {
      RouteLog.route.error(
        "\(self.name, privacy: .public): not destroyed: \(error.localizedDescription, privacy: .public)"
      )
    }
    // One that never opened has nothing to tell, and it's tried again every second.
    guard reports != nil else { return }
    RouteLog.route.notice("\(self.name, privacy: .public): closed")
    Self.report(name, controls, timing)
  }

  private static func report(_ name: String, _ controls: VoiceControls, _ timing: VoiceTiming) {
    RouteLog.route.notice(
      """
      \(name, privacy: .public): \(timing.summary, privacy: .public), \
      \(controls.squeezedFrames, privacy: .public) frames squeezed
      """)
  }

  private static func join(microphone: String?, output: String) throws
    -> AudioHardwareAggregateDevice
  {
    let device = try AudioHardwareSystem.shared.makeAggregateDevice(
      description: description(microphone: microphone, output: output))
    guard let device else { throw AudioHardwareError(kAudioHardwareUnspecifiedError) }
    return device
  }

  /// Where the microphone is among the captured streams. The output comes first in the device, so the microphones it
  /// has of its own do too.
  static func stream(isOneDevice: Bool, ofOutput count: Int) -> Int { isOneDevice ? 0 : count }

  /// Whether the route has to be opened again. macOS also calls back when nothing that matters has changed. `rate` is
  /// nil when the output doesn't answer.
  static func isLost(isAlive: Bool, rate: Double?, openedAt: Double) -> Bool {
    !isAlive || rate != openedAt
  }

  /// `microphone` is nil when it belongs to the output.
  static func description(microphone: String?, output: String) -> [String: Any] {
    var devices: [[String: Any]] = [[kAudioSubDeviceUIDKey: output]]
    if let microphone {
      // A number, because macOS takes `true` for no correction at all. The two clocks then slip apart, and after a
      // few minutes the end of many blocks isn't there yet when it has to be played: the voice pops.
      devices.append([kAudioSubDeviceUIDKey: microphone, kAudioSubDeviceDriftCompensationKey: 1])
    }
    return [
      kAudioAggregateDeviceNameKey: "Mic Out",
      kAudioAggregateDeviceUIDKey: PrivateDevice.newUID(),
      kAudioAggregateDeviceMainSubDeviceKey: output,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceIsStackedKey: false,
      kAudioAggregateDeviceSubDeviceListKey: devices,
    ]
  }
}

extension AudioHardwareDevice {
  fileprivate func streams(_ direction: AudioHardwareDirection) throws -> [AudioHardwareStream] {
    try streams.filter { try $0.direction == direction }
  }

  /// What the device declares. Wireless outputs and the Mac's speakers, which process their sound, declare the most.
  fileprivate func delay(_ direction: AudioHardwareDirection) throws -> DeviceDelay {
    let device =
      direction == .input
      ? try inputLatency + inputSafetyOffset : try outputLatency + outputSafetyOffset
    // Not every device knows about its streams: those count as immediate.
    let stream = (try? streams(direction).first?.latency) ?? 0
    return DeviceDelay(frames: device + stream, sampleRate: try nominalSampleRate)
  }
}
