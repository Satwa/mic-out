import Core
import Fakes
import Testing

struct MixerTests {
  private func mixer(_ channels: Channel..., isKilled: Bool = false) -> Mixer {
    Mixer(
      channels: channels, outputs: [.macSpeakers, .airPods], systemOutput: Output.macSpeakers.id,
      isKilled: isKilled)
  }

  @Test func onlyPlaysWhatIsOnAndConnected() {
    let mixer = mixer(
      Channel(.usb, isOn: true), Channel(.mac), Channel(.airPods, isConnected: false, isOn: true))
    #expect(
      mixer.playing == [
        Playback(microphone: Microphone.usb.id, output: Output.macSpeakers.id, gain: 1)
      ])
  }

  @Test func playsSeveralAtOnceEachOnItsOwnOutput() {
    let mixer = mixer(
      Channel(.usb, isOn: true),
      Channel(.mac, isOn: true, output: .device(id: Output.airPods.id, name: "AirPods Pro")))
    #expect(mixer.playing.map(\.output) == [Output.macSpeakers.id, Output.airPods.id])
  }

  @Test func theKillSwitchSilencesAllAndBringsTheSameBack() {
    var mixer = mixer(Channel(.usb, isOn: true), Channel(.mac), Channel(.iPhone, isOn: true))
    let before = mixer.playing
    mixer.isKilled = true
    #expect(mixer.playing.isEmpty)
    mixer.isKilled = false
    #expect(mixer.playing == before)
  }

  @Test func startsKilled() { #expect(Mixer().isKilled) }

  @Test func theSystemOutputIsFollowed() {
    var mixer = mixer(Channel(.usb, isOn: true))
    mixer.systemOutput = Output.airPods.id
    #expect(mixer.playing.map(\.output) == [Output.airPods.id])
  }

  @Test func anUnpluggedOutputIsNotReplacedByTheSpeakers() {
    let mixer = mixer(Channel(.usb, isOn: true, output: .device(id: "gone", name: "Gone")))
    #expect(mixer.playing.isEmpty)
  }

  @Test(arguments: [(0, 0), (0.5, 1), (1, 4), (-1, 0), (2, 4)] as [(Double, Float)])
  func halfwayIsTheMicrophonesOwnLevel(volume: Double, gain: Float) {
    #expect(Channel(.usb, volume: volume).gain == gain)
  }

  @Test func aNewMicrophoneIsOff() { #expect(!Channel(.usb).isOn) }

  @Test func changesOneChannelById() {
    var mixer = mixer(Channel(.usb), Channel(.mac))
    mixer[Microphone.mac.id]?.isOn = true
    mixer["unknown"]?.isOn = true
    #expect(mixer.channels.map(\.isOn) == [false, true])
  }
}
