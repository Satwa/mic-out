import Core
import Fakes
import Testing

struct PanelTests {
  private func warning(
    _ channel: Channel, system: Output? = .macSpeakers, state: PlaybackState? = nil,
    isKilled: Bool = false
  ) -> Warning? {
    let mixer = Mixer(
      channels: [channel], outputs: [.macSpeakers, .airPods, .headphones], systemOutput: system?.id,
      isKilled: isKilled)
    return PanelState(
      access: .allowed, mixer: mixer, playback: state.map { [channel.id: $0] } ?? [:]
    ).warning(for: channel)
  }

  @Test func theMacsMicrophoneMayHowlInItsOwnSpeakersOnly() {
    let mac = Channel(.mac, isOn: true)
    #expect(warning(mac) == .mayHowl)
    #expect(warning(mac, system: .headphones) == nil)
    #expect(warning(Channel(.usb, isOn: true)) == nil)
  }

  @Test func aVirtualMicrophoneMayLoop() {
    #expect(warning(Channel(.loopback, isOn: true), system: .headphones) == .mayHowl)
  }

  @Test func warnsAboutAnEcho() {
    let usb = Channel(.usb, isOn: true)
    #expect(warning(usb, state: .playing(delay: 0.04)) == nil)
    #expect(warning(usb, state: .playing(delay: 0.1658)) == .late(milliseconds: 166))
  }

  @Test func aBluetoothMicrophoneLowersTheQualityOfABluetoothOutput() {
    let airPods = Channel(.airPods, isOn: true)
    #expect(
      warning(airPods, system: .airPods, state: .playing(delay: 0.17)) == .lowersBluetoothQuality)
    #expect(warning(airPods) == nil)
    let elsewhere = Channel(
      .airPods, isOn: true, output: .device(id: Output.headphones.id, name: "External Headphones"))
    #expect(warning(elsewhere, system: .airPods) == .lowersBluetoothQuality)
  }

  @Test func whatStopsTheSoundComesFirst() {
    let away = Channel(.mac, isOn: true, output: .device(id: "gone", name: "Stage"))
    #expect(warning(away) == .outputUnplugged(name: "Stage"))
    #expect(warning(Channel(.mac, isOn: true), system: nil) == .noOutput)
    #expect(warning(Channel(.mac, isOn: true), state: .failed) == .cannotOpen)
    #expect(warning(Channel(.mac, isConnected: false, isOn: true)) == .unplugged)
  }

  @Test func whatIsSilentOnPurposeHasNoWarning() {
    #expect(warning(Channel(.mac)) == nil)
    #expect(warning(Channel(.mac, isOn: true), isKilled: true) == nil)
  }

  @Test func theMenuBarTellsWhatIsHeard() {
    var state = PanelState(
      access: .allowed,
      mixer: Mixer(
        channels: [Channel(.usb)], outputs: [.macSpeakers], systemOutput: Output.macSpeakers.id))
    #expect(state.menuBar == .muted)
    state.mixer.isKilled = false
    #expect(state.menuBar == .idle)
    state.mixer[Microphone.usb.id]?.isOn = true
    #expect(state.menuBar == .live)
    state.playback[Microphone.usb.id] = .failed
    #expect(state.menuBar == .needsAttention)
    state.mixer.isKilled = true
    #expect(state.menuBar == .muted)
    state.access = .refused
    #expect(state.menuBar == .needsAttention)
  }
}
