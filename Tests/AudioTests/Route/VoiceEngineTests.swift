import CoreAudio
import Testing

@testable import Audio

struct VoiceEngineTests {
  /// Samples of one or more channels, interleaved.
  private struct Buffer {
    let channels: Int
    let samples: [Float]
  }

  /// Plays `captured` on an output laid out as `speakers`, each buffer given by its number of channels.
  private func play(
    _ captured: [Buffer], stream: Int = 0, on speakers: [Int] = [1], frames: Int,
    with engine: VoiceEngine
  ) -> [[Float]] {
    let input = list(captured)
    // Not silent, to notice what the engine leaves untouched.
    let output = list(
      speakers.map { Buffer(channels: $0, samples: .init(repeating: 9, count: $0 * frames)) })
    defer { for buffers in [input, output] { free(buffers) } }
    #expect(engine.render(input, stream: stream, into: output) == frames)
    return output.map { Array(UnsafeMutableBufferPointer<Float>($0)) }
  }

  private func list(_ buffers: [Buffer]) -> UnsafeMutableAudioBufferListPointer {
    let list = AudioBufferList.allocate(maximumBuffers: max(buffers.count, 1))
    list.count = buffers.count
    for (index, buffer) in buffers.enumerated() {
      let data = UnsafeMutableBufferPointer<Float>.allocate(capacity: buffer.samples.count)
      _ = data.initialize(from: buffer.samples)
      list[index] = AudioBuffer(data, numberOfChannels: buffer.channels)
    }
    return list
  }

  private func free(_ list: UnsafeMutableAudioBufferListPointer) {
    for buffer in list { buffer.mData?.deallocate() }
    list.unsafeMutablePointer.deallocate()
  }

  private func voice(_ level: Float, _ frames: Int, channels: Int = 1) -> Buffer {
    Buffer(channels: channels, samples: .init(repeating: level, count: channels * frames))
  }

  /// An engine whose voice has already come in.
  private func engine(gain: Float = 1) -> VoiceEngine { engine(VoiceControls(gain: gain)) }

  private func engine(_ controls: VoiceControls, channels: Int = 2) -> VoiceEngine {
    let engine = VoiceEngine(sampleRate: 1000, channels: channels, controls: controls)
    _ = play([], frames: 5000, with: engine)
    return engine
  }

  @Test func theVoiceFadesInFromSilence() {
    let engine = VoiceEngine(sampleRate: 1000, channels: 2, controls: VoiceControls(gain: 1))
    let played = play([voice(0.5, 1000)], frames: 1000, with: engine)[0]
    #expect(played[0] < 0.002)
    #expect(abs(played[249] - 0.25) < 0.001)
    #expect(played[510...].allSatisfy { $0 == 0.5 })
    #expect(zip(played, played.dropFirst()).allSatisfy { $0 <= $1 })
  }

  @Test func theFadeGoesOnFromOneBlockToTheNext() {
    let whole = VoiceEngine(sampleRate: 1000, channels: 2, controls: VoiceControls(gain: 1))
    let pieces = VoiceEngine(sampleRate: 1000, channels: 2, controls: VoiceControls(gain: 1))
    let expected = play([voice(0.5, 640)], frames: 640, with: whole)[0]
    let played = (0..<10).flatMap { _ in play([voice(0.5, 64)], frames: 64, with: pieces)[0] }
    #expect(played == expected)
  }

  /// Ten milliseconds, however loud it was.
  @Test(arguments: [0.25, 1, 4] as [Float])
  func silencingTakesAnInstantWithoutAClick(gain: Float) {
    let controls = VoiceControls(gain: gain)
    let engine = engine(controls)
    controls.silence()
    let played = play([voice(0.5 / gain, 100)], frames: 100, with: engine)[0]
    #expect(zip([0.5] + played, played).allSatisfy { $0 - $1 < 0.051 })
    #expect(played[8] > 0.04)
    #expect(played[11...].allSatisfy { $0 == 0 })
  }

  @Test func aRouteSilencedWhileItOpensIsNeverHeard() {
    let controls = VoiceControls(gain: 4)
    let engine = VoiceEngine(sampleRate: 1000, channels: 2, controls: controls)
    controls.silence()
    #expect(play([voice(0.5, 100)], frames: 100, with: engine)[0].allSatisfy { $0 == 0 })
  }

