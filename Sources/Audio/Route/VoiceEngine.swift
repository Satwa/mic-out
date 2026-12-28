import CoreAudio
import Foundation
import Synchronization

/// What the player says to the audio thread of one microphone, and hears back. Only atomics, so neither ever waits
/// for the other. It exists before the devices are open: a microphone can be silenced while they still open.
final class VoiceControls: Sendable {
  private let wantedGain: Atomic<UInt32>
  private let isDismissed = Atomic(false)
  private let peak = Atomic(Float(0).bitPattern)
  private let squeezed = Atomic(0)

  /// A gain of 1 is the microphone's own level.
  init(gain: Float) { wantedGain = Atomic(gain.bitPattern) }

  var gain: Float { Float(bitPattern: wantedGain.load(ordering: .relaxed)) }
  /// Once true, nothing should open for it any more.
  var isSilenced: Bool { isDismissed.load(ordering: .relaxed) }
  /// How much of the voice was too loud, for the log.
  var squeezedFrames: Int { squeezed.load(ordering: .relaxed) }

  func setGain(_ gain: Float) { wantedGain.store(gain.bitPattern, ordering: .relaxed) }

  /// For good: whoever wants this microphone again needs new controls.
  func silence() {
    isDismissed.store(true, ordering: .relaxed)
    setGain(0)
  }

  /// The loudest sample since the last time this was asked, from 0 to 1.
  func takePeak() -> Float { Float(bitPattern: peak.exchange(0, ordering: .relaxed)) }

  /// The bits of positive numbers are in the same order as the numbers, so the largest is one atomic operation.
  func record(peak level: Float, squeezedFrames: Int = 0) {
    peak.max(level.bitPattern, ordering: .relaxed)
    squeezed.add(squeezedFrames, ordering: .relaxed)
  }
}

/// Turns what the microphone captures into what is heard.
///
/// Unchecked because only the audio thread calls `render`. Everything other threads can reach is in `controls`.
final class VoiceEngine: @unchecked Sendable {
  /// Seconds from silence to the microphone's own level. Slow enough to reach for the switch before a howl is loud.
  private static let fadeIn: Float = 0.5
  /// Seconds from any level to a lower one. Too short to be heard, long enough not to click.
  static let fadeOut: Float = 0.01
  /// Louder than this, the voice is squeezed: a howl or a scream must not get louder and louder.
  private static let knee: Float = 0.7

  private let controls: VoiceControls
  private let voiceChannels: Int
  private let rise: Float
  private let fadeOutFrames: Float
  private var gain: Float = 0
  private var target: Float = 0
  private var fall: Float = 0

  /// `channels` is how many the chosen output has. More can follow: a microphone can have a headphone jack, where
  /// nobody asked for a voice.
  init(sampleRate: Double, channels: Int, controls: VoiceControls) {
    self.controls = controls
    voiceChannels = min(channels, 2)
    rise = 1 / (Self.fadeIn * Float(sampleRate))
    fadeOutFrames = Self.fadeOut * Float(sampleRate)
  }

  /// Runs on the audio thread: it must not allocate, lock or wait. Returns the number of frames played.
  ///
  /// `stream` is where the microphone is among the captured buffers: an output can have its own microphones.
  /// The voice plays on the first two channels of the chosen output, whether a buffer holds one channel or several.
  func render(
    _ captured: UnsafeMutableAudioBufferListPointer, stream: Int,
    into output: UnsafeMutableAudioBufferListPointer
  ) -> Int {
    let microphone = stream < captured.count ? captured[stream] : AudioBuffer()
    let wanted = controls.gain
    if wanted != target {
      target = wanted
      // From wherever it is now, so that the loudest voice is silent as soon as the others.
      fall = max(gain - wanted, 0) / fadeOutFrames
    }
    let frames = output.first?.frames ?? 0
    var loud = 0
    var peak: Float = 0
    for frame in 0..<frames {
      gain += min(max(target - gain, -fall), rise)
      let sample = gain * microphone.voice(at: frame)
      if abs(sample) > Self.knee { loud += 1 }
      let voice = Self.soften(sample)
      peak = max(peak, abs(voice))
      var channel = 0
      for buffer in output {
        let channels = Int(buffer.mNumberChannels)
        if let samples = buffer.samples, frame < buffer.frames {
          for offset in 0..<channels {
            samples[frame * channels + offset] = channel + offset < voiceChannels ? voice : 0
          }
        }
        channel += channels
      }
    }
    controls.record(peak: peak, squeezedFrames: loud)
    return frames
  }

  private static func soften(_ sample: Float) -> Float {
    let level = abs(sample)
    guard level > knee else { return sample }
    let room = 1 - knee
    return copysign(min(knee + room * tanh((level - knee) / room), 1), sample)
  }
}

extension AudioBuffer {
  fileprivate var samples: UnsafeMutablePointer<Float>? {
    mData?.assumingMemoryBound(to: Float.self)
  }

  fileprivate var frames: Int {
    mNumberChannels == 0
      ? 0 : Int(mDataByteSize) / (Int(mNumberChannels) * MemoryLayout<Float>.stride)
  }

  /// Whether the voice stops dead before the end: macOS leaves zeros where the microphone's samples came too late,
  /// without any other sign. A real silence still has some noise, and doesn't start from a loud sample.
  var isCutShort: Bool {
    var end = frames
    while end > 0, voice(at: end - 1) == 0 { end -= 1 }
    return end > 0 && end < frames && abs(voice(at: end - 1)) > 0.01
  }

  /// A handheld microphone often sends its only voice on two channels. Any others belong to something else.
  fileprivate func voice(at frame: Int) -> Float {
    guard let samples, frame < frames else { return 0 }
    let channels = Int(mNumberChannels)
    let first = samples[frame * channels]
    return channels == 1 ? first : (first + samples[frame * channels + 1]) / 2
  }
}
