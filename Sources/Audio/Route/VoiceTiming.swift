import CoreAudio
import Foundation
import Synchronization

/// How late a device says it is. Sound waits there on top of the blocks it travels in.
struct DeviceDelay: Equatable {
  let frames: Int
  let sampleRate: Double

  var seconds: TimeInterval { Double(frames) / sampleRate }

  /// From the mouth to the output: a block to capture the voice, another to play it.
  static func total(
    microphone: DeviceDelay, output: DeviceDelay, blockFrames: Int
  ) -> TimeInterval {
    microphone.seconds + output.seconds + Double(2 * blockFrames) / output.sampleRate
  }
}

/// Watches the audio callback from inside. Written by the audio thread, read by any other.
final class VoiceTiming: Sendable {
  private let blocks = Atomic(0)
  private let frames = Atomic(0)
  private let gaps = Atomic(0)
  private let cutShort = Atomic(0)
  private let overloads = Atomic(0)
  private let nextSample = Atomic(UInt64(0))
  private let nanoseconds = Atomic(UInt64(0))

  /// For the log: what a crackle or an echo is made of.
  var summary: String {
    let delay = Double(nanoseconds.load(ordering: .relaxed)) / 1e6
    return String(
      format:
        "%d blocks of %d frames, %d gaps, %d cut short, %d overloads, %.1f ms from capture to playback",
      blocks.load(ordering: .relaxed), frames.load(ordering: .relaxed),
      gaps.load(ordering: .relaxed), cutShort.load(ordering: .relaxed),
      overloads.load(ordering: .relaxed), delay)
  }

  /// macOS skipped a block because the Mac was too busy.
  func recordOverload() { overloads.add(1, ordering: .relaxed) }

  func record(
    frames count: Int, isCutShort: Bool, capturedAt: AudioTimeStamp, playedAt: AudioTimeStamp
  ) {
    if isCutShort { cutShort.add(1, ordering: .relaxed) }
    if capturedAt.mFlags.contains(.sampleTimeValid) {
      let next = Double(bitPattern: nextSample.load(ordering: .relaxed))
      if blocks.load(ordering: .relaxed) > 0, abs(capturedAt.mSampleTime - next) > 1 {
        gaps.add(1, ordering: .relaxed)
      }
      nextSample.store(
        (capturedAt.mSampleTime + Double(count)).bitPattern, ordering: .relaxed)
    }
    if capturedAt.mFlags.contains(.hostTimeValid), playedAt.mFlags.contains(.hostTimeValid),
      playedAt.mHostTime > capturedAt.mHostTime
    {
      nanoseconds.store(
        AudioConvertHostTimeToNanos(playedAt.mHostTime - capturedAt.mHostTime), ordering: .relaxed)
    }
    blocks.add(1, ordering: .relaxed)
    frames.store(count, ordering: .relaxed)
  }
}