  @Test func thePeakIsWhatWasHeardSinceTheLastTime() {
    let controls = VoiceControls(gain: 2)
    let engine = engine(controls)
    _ = play([Buffer(channels: 1, samples: [0.1, -0.3, 0.2])], frames: 3, with: engine)
    _ = play([voice(0.05, 3)], frames: 3, with: engine)
    #expect(controls.takePeak() == 0.6)
    #expect(controls.takePeak() == 0)
    _ = play([voice(1000, 3)], frames: 3, with: engine)
    #expect(controls.takePeak() == 1)
  }

  @Test func theVolumeRaisesTheVoice() {
    #expect(play([voice(0.1, 1)], frames: 1, with: engine(gain: 4))[0] == [0.4])
  }

  @Test func aHowlNeverGoesPastTheLoudestSound() {
    let played = play(
      [Buffer(channels: 1, samples: [0.6, 0.9, 5, -5, 1000])], frames: 5, with: engine())[0]
    #expect(played[0] == 0.6)
    #expect(played[1] > 0.7 && played[1] < 0.9)
    #expect(played[2] > played[1] && played[2] <= 1)
    #expect(played[3] == -played[2])
    #expect(played[4] <= 1)
  }

  @Test func countsWhatWasTooLoud() {
    let controls = VoiceControls(gain: 2)
    _ = play(
      [Buffer(channels: 1, samples: [0.1, 0.3, 0.4, -0.9])], frames: 4, with: engine(controls))
    #expect(controls.squeezedFrames == 2)
  }

  @Test(
    arguments: [
      ([0.2, 0.3, 0.3, 0.3], false),
      ([0.2, 0.3, 0, 0], true),
      // The voice crosses zero all the time.
      ([0.2, 0, -0.2, -0.3], false),
      // Nobody speaks.
      ([0, 0, 0, 0], false),
      ([0.002, 0.001, 0, 0], false),
    ] as [([Float], Bool)])
  func noticesABlockWhoseEndIsMissing(samples: [Float], isCutShort: Bool) {
    for channels in [1, 2] {
      let captured = list([
        Buffer(
          channels: channels, samples: samples.flatMap { [Float](repeating: $0, count: channels) })
      ])
      defer { free(captured) }
      #expect(captured[0].isCutShort == isCutShort)
    }
  }

  @Test func bothSpeakersPlayTheVoiceAndTheOthersStaySilent() {
    let captured = [voice(0.5, 2)]
    #expect(
      play(captured, on: [4], frames: 2, with: engine())[0] == [0.5, 0.5, 0, 0, 0.5, 0.5, 0, 0])
    #expect(
      play(captured, on: [1, 1, 2], frames: 2, with: engine()) == [
        [0.5, 0.5], [0.5, 0.5], [0, 0, 0, 0],
      ])
  }

  /// The device of the microphone comes after the chosen output, and can have a headphone jack.
  @Test func theVoiceStaysOnTheChosenOutput() {
    let captured = [voice(0.5, 2)]
    let mono = engine(VoiceControls(gain: 1), channels: 1)
    #expect(play(captured, on: [1, 2], frames: 2, with: mono) == [[0.5, 0.5], [0, 0, 0, 0]])
    let stereo = engine(VoiceControls(gain: 1), channels: 2)
    #expect(play(captured, on: [2, 2], frames: 1, with: stereo) == [[0.5, 0.5], [0, 0]])
  }

  @Test func theTwoChannelsOfAMicrophoneAreOneVoice() {
    let captured = Buffer(channels: 4, samples: [0.5, 0.25, 9, 9])
    #expect(play([captured], frames: 1, with: engine())[0] == [0.375])
  }

  @Test func theMicrophonesOfTheOutputAreIgnored() {
    let captured = [voice(0.9, 1, channels: 2), voice(0.5, 1)]
    #expect(play(captured, stream: 1, frames: 1, with: engine())[0] == [0.5])
  }

  @Test func aMissingOrShortCaptureIsSilent() {
    #expect(play([], frames: 2, with: engine())[0] == [0, 0])
    #expect(play([voice(0.5, 1)], frames: 2, with: engine())[0] == [0.5, 0])
  }
}
