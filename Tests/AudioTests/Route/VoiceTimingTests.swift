import CoreAudio
import Testing

@testable import Audio

struct VoiceTimingTests {
  /// What a USB microphone and the speakers of a MacBook Pro declare. The speakers alone take 17 ms.
  @Test func aHandheldMicrophoneOnAMacBookTakesAboutTwentyMilliseconds() {
    let total = DeviceDelay.total(
      microphone: DeviceDelay(frames: 148, sampleRate: 48000),
      output: DeviceDelay(frames: 743, sampleRate: 44100), blockFrames: 64)
    #expect(abs(total - 0.0228) < 0.0001)
  }

  @Test func reportsGapsAndTheDelayOfTheDevices() {
    let timing = VoiceTiming()
    func stamp(sample: Double = 0, milliseconds: UInt64) -> AudioTimeStamp {
      var stamp = AudioTimeStamp()
      stamp.mSampleTime = sample
      stamp.mHostTime = AudioConvertNanosToHostTime(milliseconds * 1_000_000)
      stamp.mFlags = [.hostTimeValid, .sampleTimeValid]
      return stamp
    }
    for sample: Double in [500, 564, 700, 764] {
      timing.record(
        frames: 64, isCutShort: sample == 564, capturedAt: stamp(sample: sample, milliseconds: 100),
        playedAt: stamp(milliseconds: 105))
    }
    timing.recordOverload()
    #expect(
      timing.summary
        == "4 blocks of 64 frames, 1 gaps, 1 cut short, 1 overloads, 5.0 ms from capture to playback"
    )
  }
}
